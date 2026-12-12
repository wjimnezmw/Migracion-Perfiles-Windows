# ============================================================================
#  INVENTARIO DE EQUIPO - VERSION WINDOWS 10 / 11
#  PowerShell 5.1+ (sintaxis moderna)
#  Genera: Reporte HTML moderno (tema claro/oscuro) + CSV programas y unidades
#  Uso: ejecutar "Ejecutar_Win10_11.bat" (no requiere instalacion)
#  Parametro opcional: -OutputDir <ruta>  (carpeta donde guardar los reportes,
#  p.ej. una carpeta de red compartida). Si no se indica, usa .\Reportes
# ============================================================================
param([string]$OutputDir)

$ErrorActionPreference = "SilentlyContinue"

# ---- Rutas de salida --------------------------------------------------------
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
if (-not [string]::IsNullOrEmpty($OutputDir)) { $reportDir = $OutputDir }
else { $reportDir = Join-Path $scriptDir "Reportes" }

# Crear/validar la carpeta de reportes. Si esta en red y no hay permiso de
# escritura, se usa una carpeta local como respaldo (nunca falla).
$reportOk = $false
try {
    if (-not (Test-Path -LiteralPath $reportDir)) {
        New-Item -ItemType Directory -Path $reportDir -ErrorAction Stop | Out-Null
    }
    $pruebaTmp = Join-Path $reportDir ("_test_" + $PID + ".tmp")
    Set-Content -LiteralPath $pruebaTmp -Value "x" -ErrorAction Stop
    if (Test-Path -LiteralPath $pruebaTmp) { [IO.File]::Delete($pruebaTmp) }
    $reportOk = $true
} catch {
    $reportOk = $false
}
if (-not $reportOk) {
    $reportDir = Join-Path $env:USERPROFILE "Inventario_Reportes"
    if (-not (Test-Path -LiteralPath $reportDir)) {
        New-Item -ItemType Directory -Path $reportDir -Force | Out-Null
    }
    Write-Host ("  (Aviso: no se pudo escribir en '" + $OutputDir + "'. Se guardara localmente en: " + $reportDir + ")") -ForegroundColor Yellow
}

$equipo   = $env:COMPUTERNAME
$usuario  = $env:USERNAME
$fecha    = Get-Date -Format "yyyyMMdd_HHmmss"
$fechaTxt = Get-Date -Format "dd/MM/yyyy HH:mm:ss"
$baseName = "Inventario_$($equipo)_$fecha"
$htmlFile = Join-Path $reportDir "$baseName.html"
$csvProg  = Join-Path $reportDir "$($baseName)_Programas.csv"
$csvRed   = Join-Path $reportDir "$($baseName)_UnidadesRed.csv"

Write-Host ""
Write-Host "==================================================" -ForegroundColor Cyan
Write-Host "  INVENTARIO DE EQUIPO (Windows 10 / 11)" -ForegroundColor Cyan
Write-Host "==================================================" -ForegroundColor Cyan
Write-Host "  Equipo : $equipo"
Write-Host "  Usuario: $usuario"
Write-Host "  Fecha  : $fechaTxt"
Write-Host ""

# ---- Informacion del sistema operativo -------------------------------------
$os = Get-CimInstance -ClassName Win32_OperatingSystem
$soCaption = $os.Caption
$soArch    = $os.OSArchitecture
$soBuild   = $os.BuildNumber

# ---- Funciones auxiliares ---------------------------------------------------
function Get-SafeHtml($text) {
    if ($null -eq $text) { return "" }
    return ([string]$text).Replace("&","&amp;").Replace("<","&lt;").Replace(">","&gt;").Replace('"',"&quot;")
}
function Format-InstallDate($raw) {
    if ([string]::IsNullOrEmpty($raw)) { return "" }
    $r = [string]$raw
    if ($r.Length -eq 8 -and $r -match "^\d{8}$") {
        return "$($r.Substring(6,2))/$($r.Substring(4,2))/$($r.Substring(0,4))"
    }
    return $r
}

# Lee la arquitectura REAL desde la cabecera PE del ejecutable (Machine field)
function Get-ExeArch($path) {
    if ([string]::IsNullOrEmpty($path)) { return $null }
    try {
        if (-not (Test-Path -LiteralPath $path)) { return $null }
        $fs = [System.IO.File]::OpenRead($path)
        try {
            if ($fs.Length -lt 64) { return $null }
            $br = New-Object System.IO.BinaryReader($fs)
            $fs.Position = 0x3C
            $peOffset = $br.ReadInt32()
            if ($peOffset -le 0 -or ($peOffset + 6) -ge $fs.Length) { return $null }
            $fs.Position = $peOffset
            if ($br.ReadUInt32() -ne 0x00004550) { return $null }   # firma 'PE\0\0'
            $machine = $br.ReadUInt16()
            switch ($machine) {
                0x8664  { return "64-bit" }   # x64
                0x0200  { return "64-bit" }   # IA64
                0xAA64  { return "ARM64" }
                0x01C4  { return "ARM" }
                0x014C  { return "32-bit" }   # x86
                default { return $null }
            }
        } finally { $fs.Close() }
    } catch { return $null }
}

# Ubica el ejecutable principal de la aplicacion (DisplayIcon o InstallLocation)
function Resolve-AppExe($it) {
    $icon = [string]$it.DisplayIcon
    if ($icon) {
        $icon = $icon.Trim('"')
        if ($icon -match '^(.*?\.exe)\s*,\s*-?\d+$') { $icon = $matches[1] }
        elseif ($icon -match ',\s*-?\d+$') { $icon = ($icon -replace ',\s*-?\d+$','') }
        $icon = $icon.Trim('"')
        if ($icon -match '\.exe$' -and (Test-Path -LiteralPath $icon)) { return $icon }
    }
    $loc = [string]$it.InstallLocation
    if ($loc -and (Test-Path -LiteralPath $loc)) {
        $exe = Get-ChildItem -LiteralPath $loc -Filter *.exe -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($exe) { return $exe.FullName }
    }
    return $null
}

# Formato tipo titulo: primera letra en mayuscula, conectores en minuscula,
# respetando siglas (SQL, VLC), versiones (7-Zip) y nombres mixtos (PowerShell)
$conectores = @("de","del","la","las","los","el","y","e","o","u","en","con","para","por","a","al","the","of","and","or","for","to","in","on","un","una")
function Format-TitleCase($text) {
    if ([string]::IsNullOrWhiteSpace($text)) { return "" }
    $words = ([string]$text).Trim() -split "\s+"
    $out = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt $words.Count; $i++) {
        $w = $words[$i]
        if ($w -eq "") { continue }
        $lw = $w.ToLower()
        $hasUpper = $w -cmatch "[A-Z]"
        $hasLower = $w -cmatch "[a-z]"
        if ($w -match "\d") {
            [void]$out.Add($w)                                  # tiene numeros (7-Zip, PDF24)
        } elseif ($hasUpper -and $hasLower) {
            [void]$out.Add($w)                                  # mixto (PowerShell, DirectX)
        } elseif ($hasUpper -and -not $hasLower) {
            if ($w.Length -le 5) { [void]$out.Add($w) }         # sigla corta (SQL, VLC)
            else { [void]$out.Add($w.Substring(0,1).ToUpper() + $w.Substring(1).ToLower()) }
        } elseif ($i -gt 0 -and ($conectores -contains $lw)) {
            [void]$out.Add($lw)                                 # conector en minuscula
        } else {
            [void]$out.Add($lw.Substring(0,1).ToUpper() + $lw.Substring(1))
        }
    }
    return ($out -join " ")
}

# ============================================================================
#  1) PROGRAMAS INSTALADOS (Registro)
# ============================================================================
Write-Host "Leyendo programas instalados..." -ForegroundColor Yellow

$uninstallPaths = @(
    "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKLM:\SOFTWARE\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*"
)

$programas = foreach ($ruta in $uninstallPaths) {
    Get-ItemProperty -Path $ruta -ErrorAction SilentlyContinue | ForEach-Object {
        $nombre = $_.DisplayName
        if ([string]::IsNullOrWhiteSpace($nombre)) { return }
        if ($_.SystemComponent -eq 1) { return }
        if ($nombre -match "^(KB\d+|Security Update|Update for|Hotfix|Actualizaci)") { return }
        if ($_.ReleaseType -match "Update|Hotfix") { return }
        if (-not [string]::IsNullOrEmpty($_.ParentKeyName)) { return }

        # Arquitectura: 1) si el fabricante la declara en el nombre, es autoritativa
        $arch = $null
        if ($nombre -match "(?i)\b(x64|amd64|64[\s\-]?bit)\b") { $arch = "64-bit" }
        elseif ($nombre -match "(?i)\barm64\b") { $arch = "ARM64" }
        elseif ($nombre -match "(?i)\b(x86|ia32|32[\s\-]?bit)\b") { $arch = "32-bit" }
        # 2) si no, se lee la cabecera PE del ejecutable real
        if (-not $arch) { $arch = Get-ExeArch (Resolve-AppExe $_) }
        # 3) ultimo recurso: la rama del registro
        if (-not $arch) {
            if ([string]$_.PSPath -match "Wow6432Node") { $arch = "32-bit" }
            elseif ($soArch -eq "32-bit") { $arch = "32-bit" }
            else { $arch = "64-bit" }
        }

        $kb = 0
        if ($_.EstimatedSize) { $kb = [int]$_.EstimatedSize }
        $tam = ""
        if ($kb -gt 0) {
            if ($kb -ge 1024) { $tam = "{0:N1} MB" -f ($kb / 1024) }
            else { $tam = "$kb KB" }
        }

        $pub   = [string]$_.Publisher
        $esMs  = ($pub -match "Microsoft")

        [pscustomobject]@{
            Nombre       = Format-TitleCase $nombre
            Version      = [string]$_.DisplayVersion
            Publicador   = Format-TitleCase $pub
            Tamano       = $tam
            TamanoKB     = $kb
            Instalacion  = Format-InstallDate $_.InstallDate
            Arquitectura = $arch
            EsMicrosoft  = $esMs
            Ubicacion    = [string]$_.InstallLocation
        }
    }
}

$programas = $programas | Sort-Object Nombre, Version -Unique | Sort-Object Nombre
$progNoMs  = @($programas | Where-Object { -not $_.EsMicrosoft })
$progMs    = @($programas | Where-Object { $_.EsMicrosoft })
$totalNoMs = $progNoMs.Count
$totalMs   = $progMs.Count
$totalProg = @($programas).Count
Write-Host "  -> $totalNoMs programas (no Microsoft) + $totalMs aplicaciones Microsoft" -ForegroundColor Green

# ============================================================================
#  2) UNIDADES DE RED MAPEADAS
# ============================================================================
Write-Host "Leyendo unidades de red mapeadas..." -ForegroundColor Yellow

$mapaRed = @{}

Get-ChildItem -Path "HKCU:\Network" -ErrorAction SilentlyContinue | ForEach-Object {
    $letra = "$($_.PSChildName.ToUpper()):"
    $props = Get-ItemProperty -Path $_.PSPath -ErrorAction SilentlyContinue
    $mapaRed[$letra] = [pscustomobject]@{
        Letra   = $letra
        Ruta    = [string]$props.RemotePath
        Estado  = "Persistente"
        Usuario = [string]$props.UserName
    }
}

Get-CimInstance -ClassName Win32_NetworkConnection -ErrorAction SilentlyContinue | ForEach-Object {
    $letra = ([string]$_.LocalName).ToUpper()
    if ([string]::IsNullOrEmpty($letra)) { return }
    $estado = if ($_.ConnectionState) { [string]$_.ConnectionState } else { "Conectada" }
    if ($mapaRed.ContainsKey($letra)) {
        $mapaRed[$letra].Estado = $estado
        if (-not $mapaRed[$letra].Ruta)    { $mapaRed[$letra].Ruta    = [string]$_.RemoteName }
        if (-not $mapaRed[$letra].Usuario) { $mapaRed[$letra].Usuario = [string]$_.UserName }
    } else {
        $mapaRed[$letra] = [pscustomobject]@{
            Letra   = $letra
            Ruta    = [string]$_.RemoteName
            Estado  = $estado
            Usuario = [string]$_.UserName
        }
    }
}

$unidades = $mapaRed.Values | Sort-Object Letra
$totalRed = @($unidades).Count
Write-Host "  -> $totalRed unidades de red encontradas" -ForegroundColor Green

# ============================================================================
#  3) EXPORTAR CSV
# ============================================================================
if ($totalProg -gt 0) { $programas | Select-Object Nombre,Version,Publicador,Tamano,Instalacion,Arquitectura,EsMicrosoft,Ubicacion | Export-Csv -Path $csvProg -NoTypeInformation -Encoding UTF8 }
if ($totalRed  -gt 0) { $unidades  | Export-Csv -Path $csvRed  -NoTypeInformation -Encoding UTF8 }

# ============================================================================
#  4) GENERAR REPORTE HTML MODERNO
# ============================================================================
Write-Host "Generando reporte HTML..." -ForegroundColor Yellow

$css = @'
<style>
:root{
  --bg:#f4f6fb; --panel:#ffffff; --text:#0f172a; --muted:#64748b; --border:#e2e8f0;
  --brand:#007D32; --brand2:#00A94F; --brand3:#00612A; --row:#f8fafc; --hover:#eafaf0; --head:#f1f5f9;
}
[data-theme="dark"]{
  --bg:#0b1120; --panel:#151c2c; --text:#e2e8f0; --muted:#94a3b8; --border:#243044;
  --brand:#3DD17F; --brand2:#2FD98C; --brand3:#66E08A; --row:#1a2234; --hover:#16301f; --head:#1c2536;
}
*{box-sizing:border-box;}
body{font-family:"Segoe UI Variable","Segoe UI",system-ui,-apple-system,sans-serif;margin:0;background:var(--bg);color:var(--text);transition:background .25s,color .25s;}
.header{background:linear-gradient(135deg,var(--brand) 0%,var(--brand2) 100%);color:#fff;padding:28px 36px;position:relative;}
.header h1{margin:0;font-size:26px;font-weight:700;letter-spacing:-.3px;}
.header .sub{margin-top:6px;font-size:13px;opacity:.9;}
.metarow{margin-top:16px;display:flex;justify-content:space-between;align-items:center;gap:18px;flex-wrap:wrap;}
.meta{display:flex;flex-wrap:wrap;gap:8px;}
.meta span{background:rgba(255,255,255,.16);padding:6px 14px;border-radius:20px;font-size:12.5px;font-weight:500;}
.tagline{display:flex;align-items:center;gap:8px;background:rgba(255,255,255,.16);padding:6px 14px;border-radius:20px;font-style:italic;font-weight:600;font-size:13px;text-align:right;white-space:nowrap;}
.tagline .star{font-style:normal;font-size:15px;}
.hbtns{position:absolute;top:24px;right:32px;display:flex;gap:10px;}
.hbtn{background:rgba(255,255,255,.18);border:none;color:#fff;padding:9px 16px;border-radius:20px;cursor:pointer;font-size:13px;font-weight:600;}
.hbtn:hover{background:rgba(255,255,255,.32);}
.container{padding:26px 36px;max-width:1400px;margin:0 auto;}
.cards{display:flex;flex-wrap:wrap;gap:18px;margin-bottom:26px;}
.card{flex:1;min-width:200px;background:var(--panel);border-radius:14px;padding:22px 24px;box-shadow:0 4px 20px rgba(0,0,0,.06);border:1px solid var(--border);position:relative;overflow:hidden;cursor:pointer;transition:transform .15s,box-shadow .15s;}
.card:hover{transform:translateY(-2px);box-shadow:0 8px 28px rgba(0,0,0,.12);}
.card:before{content:"";position:absolute;left:0;top:0;bottom:0;width:5px;background:var(--brand);}
.card.ms:before{background:var(--brand3);}
.card.red:before{background:var(--brand2);}
.card.active{border-width:2px;box-shadow:0 0 0 2px var(--brand) inset;border-color:var(--brand);}
.card.ms.active{box-shadow:0 0 0 2px var(--brand3) inset;border-color:var(--brand3);}
.card.red.active{box-shadow:0 0 0 2px var(--brand2) inset;border-color:var(--brand2);}
.card .num{font-size:38px;font-weight:800;line-height:1;}
.card .lbl{font-size:13px;color:var(--muted);margin-top:8px;font-weight:500;}
.section{background:var(--panel);border-radius:14px;padding:24px;margin-bottom:26px;box-shadow:0 4px 20px rgba(0,0,0,.06);border:1px solid var(--border);}
.section-head{display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:12px;margin-bottom:16px;}
.section h2{margin:0;font-size:18px;font-weight:700;}
.tools{display:flex;gap:10px;flex-wrap:wrap;align-items:center;}
.tabs{display:flex;gap:8px;margin-bottom:16px;border-bottom:2px solid var(--border);}
.tab{padding:10px 18px;border:none;background:none;color:var(--muted);cursor:pointer;font-size:14px;font-weight:600;border-bottom:3px solid transparent;margin-bottom:-2px;}
.tab:hover{color:var(--brand);}
.tab.active{color:var(--brand);border-bottom-color:var(--brand);}
.search{padding:10px 14px;border:1px solid var(--border);border-radius:10px;font-size:14px;background:var(--bg);color:var(--text);min-width:280px;outline:none;}
.search:focus{border-color:var(--brand);}
.btn{padding:9px 15px;border:1px solid var(--border);border-radius:10px;background:var(--bg);color:var(--text);cursor:pointer;font-size:13px;font-weight:600;}
.btn:hover{border-color:var(--brand);color:var(--brand);}
.tablewrap{overflow-x:auto;border-radius:10px;border:1px solid var(--border);}
table{border-collapse:collapse;width:100%;font-size:13.5px;}
th,td{text-align:left;padding:11px 14px;border-bottom:1px solid var(--border);vertical-align:middle;}
th{background:var(--head);font-weight:600;cursor:pointer;user-select:none;white-space:nowrap;position:sticky;top:0;}
th:hover{color:var(--brand);}
tr:nth-child(even) td{background:var(--row);}
tr:hover td{background:var(--hover);}
.badge{display:inline-block;padding:3px 10px;border-radius:12px;font-size:11px;font-weight:700;}
.b64{background:#e0e7ff;color:#3730a3;} .b32{background:#fef3c7;color:#92400e;}
.on{background:#d1fae5;color:#065f46;} .off{background:#fee2e2;color:#991b1b;} .per{background:#e0f2fe;color:#075985;}
[data-theme="dark"] .b64{background:#312e81;color:#c7d2fe;} [data-theme="dark"] .b32{background:#78350f;color:#fde68a;}
[data-theme="dark"] .on{background:#064e3b;color:#a7f3d0;} [data-theme="dark"] .off{background:#7f1d1d;color:#fecaca;} [data-theme="dark"] .per{background:#0c4a6e;color:#bae6fd;}
.copybtn{padding:5px 12px;border:1px solid var(--brand);border-radius:8px;background:transparent;color:var(--brand);cursor:pointer;font-size:12px;font-weight:600;white-space:nowrap;}
.copybtn:hover{background:var(--brand);color:#fff;}
.copybtn.ok{background:#10b981;border-color:#10b981;color:#fff;}
.empty{color:var(--muted);font-style:italic;padding:16px;text-align:center;}
.footer{text-align:center;color:var(--muted);font-size:12px;padding:24px;}
</style>
'@

$js = @'
<script>
function filterTable(inputId, tableId, counterId){
  var f = document.getElementById(inputId).value.toLowerCase();
  var rows = document.getElementById(tableId).getElementsByTagName("tr");
  var n = 0;
  for (var i=1;i<rows.length;i++){
    var t = (rows[i].textContent||rows[i].innerText).toLowerCase();
    var show = t.indexOf(f) > -1;
    rows[i].style.display = show ? "" : "none";
    if (show) n++;
  }
  var c = document.getElementById(counterId); if(c) c.textContent = n;
}
function sortTable(tableId, col){
  var table = document.getElementById(tableId);
  var switching = true, dir = "asc", cnt = 0;
  while (switching){
    switching = false;
    var rows = table.rows, i;
    for (i=1;i<rows.length-1;i++){
      var a = rows[i].getElementsByTagName("td")[col];
      var b = rows[i+1].getElementsByTagName("td")[col];
      if(!a||!b) continue;
      var av, bv, sa=a.getAttribute("data-sort"), sb=b.getAttribute("data-sort");
      if(sa!==null && sb!==null){ av=parseFloat(sa); bv=parseFloat(sb); }
      else { av=(a.textContent||a.innerText).toLowerCase(); bv=(b.textContent||b.innerText).toLowerCase(); }
      if ((dir=="asc" && av>bv) || (dir=="desc" && av<bv)){ switching=true; break; }
    }
    if (switching){ rows[i].parentNode.insertBefore(rows[i+1],rows[i]); cnt++; }
    else if (cnt==0 && dir=="asc"){ dir="desc"; switching=true; }
  }
}
function showTab(tab){
  var tabs=["prog","ms","red"], base={prog:"card",ms:"card ms",red:"card red"};
  for(var i=0;i<tabs.length;i++){
    var t=tabs[i];
    document.getElementById("tab-"+t).style.display = (t===tab)?"block":"none";
    document.getElementById("btn-"+t).className = (t===tab)?"tab active":"tab";
    var cd=document.getElementById("card-"+t);
    if(cd){ cd.className = base[t] + (t===tab?" active":""); }
  }
}
function toggleTheme(){
  var b = document.body;
  b.setAttribute("data-theme", b.getAttribute("data-theme")==="dark" ? "light" : "dark");
}
function copyToClipboard(text){
  if (navigator.clipboard && navigator.clipboard.writeText){ navigator.clipboard.writeText(text); return true; }
  if (window.clipboardData && window.clipboardData.setData){ window.clipboardData.setData("Text", text); return true; }
  var ta=document.createElement("textarea"); ta.value=text; document.body.appendChild(ta); ta.select();
  try{ document.execCommand("copy"); }catch(e){} document.body.removeChild(ta); return true;
}
function copyDrive(btn){
  var span = btn.parentNode.getElementsByTagName("span")[0];
  copyToClipboard(span.textContent||span.innerText);
  var old=btn.textContent; btn.textContent="Copiado!"; btn.className="copybtn ok";
  setTimeout(function(){ btn.textContent=old; btn.className="copybtn"; }, 1400);
}
function getAllDriveCmds(){
  var rows=document.getElementById("tblRed").rows, out=[];
  for(var i=1;i<rows.length;i++){
    if(rows[i].style.display==="none") continue;
    var sp=rows[i].getElementsByTagName("span");
    for(var j=0;j<sp.length;j++){ if(sp[j].className==="cmd"){ out.push(sp[j].textContent||sp[j].innerText); } }
  }
  return out;
}
function copyAllDrives(){
  var cmds=getAllDriveCmds();
  if(!cmds.length){ alert("No hay unidades para copiar."); return; }
  copyToClipboard(cmds.join("\r\n"));
  alert("Se copiaron "+cmds.length+" comandos 'net use'. Pegalos en CMD en el equipo nuevo.");
}
function downloadBat(filename){
  var cmds=getAllDriveCmds();
  if(!cmds.length){ alert("No hay unidades para exportar."); return; }
  var txt="@echo off\r\nrem Mapeo de unidades de red\r\n"+cmds.join("\r\n")+"\r\npause\r\n";
  saveBlob(txt, filename, "application/bat");
}
function exportCSV(tableId, filename){
  var rows = document.getElementById(tableId).rows, out = [];
  for (var i=0;i<rows.length;i++){
    if (rows[i].style.display==="none") continue;
    var cells = rows[i].cells, line = [];
    for (var j=0;j<cells.length;j++){
      if(cells[j].className==="actioncell") continue;
      var txt = (cells[j].textContent||cells[j].innerText).replace(/"/g,'""').replace(/\s+/g,' ').replace(/net use.*$/,"").trim();
      line.push('"'+txt+'"');
    }
    out.push(line.join(","));
  }
  saveBlob("\uFEFF"+out.join("\r\n"), filename, "text/csv;charset=utf-8;");
}
function saveReport(filename){
  var html = "<!DOCTYPE html>\r\n" + document.documentElement.outerHTML;
  saveBlob(html, filename, "text/html;charset=utf-8;");
}
function saveBlob(content, filename, type){
  var blob = new Blob([content], {type:type});
  if (window.navigator && window.navigator.msSaveOrOpenBlob){ window.navigator.msSaveOrOpenBlob(blob, filename); return; }
  var a=document.createElement("a"); a.href=URL.createObjectURL(blob); a.download=filename;
  document.body.appendChild(a); a.click(); document.body.removeChild(a);
}
</script>
'@

# ---- Constructor de filas de programas ----
function Build-ProgRows($col) {
    if (@($col).Count -eq 0) { return "<tr><td colspan='6' class='empty'>Sin registros.</td></tr>" }
    $sb = New-Object System.Text.StringBuilder
    foreach ($p in $col) {
        $ac = if ($p.Arquitectura -eq "32-bit") { "b32" } else { "b64" }
        [void]$sb.Append("<tr><td>$(Get-SafeHtml $p.Nombre)</td><td>$(Get-SafeHtml $p.Version)</td><td>$(Get-SafeHtml $p.Publicador)</td><td data-sort='$($p.TamanoKB)'>$(Get-SafeHtml $p.Tamano)</td><td>$(Get-SafeHtml $p.Instalacion)</td><td><span class='badge $ac'>$(Get-SafeHtml $p.Arquitectura)</span></td></tr>")
    }
    return $sb.ToString()
}
$rowsNoMs = Build-ProgRows $progNoMs
$rowsMs   = Build-ProgRows $progMs

# ---- Filas de unidades de red (con boton copiar) ----
$rowsRed = if ($totalRed -gt 0) {
    ($unidades | ForEach-Object {
        $sc = if ($_.Estado -match "Disconnect|Desconect|Error|Unavailable") { "off" }
              elseif ($_.Estado -match "Persistente") { "per" } else { "on" }
        $accion = ""
        if (-not [string]::IsNullOrEmpty($_.Ruta)) {
            $cmd = "net use $($_.Letra) `"$($_.Ruta)`" /persistent:yes"
            $accion = "<button class='copybtn' onclick='copyDrive(this)'>Copiar</button><span class='cmd' style='display:none'>$(Get-SafeHtml $cmd)</span>"
        }
        "<tr><td><strong>$(Get-SafeHtml $_.Letra)</strong></td><td>$(Get-SafeHtml $_.Ruta)</td><td><span class='badge $sc'>$(Get-SafeHtml $_.Estado)</span></td><td>$(Get-SafeHtml $_.Usuario)</td><td class='actioncell'>$accion</td></tr>"
    }) -join "`r`n"
} else { "<tr><td colspan='5' class='empty'>No se encontraron unidades de red mapeadas.</td></tr>" }

# ---- Ensamblar HTML ----
$html = @"
<!DOCTYPE html>
<html lang="es">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>Inventario - $(Get-SafeHtml $equipo)</title>
$css
</head>
<body data-theme="light">
<div class="header">
  <div class="hbtns">
    <button class="hbtn" onclick="saveReport('Inventario_$equipo.html')">Guardar reporte</button>
    <button class="hbtn" onclick="toggleTheme()">Tema claro / oscuro</button>
  </div>
  <h1>Inventario de Equipo</h1>
  <div class="sub">Programas instalados y unidades de red mapeadas</div>
  <div class="metarow">
    <div class="meta">
      <span>PC: $(Get-SafeHtml $equipo)</span>
      <span>Usuario: $(Get-SafeHtml $usuario)</span>
      <span>SO: $(Get-SafeHtml $soCaption) ($(Get-SafeHtml $soArch)) build $soBuild</span>
      <span>Fecha: $(Get-SafeHtml $fechaTxt)</span>
    </div>
    <div class="tagline"><span class="star">&#9889;</span> &ldquo;Transformando minutos de trabajo en horas de eficiencia.&rdquo;</div>
  </div>
</div>
<div class="container">
  <div class="cards">
    <div class="card active" id="card-prog" onclick="showTab('prog')"><div class="num">$totalNoMs</div><div class="lbl">Programas Instalados</div></div>
    <div class="card ms" id="card-ms" onclick="showTab('ms')"><div class="num">$totalMs</div><div class="lbl">Aplicaciones Microsoft</div></div>
    <div class="card red" id="card-red" onclick="showTab('red')"><div class="num">$totalRed</div><div class="lbl">Unidades de Red</div></div>
  </div>

  <div class="section">
    <div class="tabs">
      <button id="btn-prog" class="tab active" onclick="showTab('prog')">Programas Instalados ($totalNoMs)</button>
      <button id="btn-ms" class="tab" onclick="showTab('ms')">Aplicaciones Microsoft ($totalMs)</button>
      <button id="btn-red" class="tab" onclick="showTab('red')">Unidades de Red ($totalRed)</button>
    </div>

    <div id="tab-prog">
      <div class="section-head">
        <h2>Programas Instalados (<span id="countProg">$totalNoMs</span>)</h2>
        <div class="tools">
          <input type="text" id="searchProg" class="search" onkeyup="filterTable('searchProg','tblProg','countProg')" placeholder="Buscar programa, version, publicador...">
          <button class="btn" onclick="exportCSV('tblProg','Programas_$equipo.csv')">Exportar CSV</button>
        </div>
      </div>
      <div class="tablewrap">
        <table id="tblProg"><thead><tr>
          <th onclick="sortTable('tblProg',0)">Nombre &#8645;</th>
          <th onclick="sortTable('tblProg',1)">Version &#8645;</th>
          <th onclick="sortTable('tblProg',2)">Publicador &#8645;</th>
          <th onclick="sortTable('tblProg',3)">Tamano &#8645;</th>
          <th onclick="sortTable('tblProg',4)">Instalacion &#8645;</th>
          <th onclick="sortTable('tblProg',5)">Arq. &#8645;</th>
        </tr></thead><tbody>
$rowsNoMs
        </tbody></table>
      </div>
    </div>

    <div id="tab-ms" style="display:none">
      <div class="section-head">
        <h2>Aplicaciones Microsoft (<span id="countMs">$totalMs</span>)</h2>
        <div class="tools">
          <input type="text" id="searchMs" class="search" onkeyup="filterTable('searchMs','tblMs','countMs')" placeholder="Buscar aplicacion Microsoft...">
          <button class="btn" onclick="exportCSV('tblMs','Microsoft_$equipo.csv')">Exportar CSV</button>
        </div>
      </div>
      <div class="tablewrap">
        <table id="tblMs"><thead><tr>
          <th onclick="sortTable('tblMs',0)">Nombre &#8645;</th>
          <th onclick="sortTable('tblMs',1)">Version &#8645;</th>
          <th onclick="sortTable('tblMs',2)">Publicador &#8645;</th>
          <th onclick="sortTable('tblMs',3)">Tamano &#8645;</th>
          <th onclick="sortTable('tblMs',4)">Instalacion &#8645;</th>
          <th onclick="sortTable('tblMs',5)">Arq. &#8645;</th>
        </tr></thead><tbody>
$rowsMs
        </tbody></table>
      </div>
    </div>

    <div id="tab-red" style="display:none">
      <div class="section-head">
        <h2>Unidades de Red (<span id="countRed">$totalRed</span>)</h2>
        <div class="tools">
          <input type="text" id="searchRed" class="search" onkeyup="filterTable('searchRed','tblRed','countRed')" placeholder="Buscar unidad, ruta o usuario...">
          <button class="btn" onclick="copyAllDrives()">Copiar todas</button>
          <button class="btn" onclick="downloadBat('Mapear_Unidades_$equipo.bat')">Descargar .bat</button>
          <button class="btn" onclick="exportCSV('tblRed','UnidadesRed_$equipo.csv')">Exportar CSV</button>
        </div>
      </div>
      <div class="tablewrap">
        <table id="tblRed"><thead><tr>
          <th onclick="sortTable('tblRed',0)">Letra &#8645;</th>
          <th onclick="sortTable('tblRed',1)">Ruta de red (UNC) &#8645;</th>
          <th onclick="sortTable('tblRed',2)">Estado &#8645;</th>
          <th onclick="sortTable('tblRed',3)">Usuario &#8645;</th>
          <th>Accion</th>
        </tr></thead><tbody>
$rowsRed
        </tbody></table>
      </div>
    </div>
  </div>
</div>
<div class="footer">Generado el $(Get-SafeHtml $fechaTxt) &bull; Herramienta de Inventario Portable</div>
$js
</body>
</html>
"@

$html | Out-File -FilePath $htmlFile -Encoding UTF8

Write-Host ""
Write-Host "==================================================" -ForegroundColor Green
Write-Host "  REPORTE GENERADO CORRECTAMENTE" -ForegroundColor Green
Write-Host "==================================================" -ForegroundColor Green
Write-Host "  HTML : $htmlFile"
Write-Host "  CSV  : $csvProg"
Write-Host "  CSV  : $csvRed"
Write-Host ""

# Abrir el reporte con varios metodos por si el predeterminado falla
$abierto = $false
try { Start-Process -FilePath $htmlFile -ErrorAction Stop; $abierto = $true } catch {}
if (-not $abierto) { try { Invoke-Item -LiteralPath $htmlFile -ErrorAction Stop; $abierto = $true } catch {} }
if (-not $abierto) { Write-Host ("  (Abra manualmente: " + $htmlFile + ")") -ForegroundColor Yellow }
if (-not $abierto) { Write-Host "  (No se pudo abrir automaticamente. Abra manualmente: $htmlFile)" -ForegroundColor Yellow }
