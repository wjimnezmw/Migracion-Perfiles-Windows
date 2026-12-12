# ============================================================================
#  INVENTARIO DE EQUIPO - VERSION WINDOWS 7
#  Compatible con PowerShell 2.0 en adelante (sintaxis conservadora)
#  Genera: Reporte HTML (compatible IE) + CSV de programas y unidades de red
#  Uso: ejecutar "Ejecutar_Win7.bat" (no requiere instalacion)
#  Parametro opcional: -OutputDir <ruta>  (carpeta donde guardar los reportes,
#  p.ej. una carpeta de red compartida). Si no se indica, usa .\Reportes
# ============================================================================
param([string]$OutputDir)

$ErrorActionPreference = "SilentlyContinue"

# ---- Rutas de salida --------------------------------------------------------
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
if ($null -ne $OutputDir -and $OutputDir -ne "") { $reportDir = $OutputDir }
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
$baseName = "Inventario_" + $equipo + "_" + $fecha
$htmlFile = Join-Path $reportDir ($baseName + ".html")
$csvProg  = Join-Path $reportDir ($baseName + "_Programas.csv")
$csvRed   = Join-Path $reportDir ($baseName + "_UnidadesRed.csv")

Write-Host ""
Write-Host "==================================================" -ForegroundColor Cyan
Write-Host "  INVENTARIO DE EQUIPO (Windows 7)" -ForegroundColor Cyan
Write-Host "==================================================" -ForegroundColor Cyan
Write-Host "  Equipo : $equipo"
Write-Host "  Usuario: $usuario"
Write-Host "  Fecha  : $fechaTxt"
Write-Host ""

# ---- Informacion del sistema operativo -------------------------------------
$os = Get-WmiObject -Class Win32_OperatingSystem
$soCaption = ""
$soArch    = ""
if ($os) {
    $soCaption = $os.Caption
    $soArch    = $os.OSArchitecture
}

# ---- Funciones auxiliares ---------------------------------------------------
function Get-SafeHtml($text) {
    if ($null -eq $text) { return "" }
    $s = [string]$text
    $s = $s.Replace("&", "&amp;")
    $s = $s.Replace("<", "&lt;")
    $s = $s.Replace(">", "&gt;")
    $s = $s.Replace('"', "&quot;")
    return $s
}

function Format-InstallDate($raw) {
    if ($null -eq $raw -or $raw -eq "") { return "" }
    $r = [string]$raw
    if ($r.Length -eq 8 -and $r -match "^\d{8}$") {
        return $r.Substring(6,2) + "/" + $r.Substring(4,2) + "/" + $r.Substring(0,4)
    }
    return $r
}

# Lee la arquitectura REAL desde la cabecera PE del ejecutable (Machine field)
function Get-ExeArch($path) {
    if ($null -eq $path -or $path -eq "") { return $null }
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
            if ($br.ReadUInt32() -ne 0x00004550) { return $null }
            $machine = $br.ReadUInt16()
            switch ($machine) {
                0x8664  { return "64-bit" }
                0x0200  { return "64-bit" }
                0xAA64  { return "ARM64" }
                0x01C4  { return "ARM" }
                0x014C  { return "32-bit" }
                default { return $null }
            }
        } finally { $fs.Close() }
    } catch { return $null }
}

# Ubica el ejecutable principal (DisplayIcon o InstallLocation)
function Resolve-AppExe($it) {
    $icon = [string]$it.DisplayIcon
    if ($icon -ne "") {
        $icon = $icon.Trim('"')
        if ($icon -match '^(.*?\.exe)\s*,\s*-?\d+$') { $icon = $matches[1] }
        elseif ($icon -match ',\s*-?\d+$') { $icon = ($icon -replace ',\s*-?\d+$','') }
        $icon = $icon.Trim('"')
        if ($icon -match '\.exe$' -and (Test-Path -LiteralPath $icon)) { return $icon }
    }
    $loc = [string]$it.InstallLocation
    if ($loc -ne "" -and (Test-Path -LiteralPath $loc)) {
        $exe = Get-ChildItem -LiteralPath $loc -Filter *.exe -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($exe) { return $exe.FullName }
    }
    return $null
}

# Formato tipo titulo: primera letra en mayuscula, conectores en minuscula,
# respetando siglas (SQL, VLC), versiones (7-Zip) y nombres mixtos (PowerShell)
$conectores = @("de","del","la","las","los","el","y","e","o","u","en","con","para","por","a","al","the","of","and","or","for","to","in","on","un","una")
function Format-TitleCase($text) {
    if ($null -eq $text) { return "" }
    $t = ([string]$text).Trim()
    if ($t -eq "") { return "" }
    $words = $t -split "\s+"
    $out = @()
    for ($i = 0; $i -lt $words.Count; $i++) {
        $w = $words[$i]
        if ($w -eq "") { continue }
        $lw = $w.ToLower()
        $hasUpper = $w -cmatch "[A-Z]"
        $hasLower = $w -cmatch "[a-z]"
        if ($w -match "\d") {
            $out += $w
        } elseif ($hasUpper -and $hasLower) {
            $out += $w
        } elseif ($hasUpper -and -not $hasLower) {
            if ($w.Length -le 5) { $out += $w }
            else { $out += ($w.Substring(0,1).ToUpper() + $w.Substring(1).ToLower()) }
        } elseif ($i -gt 0 -and ($conectores -contains $lw)) {
            $out += $lw
        } else {
            $out += ($lw.Substring(0,1).ToUpper() + $lw.Substring(1))
        }
    }
    return ($out -join " ")
}

# ============================================================================
#  1) RECOLECTAR PROGRAMAS INSTALADOS (desde el Registro)
# ============================================================================
Write-Host "Leyendo programas instalados..." -ForegroundColor Yellow

$uninstallPaths = @(
    "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKLM:\SOFTWARE\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*"
)

$programas = @()
foreach ($ruta in $uninstallPaths) {
    $items = Get-ItemProperty -Path $ruta -ErrorAction SilentlyContinue
    foreach ($it in $items) {
        $nombre = $it.DisplayName
        if ($null -eq $nombre -or $nombre -eq "") { continue }

        if ($it.SystemComponent -eq 1) { continue }
        if ($nombre -match "^(KB\d+|Security Update|Update for|Hotfix|Actualizaci)") { continue }
        if ($it.ReleaseType -match "Update|Hotfix") { continue }
        if ($null -ne $it.ParentKeyName -and $it.ParentKeyName -ne "") { continue }

        # Arquitectura: 1) si el fabricante la declara en el nombre, es autoritativa
        $arch = $null
        if ($nombre -match "(?i)\b(x64|amd64|64[\s\-]?bit)\b") { $arch = "64-bit" }
        elseif ($nombre -match "(?i)\barm64\b") { $arch = "ARM64" }
        elseif ($nombre -match "(?i)\b(x86|ia32|32[\s\-]?bit)\b") { $arch = "32-bit" }
        # 2) si no, se lee la cabecera PE del ejecutable real
        if (-not $arch) { $arch = Get-ExeArch (Resolve-AppExe $it) }
        # 3) ultimo recurso: la rama del registro
        if (-not $arch) {
            $arch = "64-bit"
            if ([string]$it.PSPath -match "Wow6432Node") { $arch = "32-bit" }
            elseif ($soArch -eq "32-bit") { $arch = "32-bit" }
        }

        $kb = 0
        if ($it.EstimatedSize) { $kb = [int]$it.EstimatedSize }
        $tam = ""
        if ($kb -gt 0) {
            if ($kb -ge 1024) { $tam = ("{0:N1}" -f ($kb / 1024)) + " MB" }
            else { $tam = "$kb KB" }
        }

        $pub = [string]$it.Publisher
        $esMs = $false
        if ($pub -match "Microsoft") { $esMs = $true }

        $obj = New-Object PSObject
        $obj | Add-Member -MemberType NoteProperty -Name "Nombre"       -Value (Format-TitleCase $nombre)
        $obj | Add-Member -MemberType NoteProperty -Name "Version"      -Value ([string]$it.DisplayVersion)
        $obj | Add-Member -MemberType NoteProperty -Name "Publicador"   -Value (Format-TitleCase $pub)
        $obj | Add-Member -MemberType NoteProperty -Name "Tamano"       -Value $tam
        $obj | Add-Member -MemberType NoteProperty -Name "TamanoKB"     -Value $kb
        $obj | Add-Member -MemberType NoteProperty -Name "Instalacion"  -Value (Format-InstallDate $it.InstallDate)
        $obj | Add-Member -MemberType NoteProperty -Name "Arquitectura" -Value $arch
        $obj | Add-Member -MemberType NoteProperty -Name "EsMicrosoft"  -Value $esMs
        $obj | Add-Member -MemberType NoteProperty -Name "Ubicacion"    -Value ([string]$it.InstallLocation)
        $programas += $obj
    }
}

$programas = $programas | Sort-Object Nombre, Version -Unique | Sort-Object Nombre
$progNoMs  = @($programas | Where-Object { -not $_.EsMicrosoft })
$progMs    = @($programas | Where-Object { $_.EsMicrosoft })
$totalNoMs = ($progNoMs | Measure-Object).Count
$totalMs   = ($progMs | Measure-Object).Count
$totalProg = ($programas | Measure-Object).Count
Write-Host ("  -> " + $totalNoMs + " programas (no Microsoft) + " + $totalMs + " aplicaciones Microsoft") -ForegroundColor Green

# ============================================================================
#  2) RECOLECTAR UNIDADES DE RED MAPEADAS
# ============================================================================
Write-Host "Leyendo unidades de red mapeadas..." -ForegroundColor Yellow

$mapaRed = @{}

$netKeys = Get-ChildItem -Path "HKCU:\Network" -ErrorAction SilentlyContinue
foreach ($k in $netKeys) {
    $letra = $k.PSChildName.ToUpper() + ":"
    $props = Get-ItemProperty -Path $k.PSPath -ErrorAction SilentlyContinue
    $obj = New-Object PSObject
    $obj | Add-Member -MemberType NoteProperty -Name "Letra"   -Value $letra
    $obj | Add-Member -MemberType NoteProperty -Name "Ruta"    -Value ([string]$props.RemotePath)
    $obj | Add-Member -MemberType NoteProperty -Name "Estado"  -Value "Persistente"
    $obj | Add-Member -MemberType NoteProperty -Name "Usuario" -Value ([string]$props.UserName)
    $mapaRed[$letra] = $obj
}

$wmiNet = Get-WmiObject -Class Win32_NetworkConnection -ErrorAction SilentlyContinue
foreach ($w in $wmiNet) {
    $letra = ([string]$w.LocalName).ToUpper()
    if ($letra -eq "") { continue }
    $estado = "Conectada"
    if ($w.ConnectionState) { $estado = [string]$w.ConnectionState }
    if ($mapaRed.ContainsKey($letra)) {
        $mapaRed[$letra].Estado = $estado
        if (-not $mapaRed[$letra].Ruta) { $mapaRed[$letra].Ruta = [string]$w.RemoteName }
        if (-not $mapaRed[$letra].Usuario) { $mapaRed[$letra].Usuario = [string]$w.UserName }
    } else {
        $obj = New-Object PSObject
        $obj | Add-Member -MemberType NoteProperty -Name "Letra"   -Value $letra
        $obj | Add-Member -MemberType NoteProperty -Name "Ruta"    -Value ([string]$w.RemoteName)
        $obj | Add-Member -MemberType NoteProperty -Name "Estado"  -Value $estado
        $obj | Add-Member -MemberType NoteProperty -Name "Usuario" -Value ([string]$w.UserName)
        $mapaRed[$letra] = $obj
    }
}

$unidades = $mapaRed.Values | Sort-Object Letra
$totalRed = ($unidades | Measure-Object).Count
Write-Host ("  -> " + $totalRed + " unidades de red encontradas") -ForegroundColor Green

# ============================================================================
#  3) EXPORTAR CSV
# ============================================================================
if ($totalProg -gt 0) { $programas | Select-Object Nombre,Version,Publicador,Tamano,Instalacion,Arquitectura,EsMicrosoft,Ubicacion | Export-Csv -Path $csvProg -NoTypeInformation -Encoding UTF8 }
if ($totalRed  -gt 0) { $unidades  | Export-Csv -Path $csvRed  -NoTypeInformation -Encoding UTF8 }

# ============================================================================
#  4) GENERAR REPORTE HTML
# ============================================================================
Write-Host "Generando reporte HTML..." -ForegroundColor Yellow

# ---- CSS (estatico, compatible IE) ----
$css = @'
<style>
* { box-sizing: border-box; }
body { font-family: "Segoe UI", Tahoma, Arial, sans-serif; margin:0; background:#eef2f7; color:#1f2937; }
.header { background:#005A24; background-image: linear-gradient(135deg,#005A24 0%,#007D32 100%); color:#fff; padding:24px 32px; position:relative; }
.header h1 { margin:0; font-size:24px; font-weight:600; }
.header .sub { margin-top:6px; font-size:13px; color:#cbd5e1; }
.meta { display:block; margin-top:14px; font-size:13px; overflow:hidden; }
.meta span { display:inline-block; background:rgba(255,255,255,0.12); padding:5px 12px; border-radius:4px; margin:3px 6px 3px 0; }
.tagline { float:right; max-width:330px; margin-top:14px; margin-left:16px; background:rgba(255,255,255,0.12); padding:5px 12px; border-radius:4px; text-align:right; font-style:italic; font-weight:600; font-size:13px; color:#eafaf0; }
.hbtns { position:absolute; top:20px; right:32px; }
.hbtn { background:rgba(255,255,255,0.18); border:none; color:#fff; padding:8px 14px; border-radius:4px; cursor:pointer; font-size:13px; font-weight:600; margin-left:8px; }
.hbtn:hover { background:rgba(255,255,255,0.32); }
.container { padding:24px 32px; }
.cards { margin-bottom:22px; }
.card { display:inline-block; vertical-align:top; background:#fff; border-radius:8px; padding:18px 22px; margin-right:16px; border-left:4px solid #007D32; min-width:180px; box-shadow:0 1px 3px rgba(0,0,0,0.08); cursor:pointer; }
.card:hover { box-shadow:0 4px 12px rgba(0,0,0,0.15); }
.card .num { font-size:30px; font-weight:700; color:#005A24; }
.card .lbl { font-size:13px; color:#6b7280; margin-top:2px; }
.card.ms { border-left-color:#00A94F; } .card.ms .num { color:#007D32; }
.card.red { border-left-color:#0d9488; } .card.red .num { color:#0d9488; }
.card.active { box-shadow:0 0 0 2px #007D32 inset; border-color:#007D32; }
.card.ms.active { box-shadow:0 0 0 2px #00A94F inset; border-color:#00A94F; }
.card.red.active { box-shadow:0 0 0 2px #0d9488 inset; border-color:#0d9488; }
.section { background:#fff; border-radius:8px; padding:20px; margin-bottom:22px; box-shadow:0 1px 3px rgba(0,0,0,0.08); }
.section h2 { margin:0 0 14px 0; font-size:17px; color:#005A24; }
.tabs { border-bottom:2px solid #e5e7eb; margin-bottom:16px; }
.tab { padding:9px 16px; border:none; background:none; color:#6b7280; cursor:pointer; font-size:14px; font-weight:600; border-bottom:3px solid transparent; }
.tab:hover { color:#007D32; }
.tab.active { color:#007D32; border-bottom-color:#007D32; }
.tools { margin-bottom:12px; }
.search { width:100%; max-width:380px; padding:9px 12px; border:1px solid #cbd5e1; border-radius:6px; font-size:14px; }
.btn { padding:8px 14px; border:1px solid #cbd5e1; border-radius:6px; background:#f8fafc; color:#334155; cursor:pointer; font-size:13px; font-weight:600; margin-left:6px; }
.btn:hover { border-color:#007D32; color:#007D32; }
table { border-collapse:collapse; width:100%; font-size:13px; }
th, td { text-align:left; padding:9px 12px; border-bottom:1px solid #e5e7eb; }
th { background:#f1f5f9; color:#334155; font-weight:600; cursor:pointer; }
th:hover { background:#e2e8f0; }
tr:nth-child(even) td { background:#fafbfc; }
tr:hover td { background:#eafaf0; }
.badge { display:inline-block; padding:2px 8px; border-radius:10px; font-size:11px; font-weight:600; }
.badge.b64 { background:#dbeafe; color:#1e40af; }
.badge.b32 { background:#fef3c7; color:#92400e; }
.badge.on  { background:#d1fae5; color:#065f46; }
.badge.off { background:#fee2e2; color:#991b1b; }
.badge.per { background:#e0f2fe; color:#075985; }
.copybtn { padding:4px 11px; border:1px solid #007D32; border-radius:5px; background:#fff; color:#007D32; cursor:pointer; font-size:12px; font-weight:600; }
.copybtn:hover { background:#007D32; color:#fff; }
.copybtn.ok { background:#10b981; border-color:#10b981; color:#fff; }
.empty { color:#9ca3af; font-style:italic; padding:12px; text-align:center; }
.footer { text-align:center; color:#9ca3af; font-size:12px; padding:18px; }
</style>
'@

# ---- JS (estatico, compatible IE8+) ----
$js = @'
<script type="text/javascript">
function filterTable(inputId, tableId, counterId) {
  var input = document.getElementById(inputId);
  var filter = input.value.toLowerCase();
  var rows = document.getElementById(tableId).getElementsByTagName("tr");
  var count = 0;
  for (var i = 1; i < rows.length; i++) {
    var txt = rows[i].textContent || rows[i].innerText;
    if (txt.toLowerCase().indexOf(filter) > -1) { rows[i].style.display = ""; count++; }
    else { rows[i].style.display = "none"; }
  }
  var c = document.getElementById(counterId);
  if (c) { c.innerHTML = count; }
}
function sortTable(tableId, col) {
  var table = document.getElementById(tableId);
  var switching = true, dir = "asc", switchcount = 0;
  while (switching) {
    switching = false;
    var rows = table.rows, i;
    for (i = 1; i < rows.length - 1; i++) {
      var shouldSwitch = false;
      var x = rows[i].getElementsByTagName("td")[col];
      var y = rows[i + 1].getElementsByTagName("td")[col];
      if (!x || !y) { continue; }
      var xv, yv, sx = x.getAttribute("data-sort"), sy = y.getAttribute("data-sort");
      if (sx !== null && sy !== null) { xv = parseFloat(sx); yv = parseFloat(sy); }
      else { xv = (x.textContent || x.innerText).toLowerCase(); yv = (y.textContent || y.innerText).toLowerCase(); }
      if (dir == "asc") { if (xv > yv) { shouldSwitch = true; break; } }
      else { if (xv < yv) { shouldSwitch = true; break; } }
    }
    if (shouldSwitch) {
      rows[i].parentNode.insertBefore(rows[i + 1], rows[i]);
      switching = true; switchcount++;
    } else {
      if (switchcount == 0 && dir == "asc") { dir = "desc"; switching = true; }
    }
  }
}
function showTab(tab) {
  var tabs = ["prog", "ms", "red"], base = { prog: "card", ms: "card ms", red: "card red" };
  for (var i = 0; i < tabs.length; i++) {
    var t = tabs[i];
    document.getElementById("tab-" + t).style.display = (t == tab) ? "block" : "none";
    document.getElementById("btn-" + t).className = (t == tab) ? "tab active" : "tab";
    var cd = document.getElementById("card-" + t);
    if (cd) { cd.className = base[t] + (t == tab ? " active" : ""); }
  }
}
function copyToClipboard(text) {
  if (window.clipboardData && window.clipboardData.setData) { window.clipboardData.setData("Text", text); return true; }
  if (navigator.clipboard && navigator.clipboard.writeText) { navigator.clipboard.writeText(text); return true; }
  var ta = document.createElement("textarea"); ta.value = text; document.body.appendChild(ta); ta.select();
  try { document.execCommand("copy"); } catch (e) {} document.body.removeChild(ta); return true;
}
function copyDrive(btn) {
  var span = btn.parentNode.getElementsByTagName("span")[0];
  copyToClipboard(span.textContent || span.innerText);
  var old = btn.innerHTML; btn.innerHTML = "Copiado!"; btn.className = "copybtn ok";
  setTimeout(function () { btn.innerHTML = old; btn.className = "copybtn"; }, 1400);
}
function getAllDriveCmds() {
  var rows = document.getElementById("tblRed").rows, out = [];
  for (var i = 1; i < rows.length; i++) {
    if (rows[i].style.display == "none") continue;
    var sp = rows[i].getElementsByTagName("span");
    for (var j = 0; j < sp.length; j++) {
      if (sp[j].className == "cmd") { out.push(sp[j].textContent || sp[j].innerText); }
    }
  }
  return out;
}
function copyAllDrives() {
  var cmds = getAllDriveCmds();
  if (!cmds.length) { alert("No hay unidades para copiar."); return; }
  copyToClipboard(cmds.join("\r\n"));
  alert("Se copiaron " + cmds.length + " comandos 'net use'. Peguelos en CMD en el equipo nuevo.");
}
function downloadBat(filename) {
  var cmds = getAllDriveCmds();
  if (!cmds.length) { alert("No hay unidades para exportar."); return; }
  var txt = "@echo off\r\nrem Mapeo de unidades de red\r\n" + cmds.join("\r\n") + "\r\npause\r\n";
  saveBlob(txt, filename, "application/bat");
}
function exportCSV(tableId, filename) {
  var rows = document.getElementById(tableId).rows, out = [];
  for (var i = 0; i < rows.length; i++) {
    if (rows[i].style.display == "none") continue;
    var cells = rows[i].cells, line = [];
    for (var j = 0; j < cells.length; j++) {
      if (cells[j].className == "actioncell") continue;
      var txt = (cells[j].textContent || cells[j].innerText).replace(/"/g, '""').replace(/\s+/g, ' ');
      txt = txt.replace(/net use.*$/, "");
      line.push('"' + txt + '"');
    }
    out.push(line.join(","));
  }
  saveBlob("\uFEFF" + out.join("\r\n"), filename, "text/csv;charset=utf-8;");
}
function saveReport(filename) {
  var html = "<!DOCTYPE html>\r\n" + document.documentElement.outerHTML;
  saveBlob(html, filename, "text/html;charset=utf-8;");
}
function saveBlob(content, filename, type) {
  if (window.navigator && window.navigator.msSaveOrOpenBlob) {
    var blobIE = new Blob([content], { type: type });
    window.navigator.msSaveOrOpenBlob(blobIE, filename); return;
  }
  try {
    var blob = new Blob([content], { type: type });
    var a = document.createElement("a");
    a.href = URL.createObjectURL(blob); a.download = filename;
    document.body.appendChild(a); a.click(); document.body.removeChild(a);
  } catch (e) {
    alert("Su navegador no permite la descarga directa. El reporte y los CSV ya estan guardados en la carpeta 'Reportes' junto al script.");
  }
}
</script>
'@

# ---- Constructor de filas de programas ----
function Build-ProgRows($col) {
    $cnt = ($col | Measure-Object).Count
    if ($cnt -eq 0) { return "<tr><td colspan='6' class='empty'>Sin registros.</td></tr>" }
    $s = ""
    foreach ($p in $col) {
        $ac = "b64"
        if ($p.Arquitectura -eq "32-bit") { $ac = "b32" }
        $s += "<tr>"
        $s += "<td>" + (Get-SafeHtml $p.Nombre) + "</td>"
        $s += "<td>" + (Get-SafeHtml $p.Version) + "</td>"
        $s += "<td>" + (Get-SafeHtml $p.Publicador) + "</td>"
        $s += "<td data-sort='" + $p.TamanoKB + "'>" + (Get-SafeHtml $p.Tamano) + "</td>"
        $s += "<td>" + (Get-SafeHtml $p.Instalacion) + "</td>"
        $s += "<td><span class='badge " + $ac + "'>" + (Get-SafeHtml $p.Arquitectura) + "</span></td>"
        $s += "</tr>"
    }
    return $s
}
$rowsNoMs = Build-ProgRows $progNoMs
$rowsMs   = Build-ProgRows $progMs

# ---- Construir filas de unidades de red (con boton copiar) ----
$rowsRed = ""
if ($totalRed -gt 0) {
    foreach ($u in $unidades) {
        $stClass = "on"
        if ($u.Estado -match "Disconnect|Desconect|Error|Unavailable") { $stClass = "off" }
        elseif ($u.Estado -match "Persistente") { $stClass = "per" }
        $accion = ""
        if ($null -ne $u.Ruta -and $u.Ruta -ne "") {
            $cmd = "net use " + $u.Letra + ' "' + $u.Ruta + '" /persistent:yes'
            $accion = "<button class='copybtn' onclick='copyDrive(this)'>Copiar</button><span class='cmd' style='display:none'>" + (Get-SafeHtml $cmd) + "</span>"
        }
        $rowsRed += "<tr>"
        $rowsRed += "<td><strong>" + (Get-SafeHtml $u.Letra) + "</strong></td>"
        $rowsRed += "<td>" + (Get-SafeHtml $u.Ruta) + "</td>"
        $rowsRed += "<td><span class='badge " + $stClass + "'>" + (Get-SafeHtml $u.Estado) + "</span></td>"
        $rowsRed += "<td>" + (Get-SafeHtml $u.Usuario) + "</td>"
        $rowsRed += "<td class='actioncell'>" + $accion + "</td>"
        $rowsRed += "</tr>"
    }
} else {
    $rowsRed = "<tr><td colspan='5' class='empty'>No se encontraron unidades de red mapeadas.</td></tr>"
}

# ---- Ensamblar HTML ----
$html = "<!DOCTYPE html>`r`n<html lang='es'>`r`n<head>`r`n<meta charset='UTF-8'>`r`n"
$html += "<meta http-equiv='X-UA-Compatible' content='IE=edge'>`r`n"
$html += "<title>Inventario - " + (Get-SafeHtml $equipo) + "</title>`r`n"
$html += $css + "`r`n</head>`r`n<body>`r`n"

$html += "<div class='header'>"
$html += "<div class='hbtns'><button class='hbtn' onclick=""saveReport('Inventario_" + $equipo + ".html')"">Guardar reporte</button></div>"
$html += "<h1>Inventario de Equipo</h1>"
$html += "<div class='sub'>Programas instalados y unidades de red mapeadas</div>"
$html += "<div class='tagline'>&#9889; &ldquo;Transformando minutos de trabajo en horas de eficiencia.&rdquo;</div>"
$html += "<div class='meta'>"
$html += "<span>PC: " + (Get-SafeHtml $equipo) + "</span>"
$html += "<span>Usuario: " + (Get-SafeHtml $usuario) + "</span>"
$html += "<span>SO: " + (Get-SafeHtml $soCaption) + " (" + (Get-SafeHtml $soArch) + ")</span>"
$html += "<span>Fecha: " + (Get-SafeHtml $fechaTxt) + "</span>"
$html += "</div>"
$html += "</div>"

$html += "<div class='container'>"

# Tarjetas resumen (3, clicables)
$html += "<div class='cards'>"
$html += "<div class='card active' id='card-prog' onclick=""showTab('prog')""><div class='num'>" + $totalNoMs + "</div><div class='lbl'>Programas Instalados</div></div>"
$html += "<div class='card ms' id='card-ms' onclick=""showTab('ms')""><div class='num'>" + $totalMs + "</div><div class='lbl'>Aplicaciones Microsoft</div></div>"
$html += "<div class='card red' id='card-red' onclick=""showTab('red')""><div class='num'>" + $totalRed + "</div><div class='lbl'>Unidades de Red</div></div>"
$html += "</div>"

# Seccion con pestanas (Programas / Microsoft / Unidades de Red)
$html += "<div class='section'>"
$html += "<div class='tabs'>"
$html += "<button id='btn-prog' class='tab active' onclick=""showTab('prog')"">Programas Instalados (" + $totalNoMs + ")</button>"
$html += "<button id='btn-ms' class='tab' onclick=""showTab('ms')"">Aplicaciones Microsoft (" + $totalMs + ")</button>"
$html += "<button id='btn-red' class='tab' onclick=""showTab('red')"">Unidades de Red (" + $totalRed + ")</button>"
$html += "</div>"

# Pestana: Programas
$html += "<div id='tab-prog'>"
$html += "<h2>Programas Instalados (<span id='countProg'>" + $totalNoMs + "</span>)</h2>"
$html += "<div class='tools'>"
$html += "<input type='text' id='searchProg' class='search' onkeyup=""filterTable('searchProg','tblProg','countProg')"" placeholder='Buscar programa, version o publicador...'>"
$html += "<button class='btn' onclick=""exportCSV('tblProg','Programas_" + $equipo + ".csv')"">Exportar CSV</button>"
$html += "</div>"
$html += "<table id='tblProg'><thead><tr>"
$html += "<th onclick='sortTable(""tblProg"",0)'>Nombre &#8645;</th>"
$html += "<th onclick='sortTable(""tblProg"",1)'>Version &#8645;</th>"
$html += "<th onclick='sortTable(""tblProg"",2)'>Publicador &#8645;</th>"
$html += "<th onclick='sortTable(""tblProg"",3)'>Tamano &#8645;</th>"
$html += "<th onclick='sortTable(""tblProg"",4)'>Instalacion &#8645;</th>"
$html += "<th onclick='sortTable(""tblProg"",5)'>Arq. &#8645;</th>"
$html += "</tr></thead><tbody>"
$html += $rowsNoMs
$html += "</tbody></table></div>"

# Pestana: Microsoft
$html += "<div id='tab-ms' style='display:none'>"
$html += "<h2>Aplicaciones Microsoft (<span id='countMs'>" + $totalMs + "</span>)</h2>"
$html += "<div class='tools'>"
$html += "<input type='text' id='searchMs' class='search' onkeyup=""filterTable('searchMs','tblMs','countMs')"" placeholder='Buscar aplicacion Microsoft...'>"
$html += "<button class='btn' onclick=""exportCSV('tblMs','Microsoft_" + $equipo + ".csv')"">Exportar CSV</button>"
$html += "</div>"
$html += "<table id='tblMs'><thead><tr>"
$html += "<th onclick='sortTable(""tblMs"",0)'>Nombre &#8645;</th>"
$html += "<th onclick='sortTable(""tblMs"",1)'>Version &#8645;</th>"
$html += "<th onclick='sortTable(""tblMs"",2)'>Publicador &#8645;</th>"
$html += "<th onclick='sortTable(""tblMs"",3)'>Tamano &#8645;</th>"
$html += "<th onclick='sortTable(""tblMs"",4)'>Instalacion &#8645;</th>"
$html += "<th onclick='sortTable(""tblMs"",5)'>Arq. &#8645;</th>"
$html += "</tr></thead><tbody>"
$html += $rowsMs
$html += "</tbody></table></div>"

# Pestana: Unidades de Red
$html += "<div id='tab-red' style='display:none'>"
$html += "<h2>Unidades de Red (<span id='countRed'>" + $totalRed + "</span>)</h2>"
$html += "<div class='tools'>"
$html += "<input type='text' id='searchRed' class='search' onkeyup=""filterTable('searchRed','tblRed','countRed')"" placeholder='Buscar unidad, ruta o usuario...'>"
$html += "<button class='btn' onclick='copyAllDrives()'>Copiar todas</button>"
$html += "<button class='btn' onclick=""downloadBat('Mapear_Unidades_" + $equipo + ".bat')"">Descargar .bat</button>"
$html += "<button class='btn' onclick=""exportCSV('tblRed','UnidadesRed_" + $equipo + ".csv')"">Exportar CSV</button>"
$html += "</div>"
$html += "<table id='tblRed'><thead><tr>"
$html += "<th onclick='sortTable(""tblRed"",0)'>Letra &#8645;</th>"
$html += "<th onclick='sortTable(""tblRed"",1)'>Ruta de red (UNC) &#8645;</th>"
$html += "<th onclick='sortTable(""tblRed"",2)'>Estado &#8645;</th>"
$html += "<th onclick='sortTable(""tblRed"",3)'>Usuario &#8645;</th>"
$html += "<th>Accion</th>"
$html += "</tr></thead><tbody>"
$html += $rowsRed
$html += "</tbody></table></div>"

$html += "</div>" # fin section con pestanas

$html += "</div>" # container
$html += "<div class='footer'>Generado el " + (Get-SafeHtml $fechaTxt) + " &bull; Herramienta de Inventario Portable</div>"
$html += $js
$html += "`r`n</body>`r`n</html>"

$html | Out-File -FilePath $htmlFile -Encoding UTF8

Write-Host ""
Write-Host "==================================================" -ForegroundColor Green
Write-Host "  REPORTE GENERADO CORRECTAMENTE" -ForegroundColor Green
Write-Host "==================================================" -ForegroundColor Green
Write-Host "  HTML : $htmlFile"
Write-Host "  CSV  : $csvProg"
Write-Host "  CSV  : $csvRed"
Write-Host ""

# Abrir el reporte con varios metodos (Win 7 a veces bloquea Start-Process)
$abierto = $false
try { Start-Process -FilePath $htmlFile -ErrorAction Stop; $abierto = $true } catch {}
if (-not $abierto) { try { Invoke-Item -LiteralPath $htmlFile -ErrorAction Stop; $abierto = $true } catch {} }
if (-not $abierto) { Write-Host ("  (Abra manualmente: " + $htmlFile + ")") -ForegroundColor Yellow }
if (-not $abierto) { Write-Host "  (No se pudo abrir automaticamente. Abra manualmente: $htmlFile)" -ForegroundColor Yellow }
