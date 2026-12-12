# ============================================================================
#  INVENTARIO COMPARATIVO DE EQUIPOS
#  Escanea el equipo NUEVO (actual) y levanta un pequeno servidor local
#  (127.0.0.1, sin admin) que sirve un HTML interactivo. Se carga el CSV del
#  equipo RETIRADO y se comparan los programas instalados.
#  El boton "Actualizar equipo" vuelve a escanear en vivo el equipo actual:
#  a medida que se instalan programas, pasan de rojo (No Instalado) a verde
#  (Instalado) sin cerrar ni regenerar nada.
#  Comparacion inteligente por Nombre (coincidencia difusa por tokens).
#  NO usa el publicador para decidir (evita falsos "no instalados" por
#  diferencias de fabricante). Tolera variaciones de nombre y version.
#    Verde = Instalado    (esta en el equipo nuevo)
#    Rojo  = No Instalado (estaba en el retirado, NO esta en el nuevo)
#  Uso: ejecutar "Ejecutar_Comparador.bat" (no requiere instalacion).
#  IMPORTANTE: mantenga abierta la ventana negra mientras usa la herramienta.
#  Parametro opcional: -OutputDir <ruta>
# ============================================================================
param([string]$OutputDir)

$ErrorActionPreference = "SilentlyContinue"

# ---- Rutas de salida --------------------------------------------------------
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
if (-not [string]::IsNullOrEmpty($OutputDir)) { $reportDir = $OutputDir }
else { $reportDir = Join-Path $scriptDir "Reportes" }

$reportOk = $false
try {
    if (-not (Test-Path -LiteralPath $reportDir)) {
        New-Item -ItemType Directory -Path $reportDir -ErrorAction Stop | Out-Null
    }
    $pruebaTmp = Join-Path $reportDir ("_test_" + $PID + ".tmp")
    Set-Content -LiteralPath $pruebaTmp -Value "x" -ErrorAction Stop
    if (Test-Path -LiteralPath $pruebaTmp) { [IO.File]::Delete($pruebaTmp) }
    $reportOk = $true
} catch { $reportOk = $false }
if (-not $reportOk) {
    $reportDir = Join-Path $env:USERPROFILE "Inventario_Reportes"
    if (-not (Test-Path -LiteralPath $reportDir)) { New-Item -ItemType Directory -Path $reportDir -Force | Out-Null }
    Write-Host ("  (Aviso: no se pudo escribir en '" + $OutputDir + "'. Se guardara localmente en: " + $reportDir + ")") -ForegroundColor Yellow
}

$equipo   = $env:COMPUTERNAME
$usuario  = $env:USERNAME
$fecha    = Get-Date -Format "yyyyMMdd_HHmmss"
$fechaTxt = Get-Date -Format "dd/MM/yyyy HH:mm:ss"
$htmlFile = Join-Path $reportDir ("Comparador_" + $equipo + "_" + $fecha + ".html")

Write-Host ""
Write-Host "==================================================" -ForegroundColor Cyan
Write-Host "  INVENTARIO COMPARATIVO" -ForegroundColor Cyan
Write-Host "==================================================" -ForegroundColor Cyan
Write-Host "  Equipo NUEVO: $equipo"
Write-Host "  Usuario     : $usuario"
Write-Host "  Fecha       : $fechaTxt"
Write-Host ""

# ---- Info del SO ------------------------------------------------------------
$os = Get-CimInstance -ClassName Win32_OperatingSystem
$soCaption = $os.Caption
$soArch    = $os.OSArchitecture

# ---- Funciones auxiliares ---------------------------------------------------
function Get-SafeHtml($text) {
    if ($null -eq $text) { return "" }
    return ([string]$text).Replace("&","&amp;").Replace("<","&lt;").Replace(">","&gt;").Replace('"',"&quot;")
}

$conectores = @("de","del","la","las","los","el","y","e","o","u","en","con","para","por","a","al","the","of","and","or","for","to","in","on","un","una")
function Format-TitleCase($text) {
    if ([string]::IsNullOrWhiteSpace($text)) { return "" }
    $words = ([string]$text).Trim() -split "\s+"
    $out = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt $words.Count; $i++) {
        $w = $words[$i]; if ($w -eq "") { continue }
        $lw = $w.ToLower()
        $hasUpper = $w -cmatch "[A-Z]"; $hasLower = $w -cmatch "[a-z]"
        if ($w -match "\d") { [void]$out.Add($w) }
        elseif ($hasUpper -and $hasLower) { [void]$out.Add($w) }
        elseif ($hasUpper -and -not $hasLower) {
            if ($w.Length -le 5) { [void]$out.Add($w) }
            else { [void]$out.Add($w.Substring(0,1).ToUpper() + $w.Substring(1).ToLower()) }
        }
        elseif ($i -gt 0 -and ($conectores -contains $lw)) { [void]$out.Add($lw) }
        else { [void]$out.Add($lw.Substring(0,1).ToUpper() + $lw.Substring(1)) }
    }
    return ($out -join " ")
}

# ============================================================================
#  ESCANEO DE PROGRAMAS  (funcion reutilizable: se usa al inicio y en cada /scan)
# ============================================================================
$uninstallPaths = @(
    "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKLM:\SOFTWARE\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*"
)

function Get-ProgramasArray {
    $lista = foreach ($ruta in $uninstallPaths) {
        Get-ItemProperty -Path $ruta -ErrorAction SilentlyContinue | ForEach-Object {
            $nombre = $_.DisplayName
            if ([string]::IsNullOrWhiteSpace($nombre)) { return }
            if ($_.SystemComponent -eq 1) { return }
            if ($nombre -match "^(KB\d+|Security Update|Update for|Hotfix|Actualizaci)") { return }
            if ($_.ReleaseType -match "Update|Hotfix") { return }
            if (-not [string]::IsNullOrEmpty($_.ParentKeyName)) { return }

            $pub  = [string]$_.Publisher
            $esMs = ($pub -match "Microsoft")

            [pscustomobject]@{
                Nombre      = Format-TitleCase $nombre
                Version     = [string]$_.DisplayVersion
                Publicador  = Format-TitleCase $pub
                EsMicrosoft = [bool]$esMs
            }
        }
    }
    return @($lista | Sort-Object Nombre, Version -Unique | Sort-Object Nombre)
}

# Devuelve el JSON (arreglo) de los programas instalados actualmente
function Get-ProgramasJson {
    $arr = Get-ProgramasArray | Select-Object Nombre, Version, Publicador, EsMicrosoft
    $j = ConvertTo-Json -InputObject @($arr) -Depth 3 -Compress
    if ($null -eq $j) { $j = "[]" }
    if (-not $j.StartsWith("[")) { $j = "[" + $j + "]" }
    return $j
}

Write-Host "Escaneando programas del equipo nuevo..." -ForegroundColor Yellow
$programas = Get-ProgramasArray
$totalNew  = @($programas).Count
Write-Host "  -> $totalNew programas en el equipo nuevo" -ForegroundColor Green

# ---- JSON inicial incrustado en el HTML (respaldo si el servidor no responde) ----
$claveComparador = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
$json = Get-ProgramasJson
$json = $json.Replace("<","\u003c").Replace(">","\u003e")

$infoObj  = [pscustomobject]@{ PC = $equipo; Usuario = $usuario; SO = $soCaption; Arch = $soArch; Fecha = $fechaTxt; Total = $totalNew }
$infoJson = (ConvertTo-Json -InputObject $infoObj -Compress).Replace("<","\u003c").Replace(">","\u003e")

# ============================================================================
#  GENERAR HTML
# ============================================================================
Write-Host "Generando herramienta comparativa (HTML)..." -ForegroundColor Yellow

$css = @'
<style>
:root{
  --bg:#f4f6fb; --panel:#ffffff; --text:#0f172a; --muted:#64748b; --border:#e2e8f0;
  --brand:#007D32; --brand2:#00A94F; --brand3:#00612A; --row:#f8fafc; --hover:#eafaf0; --head:#f1f5f9;
  --inst:#0a7d32; --instbg:#e6f6ec; --falta:#c0281f; --faltabg:#fdeaea;
  --rev:#9a6a00; --revbg:#fbf3e0; --nuevo:#475569; --nuevobg:#eef2f7; --ms:#1a63c4;
}
[data-theme="dark"]{
  --bg:#0b1120; --panel:#151c2c; --text:#e2e8f0; --muted:#94a3b8; --border:#243044;
  --brand:#3DD17F; --brand2:#2FD98C; --brand3:#66E08A; --row:#1a2234; --hover:#16301f; --head:#1c2536;
  --inst:#7ee2a8; --instbg:#0f2a1b; --falta:#f7a6a0; --faltabg:#2c1414;
  --rev:#f0cf87; --revbg:#2b2410; --nuevo:#a9b6c8; --nuevobg:#1a2234; --ms:#7ba7f5;
}
*{box-sizing:border-box;}
body{font-family:"Segoe UI Variable","Segoe UI",system-ui,-apple-system,sans-serif;margin:0;background:var(--bg);color:var(--text);}
.header{background:linear-gradient(135deg,var(--brand) 0%,var(--brand2) 100%);color:#fff;padding:26px 34px;position:relative;}
.header h1{margin:0;font-size:25px;font-weight:700;}
.header .sub{margin-top:6px;font-size:13px;opacity:.92;}
.metarow{margin-top:14px;display:flex;justify-content:space-between;align-items:center;gap:18px;flex-wrap:wrap;}
.meta{display:flex;flex-wrap:wrap;gap:8px;}
.meta span{background:rgba(255,255,255,.16);padding:6px 13px;border-radius:20px;font-size:12.5px;font-weight:500;}
.tagline{display:flex;align-items:center;gap:8px;background:rgba(255,255,255,.16);padding:6px 13px;border-radius:20px;font-style:italic;font-weight:600;font-size:13px;text-align:right;white-space:nowrap;}
.tagline .star{font-style:normal;font-size:15px;}
.hbtns{position:absolute;top:22px;right:30px;display:flex;gap:10px;}
.hbtn{background:rgba(255,255,255,.18);border:none;color:#fff;padding:9px 15px;border-radius:20px;cursor:pointer;font-size:13px;font-weight:600;}
.hbtn:hover{background:rgba(255,255,255,.32);}
.hbtn-upd{background:rgba(255,255,255,.9);color:var(--brand3);}
.hbtn-upd:hover{background:#fff;color:var(--brand3);}
.toast{position:fixed;left:50%;bottom:26px;transform:translateX(-50%) translateY(20px);background:var(--brand3);color:#fff;padding:12px 22px;border-radius:10px;font-size:13.5px;font-weight:600;box-shadow:0 8px 26px rgba(0,0,0,.25);opacity:0;pointer-events:none;transition:opacity .25s,transform .25s;z-index:9999;}
.toast.show{opacity:1;transform:translateX(-50%) translateY(0);}
.container{padding:24px 34px;max-width:1350px;margin:0 auto;}
.loadbox{background:var(--panel);border:2px dashed var(--brand);border-radius:14px;padding:22px 24px;margin-bottom:22px;display:flex;align-items:center;gap:18px;flex-wrap:wrap;}
.loadbox .big{font-size:15px;font-weight:700;}
.loadbox .hint{font-size:12.5px;color:var(--muted);margin-top:3px;}
.loadbtn{background:var(--brand);color:#fff;border:none;padding:12px 22px;border-radius:10px;cursor:pointer;font-size:14px;font-weight:700;}
.loadbtn:hover{background:var(--brand3);}
.fname{font-size:13px;color:var(--muted);}
.cards{display:flex;flex-wrap:wrap;gap:16px;margin-bottom:22px;}
.card{flex:1;min-width:160px;background:var(--panel);border-radius:14px;padding:18px 20px;box-shadow:0 4px 18px rgba(0,0,0,.06);border:1px solid var(--border);position:relative;overflow:hidden;cursor:pointer;transition:transform .15s,box-shadow .15s;}
.card:hover{transform:translateY(-2px);box-shadow:0 8px 26px rgba(0,0,0,.12);}
.card:before{content:"";position:absolute;left:0;top:0;bottom:0;width:5px;}
.card.inst:before{background:var(--inst);} .card.falta:before{background:var(--falta);}
.card.rev:before{background:var(--rev);} .card.nuevo:before{background:var(--nuevo);} .card.ms:before{background:var(--ms);}
.card.active{border-width:2px;}
.card.inst.active{box-shadow:0 0 0 2px var(--inst) inset;border-color:var(--inst);}
.card.falta.active{box-shadow:0 0 0 2px var(--falta) inset;border-color:var(--falta);}
.card.rev.active{box-shadow:0 0 0 2px var(--rev) inset;border-color:var(--rev);}
.card.nuevo.active{box-shadow:0 0 0 2px var(--nuevo) inset;border-color:var(--nuevo);}
.card.ms.active{box-shadow:0 0 0 2px var(--ms) inset;border-color:var(--ms);}
.card .hintclick{font-size:10.5px;color:var(--muted);margin-top:5px;opacity:.75;}
.card .num{font-size:34px;font-weight:800;line-height:1;}
.card.inst .num{color:var(--inst);} .card.falta .num{color:var(--falta);}
.card.rev .num{color:var(--rev);} .card.nuevo .num{color:var(--nuevo);} .card.ms .num{color:var(--ms);}
.card.pulse{animation:cardPulse .7s ease;}
@keyframes cardPulse{0%{transform:scale(1);}40%{transform:scale(1.04);}100%{transform:scale(1);}}
.btn-x{padding:5px 11px;border:1px solid var(--falta);background:var(--faltabg);color:var(--falta);border-radius:8px;cursor:pointer;font-size:12px;font-weight:700;white-space:nowrap;}
.btn-x:hover{background:var(--falta);color:#fff;}
.muted-dash{color:var(--muted);opacity:.5;}
.warn-descartar{margin:0 0 12px;padding:10px 14px;border-radius:10px;background:var(--faltabg);border-left:4px solid var(--falta);color:var(--falta);font-size:13px;font-weight:600;}
.dismisshint{margin-top:8px;font-size:12.5px;color:var(--muted);}
.dismisshint a{color:var(--brand);font-weight:700;}
.autohint{margin-top:10px;font-size:12.5px;color:var(--brand3);font-weight:600;}
[data-theme="dark"] .autohint{color:var(--brand);}
.card .lbl{font-size:12.5px;color:var(--muted);margin-top:7px;font-weight:600;}
.section{background:var(--panel);border-radius:14px;padding:22px;box-shadow:0 4px 18px rgba(0,0,0,.06);border:1px solid var(--border);}
.tabs{display:flex;gap:8px;margin-bottom:16px;border-bottom:2px solid var(--border);}
.tab{padding:11px 20px;border:none;background:none;color:var(--muted);cursor:pointer;font-size:14.5px;font-weight:700;border-bottom:3px solid transparent;margin-bottom:-2px;}
.tab:hover{color:var(--brand);}
.tab.active{color:var(--brand);border-bottom-color:var(--brand);}
.tools{display:flex;gap:10px;flex-wrap:wrap;align-items:center;margin-bottom:14px;}
.search{padding:10px 13px;border:1px solid var(--border);border-radius:10px;font-size:14px;background:var(--bg);color:var(--text);min-width:260px;outline:none;}
.search:focus{border-color:var(--brand);}
select.filter{padding:10px 12px;border:1px solid var(--border);border-radius:10px;background:var(--bg);color:var(--text);font-size:13.5px;cursor:pointer;}
.btn{padding:9px 15px;border:1px solid var(--border);border-radius:10px;background:var(--bg);color:var(--text);cursor:pointer;font-size:13px;font-weight:600;}
.btn:hover{border-color:var(--brand);color:var(--brand);}
.tablewrap{overflow-x:auto;border-radius:10px;border:1px solid var(--border);}
table{border-collapse:collapse;width:100%;font-size:13.5px;}
th,td{text-align:left;padding:10px 13px;border-bottom:1px solid var(--border);}
th{background:var(--head);font-weight:600;white-space:nowrap;position:sticky;top:0;}
.badge{display:inline-block;padding:3px 11px;border-radius:12px;font-size:11px;font-weight:800;white-space:nowrap;}
.b-inst{background:var(--instbg);color:var(--inst);} .b-falta{background:var(--faltabg);color:var(--falta);}
.b-rev{background:var(--revbg);color:var(--rev);} .b-nuevo{background:var(--nuevobg);color:var(--nuevo);}
tr.st-inst td:first-child{box-shadow:inset 4px 0 0 var(--inst);} 
tr.st-falta td{background:var(--faltabg);} tr.st-falta td:first-child{box-shadow:inset 4px 0 0 var(--falta);}
tr.st-rev td{background:var(--revbg);} tr.st-rev td:first-child{box-shadow:inset 4px 0 0 var(--rev);}
tr.st-nuevo td{color:var(--muted);}
tr:hover td{filter:brightness(0.98);}
.empty{color:var(--muted);font-style:italic;padding:18px;text-align:center;}
.footer{text-align:center;color:var(--muted);font-size:12px;padding:22px;}
.hidden{display:none;}
</style>
'@

$js = @'
<script>
var RESULT = { prog: [], ms: [] };
var LOADED = false;
var RETIRED = null;   // inventario del equipo retirado en memoria
var DISMISSED = {};   // apps descartadas manualmente de "No Instalados" (clave = nombre normalizado)
var AUTO_TIMER = null; // auto-actualizacion periodica
var AUTO_SECS = 20;    // segundos entre re-escaneos automaticos
var SCANNING = false;  // evita solapar escaneos

function esc(s){ s=(s==null?"":""+s); return s.replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;"); }
function set(id,v){ var e=document.getElementById(id); if(e) e.textContent=v; }
function stripAccents(s){ try{ return s.normalize("NFD").replace(/[\u0300-\u036f]/g,""); }catch(e){ return s; } }
function normName(s){
  s=(s||"").toLowerCase(); s=stripAccents(s);
  s=s.replace(/\(.*?\)/g," ");
  s=s.replace(/\b(x64|x86|amd64|arm64|ia32|32[\s\-]?bit|64[\s\-]?bit)\b/g," ");
  s=s.replace(/\bv?\d+([._]\d+)*\b/g," ");
  s=s.replace(/[^a-z0-9]+/g," ");
  return s.replace(/\s+/g," ").trim();
}
function normPub(s){
  s=(s||"").toLowerCase(); s=stripAccents(s);
  s=s.replace(/\b(inc|incorporated|corp|corporation|llc|ltd|limited|gmbh|s\.?a\.?|co|company|the|srl|sas)\b/g," ");
  s=s.replace(/[^a-z0-9]+/g," ");
  return s.replace(/\s+/g," ").trim();
}
function keyOf(n,p){ return normName(n)+"|"+normPub(p); }

// Palabras genericas que no aportan a la identificacion del programa
var STOPWORDS = {"the":1,"de":1,"del":1,"la":1,"el":1,"los":1,"las":1,"and":1,"or":1,"for":1,
  "edition":1,"version":1,"software":1,"application":1,"app":1,"program":1,"tool":1,"suite":1,
  "setup":1,"installer":1,"update":1,"service":1,"pack":1,"runtime":1,"redistributable":1,"redist":1};
// Convierte un nombre en su conjunto de tokens significativos (sin duplicados)
function tokenize(s){
  var parts=normName(s).split(" "), out=[], seen={};
  for(var i=0;i<parts.length;i++){
    var w=parts[i];
    if(w.length<2) continue;      // descarta letras/simbolos sueltos
    if(STOPWORDS[w]) continue;    // descarta palabras genericas
    if(seen[w]) continue;
    seen[w]=1; out.push(w);
  }
  // Si tras filtrar no queda nada, usar los tokens crudos como respaldo
  if(!out.length){
    for(i=0;i<parts.length;i++){ if(parts[i].length>=2 && !seen[parts[i]]){ seen[parts[i]]=1; out.push(parts[i]); } }
  }
  return out;
}
// Coincidencia difusa entre dos listas de tokens (ignora el publicador)
function sameProgram(a,b){
  if(!a.length || !b.length) return false;
  var setB={}, shared=0, i;
  for(i=0;i<b.length;i++) setB[b[i]]=1;
  for(i=0;i<a.length;i++) if(setB[a[i]]) shared++;
  if(!shared) return false;
  var minLen = Math.min(a.length,b.length);
  var dice   = (2*shared)/(a.length+b.length); // coeficiente de Dice
  var overlap= shared/minLen;                  // uno es subconjunto del otro
  if(dice>=0.6) return true;                   // nombres muy parecidos
  if(overlap>=1 && minLen>=2) return true;     // uno contiene a todos los tokens del otro
  return false;
}
function isMs(r){
  var v=r.EsMicrosoft;
  if(v===true) return true;
  if(typeof v==="string"){ var l=v.toLowerCase(); if(l==="true") return true; if(l==="false") return false; }
  return /microsoft/i.test(r.Publicador||"");
}
function estadoTxt(e){ return e==="inst"?"Instalado":"No Instalado"; }
function badge(e){ return "<span class='badge b-"+e+"'>"+estadoTxt(e)+"</span>"; }

function parseCSV(text){
  var rows=[], row=[], cur="", inQ=false;
  for(var i=0;i<text.length;i++){
    var c=text.charAt(i);
    if(inQ){
      if(c==='"'){ if(text.charAt(i+1)==='"'){ cur+='"'; i++; } else { inQ=false; } }
      else cur+=c;
    } else {
      if(c==='"') inQ=true;
      else if(c===",") { row.push(cur); cur=""; }
      else if(c==="\r"){ }
      else if(c==="\n"){ row.push(cur); rows.push(row); row=[]; cur=""; }
      else cur+=c;
    }
  }
  if(cur!=="" || row.length){ row.push(cur); rows.push(row); }
  return rows;
}

// Convierte el texto de un CSV de inventario en un arreglo de programas
function csvToArr(txt){
  var rows=parseCSV(txt);
  if(rows.length<2) return null;
  var head=rows[0], idx={};
  for(var j=0;j<head.length;j++){ idx[(head[j]||"").replace(/^\uFEFF/,"").trim()]=j; }
  if(idx["Nombre"]===undefined) return null;
  function g(rw,name){ var i=idx[name]; return (i===undefined||i>=rw.length)?"":rw[i]; }
  var arr=[];
  for(var i=1;i<rows.length;i++){
    var rw=rows[i]; if(rw.length===1 && rw[0]==="") continue;
    arr.push({ Nombre:g(rw,"Nombre"), Version:g(rw,"Version"), Publicador:g(rw,"Publicador"), EsMicrosoft:g(rw,"EsMicrosoft") });
  }
  return arr;
}

// Guarda/recupera el inventario del equipo retirado para recordarlo entre escaneos
function saveRetired(arr,name){
  RETIRED=arr;
  try{ localStorage.setItem("cmp_retirado",JSON.stringify(arr)); localStorage.setItem("cmp_retirado_name",name||""); }catch(e){}
}
function loadRetiredSaved(){
  try{ var s=localStorage.getItem("cmp_retirado"); if(s){ var a=JSON.parse(s); if(a&&a.length){ RETIRED=a; return {arr:a,name:localStorage.getItem("cmp_retirado_name")||""}; } } }catch(e){}
  return null;
}
function loadDismissed(){
  DISMISSED={};
  try{ var s=localStorage.getItem("cmp_dismissed"); if(s){ var o=JSON.parse(s); if(o&&typeof o==="object") DISMISSED=o; } }catch(e){}
}
function saveDismissed(){
  try{ localStorage.setItem("cmp_dismissed",JSON.stringify(DISMISSED)); }catch(e){}
  updateDismissHint();
}
function clearDismissed(){
  DISMISSED={}; saveDismissed();
  if(RETIRED){ compare(RETIRED); flash("Se restauraron los programas descartados en No Instalados."); }
}
function dismissCount(){ var n=0,k; for(k in DISMISSED) if(DISMISSED.hasOwnProperty(k)&&DISMISSED[k]) n++; return n; }
function isDismissed(nombre){ return !!DISMISSED[normName(nombre)]; }
function updateDismissHint(){
  var el=document.getElementById("dismissHint"); if(!el) return;
  var n=dismissCount();
  if(n>0){
    el.style.display="";
    el.innerHTML="Descartados de No Instalados: <b>"+n+"</b>. <a href=\"#\" onclick=\"clearDismissed();return false;\">Restaurar descartados</a>";
  } else { el.style.display="none"; el.innerHTML=""; }
}
function dismissFalta(nombre){
  if(!nombre) return;
  DISMISSED[normName(nombre)]=1;
  saveDismissed();
  if(RETIRED) compare(RETIRED);
  pulseCard("card-falta");
  flash("Descartado de No Instalados: "+nombre);
}
function clearRetired(){
  RETIRED=null; try{ localStorage.removeItem("cmp_retirado"); localStorage.removeItem("cmp_retirado_name"); }catch(e){}
  DISMISSED={}; try{ localStorage.removeItem("cmp_dismissed"); }catch(e){}
  LOADED=false; RESULT={prog:[],ms:[]};
  stopAutoRefresh();
  set("fileName","Ningun archivo cargado aun.");
  document.getElementById("resultArea").className="hidden";
  var autoEl=document.getElementById("autoHint"); if(autoEl) autoEl.style.display="none";
  updateDismissHint();
}

function countEstado(estado){
  var all=RESULT.prog.concat(RESULT.ms), n=0, i;
  for(i=0;i<all.length;i++) if(all[i].estado===estado) n++;
  return n;
}
function pulseCard(id){
  var el=document.getElementById(id); if(!el) return;
  el.classList.remove("pulse"); void el.offsetWidth; el.classList.add("pulse");
}
function startAutoRefresh(){
  stopAutoRefresh();
  if(!RETIRED) return;
  var autoEl=document.getElementById("autoHint");
  if(autoEl){ autoEl.style.display=""; autoEl.textContent="Auto-actualizacion cada "+AUTO_SECS+"s: Instalados / No Instalados se refrescan solos."; }
  AUTO_TIMER=setInterval(function(){
    if(document.hidden || SCANNING || !RETIRED) return;
    refreshNew(true);
  }, AUTO_SECS*1000);
}
function stopAutoRefresh(){
  if(AUTO_TIMER){ clearInterval(AUTO_TIMER); AUTO_TIMER=null; }
}

// PASO 1: cargar inventario del equipo RETIRADO
function onFile(input){
  var f=input.files[0]; if(!f) return;
  var rd=new FileReader();
  rd.onload=function(e){
    var txt=(""+e.target.result).replace(/^\uFEFF/,"");
    var arr=csvToArr(txt);
    if(arr===null){ alert("El CSV no parece un inventario valido (no tiene columna 'Nombre').\nUse el archivo *_Programas.csv que genera la herramienta de inventario."); return; }
    set("fileName", f.name+"  -  "+arr.length+" programas del equipo retirado");
    // Nuevo inventario retirado = nueva sesion de descarte
    DISMISSED={}; saveDismissed();
    saveRetired(arr, f.name);
    compare(arr);
    startAutoRefresh();
  };
  rd.readAsText(f,"UTF-8");
}

// ACTUALIZAR: recargar la lista de programas del equipo NUEVO desde un CSV recien generado
function onFileNew(input){
  var f=input.files[0]; if(!f) return;
  var rd=new FileReader();
  rd.onload=function(e){
    var txt=(""+e.target.result).replace(/^\uFEFF/,"");
    var arr=csvToArr(txt);
    if(arr===null){ alert("El CSV no parece un inventario valido (no tiene columna 'Nombre').\nUse el archivo *_Programas.csv que genera la herramienta de Inventario en ESTE equipo."); return; }
    NEW_DATA=arr;
    set("iTotal", NEW_DATA.length);
    set("iFecha", new Date().toLocaleString());
    if(RETIRED){ compare(RETIRED); flash("Lista actualizada: "+arr.length+" programas en el equipo nuevo."); }
    else { alert("Se actualizo la lista del equipo nuevo ("+arr.length+" programas).\nAhora cargue el inventario del equipo retirado para comparar."); }
  };
  rd.readAsText(f,"UTF-8");
}

// Mensaje temporal (toast)
function flash(msg){
  var t=document.getElementById("toast"); if(!t) return;
  t.textContent=msg; t.className="toast show";
  clearTimeout(window._flashT); window._flashT=setTimeout(function(){ t.className="toast"; },3500);
}

// ACTUALIZAR EN VIVO: pide al servidor local un nuevo escaneo de los programas
// instalados en ESTE equipo y refresca las vistas (rojo -> verde al instalar).
// Tambien recalcula Instalados / No Instalados / App Microsoft.
function refreshNew(silent){
  if(SCANNING) return;
  SCANNING=true;
  var btn=document.getElementById("btnUpd");
  if(btn){ btn.disabled=true; btn.textContent="\u21bb Escaneando..."; }
  var faltaAntes = LOADED ? countEstado("falta") : null;
  var instAntes  = LOADED ? countEstado("inst")  : null;
  function restore(){ SCANNING=false; if(btn){ btn.disabled=false; btn.textContent="\u21bb Actualizar equipo"; } }
  // AbortController: si el escaneo tarda demasiado, no dejar el boton colgado
  var ctrl=null, to=null;
  try{ ctrl=new AbortController(); to=setTimeout(function(){ try{ctrl.abort();}catch(e){} }, 90000); }catch(e){}
  fetch("/scan?t="+Date.now()+"&k="+encodeURIComponent(CLAVE_LOCAL),{cache:"no-store",signal:ctrl?ctrl.signal:undefined}).then(function(r){
    if(!r.ok) throw new Error("HTTP "+r.status);
    return r.json();
  }).then(function(data){
    if(to) clearTimeout(to);
    if(!data || typeof data.length!=="number") throw new Error("Respuesta invalida del servidor");
    NEW_DATA=data;
    set("iTotal", NEW_DATA.length);
    var d=new Date(); set("iFecha", d.toLocaleDateString()+" "+d.toLocaleTimeString());
    if(RETIRED){
      compare(RETIRED);
      var faltaAhora=countEstado("falta"), instAhora=countEstado("inst");
      if(faltaAntes!==null && faltaAhora!==faltaAntes) pulseCard("card-falta");
      if(instAntes!==null && instAhora!==instAntes) pulseCard("card-inst");
      if(!silent){
        var delta=faltaAntes-faltaAhora;
        var extra=(delta>0)?("  |  No Instalados: "+faltaAntes+" \u2192 "+faltaAhora+" (-"+delta+")")
                  :(delta<0)?("  |  No Instalados: "+faltaAntes+" \u2192 "+faltaAhora)
                  :("  |  No Instalados: "+faltaAhora);
        flash("Re-escaneado: "+NEW_DATA.length+" programas."+extra);
      } else if(faltaAntes!==null && faltaAhora<faltaAntes){
        flash("Se detectaron instalaciones nuevas. No Instalados: "+faltaAntes+" \u2192 "+faltaAhora);
      }
    } else if(!silent){
      flash("Equipo re-escaneado: "+NEW_DATA.length+" programas instalados.");
    }
    restore();
  }).catch(function(e){
    if(to) clearTimeout(to);
    restore();
    if(silent) return;
    var msg=(e&&e.name==="AbortError")
      ? "El escaneo tardo demasiado. Intente de nuevo."
      : "No se pudo re-escanear el equipo en vivo.\n\n1) Deje abierta la ventana Comparador de aplicaciones\n2) Use la pagina que abrio el programa en el navegador, no un HTML guardado\n3) Pulse Actualizar de nuevo.\n\nDetalle: "+(e&&e.message?e.message:e);
    alert(msg);
  });
}

function compare(retiredArr){
  var i,j,n;
  // Pre-calcular los tokens de cada programa (nuevo y retirado) una sola vez
  var newTok=[], retTok=[];
  for(i=0;i<NEW_DATA.length;i++)   newTok[i]=tokenize(NEW_DATA[i].Nombre);
  for(i=0;i<retiredArr.length;i++) retTok[i]=tokenize(retiredArr[i].Nombre);

  var prog=[], ms=[];
  // INSTALADOS (verde): todo lo que esta en el equipo nuevo.
  // Se busca (por coincidencia difusa) la version que tenia en el equipo retirado.
  for(i=0;i<NEW_DATA.length;i++){
    n=NEW_DATA[i]; var verOld="";
    for(j=0;j<retiredArr.length;j++){ if(sameProgram(newTok[i],retTok[j])){ verOld=retiredArr[j].Version||""; break; } }
    var row={estado:"inst",nombre:n.Nombre,publicador:n.Publicador,verOld:verOld,verNew:n.Version||"",esMs:isMs(n)};
    (row.esMs?ms:prog).push(row);
  }
  // NO INSTALADOS (rojo): programas del retirado que NO coinciden con ninguno del nuevo
  // (excepto los descartados manualmente por el usuario como "no necesarios")
  for(i=0;i<retiredArr.length;i++){
    var matched=false;
    for(j=0;j<NEW_DATA.length;j++){ if(sameProgram(retTok[i],newTok[j])){ matched=true; break; } }
    if(matched) continue;
    var r=retiredArr[i];
    if(isDismissed(r.Nombre)) continue;
    var row2={estado:"falta",nombre:r.Nombre,publicador:r.Publicador,verOld:r.Version||"",verNew:"",esMs:isMs(r)};
    (row2.esMs?ms:prog).push(row2);
  }
  var order={falta:0,inst:1};
  function srt(a,b){ if(order[a.estado]!==order[b.estado]) return order[a.estado]-order[b.estado];
    return a.nombre.toLowerCase()<b.nombre.toLowerCase()?-1:1; }
  prog.sort(srt); ms.sort(srt);
  RESULT.prog=prog; RESULT.ms=ms; LOADED=true;
  updateCards(); render("prog"); render("ms");
  document.getElementById("resultArea").className="";
}

function updateCards(){
  var all=RESULT.prog.concat(RESULT.ms), c={inst:0,falta:0}, i;
  for(i=0;i<all.length;i++) c[all[i].estado]++;
  set("cInst",c.inst); set("cFalta",c.falta); set("cMs",RESULT.ms.length);
}

function render(cat){
  var arr=RESULT[cat];
  var f=document.getElementById(cat==="prog"?"filtProg":"filtMs").value;
  var q=document.getElementById(cat==="prog"?"searchProg":"searchMs").value.toLowerCase();
  var tbody=document.getElementById(cat==="prog"?"tbProg":"tbMs");
  var html="", shown=0, i;
  for(i=0;i<arr.length;i++){
    var r=arr[i];
    if(f!=="todos" && r.estado!==f) continue;
    var txt=(r.nombre+" "+r.publicador+" "+r.verOld+" "+r.verNew).toLowerCase();
    if(q && txt.indexOf(q)<0) continue;
    var accion="";
    if(r.estado==="falta"){
      accion="<button type='button' class='btn-x' title='Quitar de No Instalados (ya no lo necesita)' onclick='dismissFalta("+JSON.stringify(r.nombre)+")'>Descartar</button>";
    } else {
      accion="<span class='muted-dash'>&mdash;</span>";
    }
    html+="<tr class='st-"+r.estado+"'><td>"+badge(r.estado)+"</td><td>"+esc(r.nombre)+"</td><td>"+esc(r.publicador)+"</td><td>"+esc(r.verOld)+"</td><td>"+esc(r.verNew)+"</td><td>"+accion+"</td></tr>";
    shown++;
  }
  if(!shown) html="<tr><td colspan='6' class='empty'>Sin resultados para este filtro.</td></tr>";
  tbody.innerHTML=html;
  set(cat==="prog"?"cntProg":"cntMs", shown);
  updateDismissHint();
}

var activeCard=null;
function syncCards(){
  var states=["inst","falta"], i;
  for(i=0;i<states.length;i++){ var s=states[i]; var el=document.getElementById("card-"+s); if(el){ el.className="card "+s+(s===activeCard?" active":""); } }
}
function cardFilter(estado){
  if(!LOADED){ alert("Primero cargue el inventario del equipo retirado."); return; }
  var val=(activeCard===estado)?"todos":estado;
  activeCard=(val==="todos")?null:estado;
  document.getElementById("filtProg").value=val;
  document.getElementById("filtMs").value=val;
  syncCards(); render("prog"); render("ms");
}
function onSelChange(cat){ activeCard=null; syncCards(); render(cat); }

function showTab(tab){
  document.getElementById("tab-prog").style.display = (tab==="prog")?"block":"none";
  document.getElementById("tab-ms").style.display   = (tab==="ms")?"block":"none";
  document.getElementById("btn-prog").className = (tab==="prog")?"tab active":"tab";
  document.getElementById("btn-ms").className   = (tab==="ms")?"tab active":"tab";
}
function toggleTheme(){ var b=document.body; b.setAttribute("data-theme", b.getAttribute("data-theme")==="dark"?"light":"dark"); }

function exportFaltantes(){
  if(!LOADED){ alert("Primero cargue el inventario del equipo retirado."); return; }
  var all=RESULT.prog.concat(RESULT.ms).filter(function(r){return r.estado==="falta";});
  if(!all.length){ alert("No hay programas pendientes: el equipo nuevo ya tiene todo lo del retirado."); return; }
  function cq(s){ return (""+s).replace(/"/g,'""'); }
  var out=['"Estado","Nombre","Publicador","Version en equipo retirado"'];
  for(var i=0;i<all.length;i++){ var r=all[i]; out.push('"'+estadoTxt(r.estado)+'","'+cq(r.nombre)+'","'+cq(r.publicador)+'","'+cq(r.verOld)+'"'); }
  saveBlob("\uFEFF"+out.join("\r\n"), "No_Instalados_"+(NEW_INFO.PC||"equipo")+".csv", "text/csv;charset=utf-8;");
}
function saveReport(){ saveBlob("<!DOCTYPE html>\r\n"+document.documentElement.outerHTML, "Comparador_"+(NEW_INFO.PC||"equipo")+".html", "text/html;charset=utf-8;"); }
function saveBlob(content, filename, type){
  var blob=new Blob([content],{type:type});
  if(window.navigator && window.navigator.msSaveOrOpenBlob){ window.navigator.msSaveOrOpenBlob(blob,filename); return; }
  var a=document.createElement("a"); a.href=URL.createObjectURL(blob); a.download=filename;
  document.body.appendChild(a); a.click(); document.body.removeChild(a);
}

// Inicializar cabecera con datos del equipo nuevo
(function(){
  set("iPC", NEW_INFO.PC); set("iUser", NEW_INFO.Usuario);
  set("iSO", (NEW_INFO.SO||"")+" ("+(NEW_INFO.Arch||"")+")"); set("iFecha", NEW_INFO.Fecha);
  set("iTotal", NEW_INFO.Total);
  clearRetired();
  updateDismissHint();
  // Escanear en vivo el equipo actual (via servidor local) para tener la lista real y fresca
  refreshNew(true);
})();
</script>
'@

# Cabecera de tabla reutilizable
$thead = "<tr><th>Estado</th><th>Nombre</th><th>Publicador</th><th>Ver. equipo retirado</th><th>Ver. equipo nuevo</th><th>Accion</th></tr>"

$html = @"
<!DOCTYPE html>
<html lang="es">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>Inventario Comparativo - $(Get-SafeHtml $equipo)</title>
$css
</head>
<body data-theme="light">
<div class="header">
  <div class="hbtns">
    <button id="btnUpd" class="hbtn hbtn-upd" onclick="refreshNew(false)" title="Vuelve a escanear los programas instalados en ESTE equipo y refresca la vista (lo recien instalado pasa de rojo a verde).">&#8635; Actualizar equipo</button>
    <button class="hbtn" onclick="saveReport()">Guardar reporte</button>
    <button class="hbtn" onclick="toggleTheme()">Tema claro / oscuro</button>
  </div>
  <h1>Inventario Comparativo de Equipos</h1>
  <div class="sub">Compara los programas del equipo retirado contra el equipo nuevo</div>
  <div class="metarow">
    <div class="meta">
      <span>Equipo NUEVO: <b id="iPC"></b></span>
      <span>Usuario: <b id="iUser"></b></span>
      <span>SO: <b id="iSO"></b></span>
      <span>Programas en el nuevo: <b id="iTotal"></b></span>
      <span>Fecha: <b id="iFecha"></b></span>
    </div>
    <div class="tagline"><span class="star">&#9889;</span> &ldquo;Transformando minutos de trabajo en horas de eficiencia.&rdquo;</div>
  </div>
</div>
<div class="container">

  <div class="loadbox">
    <div style="flex:1;min-width:240px;">
      <div class="big">Paso 1: Cargue el inventario del equipo RETIRADO</div>
      <div class="hint">Seleccione el archivo <b>Inventario_&lt;PC&gt;_..._Programas.csv</b> generado con la herramienta de inventario en el equipo que se va a retirar.</div>
      <div class="hint" style="margin-top:6px;">A medida que instale programas, pulse <b>&#8635; Actualizar equipo</b> o espere la auto-actualizacion: el contador de <b>No Instalados</b> baja solo y lo recien instalado pasa de <b style="color:var(--falta)">rojo</b> a <b style="color:var(--inst)">verde</b>.</div>
      <div class="fname" id="fileName" style="margin-top:6px;">Ningun archivo cargado aun. <a href="#" onclick="clearRetired();return false;" style="color:var(--muted);margin-left:8px;">Olvidar equipo retirado</a></div>
      <div class="dismisshint" id="dismissHint" style="display:none;"></div>
      <div class="autohint" id="autoHint" style="display:none;"></div>
    </div>
    <div>
      <button class="loadbtn" onclick="document.getElementById('fileInput').click()">Cargar equipo retirado</button>
      <input type="file" id="fileInput" accept=".csv" class="hidden" onchange="onFile(this)">
    </div>
  </div>

  <div id="resultArea" class="hidden">
    <div class="cards">
      <div class="card inst" id="card-inst" onclick="cardFilter('inst')"><div class="num" id="cInst">0</div><div class="lbl">Instalados</div><div class="hintclick">clic para filtrar</div></div>
      <div class="card falta" id="card-falta" onclick="cardFilter('falta')"><div class="num" id="cFalta">0</div><div class="lbl">No Instalados</div><div class="hintclick">clic para filtrar</div></div>
      <div class="card ms" id="card-ms" onclick="showTab('ms')"><div class="num" id="cMs">0</div><div class="lbl">App Microsoft</div><div class="hintclick">clic para ver</div></div>
    </div>

    <div class="warn-descartar">Al descartar un aplicativo de No Instalados se quitara de la lista. Puede restaurarlo con &ldquo;Restaurar descartados&rdquo;.</div>

    <div class="section">
      <div class="tabs">
        <button id="btn-prog" class="tab active" onclick="showTab('prog')">Resumen de Programas</button>
        <button id="btn-ms" class="tab" onclick="showTab('ms')">Resumen de App Microsoft</button>
      </div>

      <div id="tab-prog">
        <div class="tools">
          <input type="text" id="searchProg" class="search" onkeyup="render('prog')" placeholder="Buscar programa o publicador...">
          <select id="filtProg" class="filter" onchange="onSelChange('prog')">
            <option value="todos">Todos</option>
            <option value="inst">Solo instalados</option>
            <option value="falta">Solo no instalados</option>
          </select>
          <span style="color:var(--muted);font-size:13px;">Mostrando: <b id="cntProg">0</b></span>
          <button class="btn" onclick="exportFaltantes()" style="margin-left:auto;">Exportar no instalados (CSV)</button>
        </div>
        <div class="tablewrap"><table><thead>$thead</thead><tbody id="tbProg"></tbody></table></div>
      </div>

      <div id="tab-ms" style="display:none">
        <div class="tools">
          <input type="text" id="searchMs" class="search" onkeyup="render('ms')" placeholder="Buscar aplicacion Microsoft...">
          <select id="filtMs" class="filter" onchange="onSelChange('ms')">
            <option value="todos">Todos</option>
            <option value="inst">Solo instalados</option>
            <option value="falta">Solo no instalados</option>
          </select>
          <span style="color:var(--muted);font-size:13px;">Mostrando: <b id="cntMs">0</b></span>
          <button class="btn" onclick="exportFaltantes()" style="margin-left:auto;">Exportar no instalados (CSV)</button>
        </div>
        <div class="tablewrap"><table><thead>$thead</thead><tbody id="tbMs"></tbody></table></div>
      </div>
    </div>
  </div>

</div>
<div class="footer">Comparacion inteligente por Nombre &bull; Instalados vs No Instalados &bull; Generado el $(Get-SafeHtml $fechaTxt)</div>
<div id="toast" class="toast"></div>

<script>
var CLAVE_LOCAL = '$claveComparador';
var NEW_DATA = $json;
var NEW_INFO = $infoJson;
</script>
$js
</body>
</html>
"@

# ============================================================================
#  SERVIDOR LOCAL  (habilita el boton "Actualizar equipo" que re-escanea en vivo)
#  HttpListener en http://localhost:PUERTO/  (NO requiere admin)
# ============================================================================
function Send-HttpResponse($response, $statusCode, $contentType, $bodyString) {
    $body = [System.Text.Encoding]::UTF8.GetBytes([string]$bodyString)
    $response.StatusCode = $statusCode
    $response.ContentType = "$contentType; charset=utf-8"
    $response.ContentLength64 = $body.Length
    $response.Headers.Add("Cache-Control", "no-store, no-cache, must-revalidate")
    $response.OutputStream.Write($body, 0, $body.Length)
    $response.OutputStream.Close()
}

# Buscar un puerto libre en 8600-8660
$listener = $null; $port = 0; $url = ""
foreach ($p in 8600..8660) {
    try {
        $tmpL = New-Object System.Net.HttpListener
        $prefix = "http://localhost:$p/"
        $tmpL.Prefixes.Add($prefix)
        $tmpL.Start()
        $listener = $tmpL; $port = $p; $url = $prefix; break
    } catch {
        try { if ($tmpL) { $tmpL.Close() } } catch {}
        $listener = $null
    }
}

if ($null -eq $listener) {
    # --- Respaldo: sin servidor, generar HTML estatico y abrirlo (sin re-escaneo en vivo) ---
    Write-Host "  (No se pudo iniciar el servidor local; se abrira el reporte estatico sin actualizacion en vivo.)" -ForegroundColor Yellow
    $html | Out-File -FilePath $htmlFile -Encoding UTF8
    $abierto = $false
    try { Start-Process -FilePath $htmlFile -ErrorAction Stop; $abierto = $true } catch {}
    if (-not $abierto) { try { Invoke-Item -LiteralPath $htmlFile -ErrorAction Stop; $abierto = $true } catch {} }
    if (-not $abierto) { Write-Host ("  (Abra manualmente: " + $htmlFile + ")") -ForegroundColor Yellow }
    if (-not $abierto) { Write-Host "  (Abra manualmente: $htmlFile)" -ForegroundColor Yellow }
    return
}

$ventanaComparador = $null
try {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    if (-not ('ConsolaComparador' -as [type])) {
        Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public static class ConsolaComparador { [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow(); [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow); }'
    }
    $consola = [ConsolaComparador]::GetConsoleWindow()
    if ($consola -ne [IntPtr]::Zero) { [void][ConsolaComparador]::ShowWindow($consola, 0) }
    $ventanaComparador = New-Object System.Windows.Forms.Form
    $ventanaComparador.Text = 'Comparador de aplicaciones'
    $ventanaComparador.StartPosition = 'CenterScreen'
    $ventanaComparador.FormBorderStyle = 'FixedDialog'
    $ventanaComparador.MaximizeBox = $false
    $ventanaComparador.MinimizeBox = $false
    $ventanaComparador.ClientSize = New-Object System.Drawing.Size(480, 196)
    $ventanaComparador.BackColor = [System.Drawing.Color]::FromArgb(247, 245, 242)
    $ventanaComparador.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $franja = New-Object System.Windows.Forms.Panel
    $franja.Dock = 'Top'
    $franja.Height = 8
    $franja.BackColor = [System.Drawing.Color]::FromArgb(27, 58, 75)
    $avisoComparador = New-Object System.Windows.Forms.Label
    $avisoComparador.Text = "El comparador está abierto en el navegador.`r`n`r`nAhí se cargan los programas del equipo retirado. El botón Actualizar equipo vuelve a leer este equipo. Cierre esta ventana cuando termine."
    $avisoComparador.SetBounds(20, 24, 440, 110)
    $cerrarComparador = New-Object System.Windows.Forms.Button
    $cerrarComparador.Text = 'Cerrar comparador'
    $cerrarComparador.SetBounds(300, 148, 160, 32)
    $cerrarComparador.FlatStyle = 'Flat'
    $cerrarComparador.BackColor = [System.Drawing.Color]::FromArgb(27, 58, 75)
    $cerrarComparador.ForeColor = [System.Drawing.Color]::White
    $ventanaComparador.Controls.Add($franja)
    $ventanaComparador.Controls.Add($avisoComparador)
    $ventanaComparador.Controls.Add($cerrarComparador)
    $cerrarComparador.Add_Click({ $ventanaComparador.Close() }.GetNewClosure())
    $ventanaComparador.Add_FormClosing({ try { if ($listener.IsListening) { $listener.Stop() } } catch {} }.GetNewClosure())
    $ventanaComparador.Show()
    [System.Windows.Forms.Application]::DoEvents()
} catch {
    $ventanaComparador = $null
}

if ($null -eq $ventanaComparador) {
    Write-Host ""
    Write-Host "  COMPARADOR EN EJECUCION" -ForegroundColor Green
    Write-Host ("  Direccion: " + $url)
    Write-Host "  Cierre esta ventana para terminar el comparador."
}

try { Start-Process ($url + '?k=' + $claveComparador) } catch {}

while ($listener.IsListening) {
    $ctx = $null
    try {
        if ($null -ne $ventanaComparador) {
            if ($ventanaComparador.IsDisposed) { break }
            $espera = $listener.BeginGetContext($null, $null)
            while (-not $espera.AsyncWaitHandle.WaitOne(40)) {
                if ($ventanaComparador.IsDisposed -or -not $listener.IsListening) { break }
                [System.Windows.Forms.Application]::DoEvents()
            }
            if ($ventanaComparador.IsDisposed -or -not $listener.IsListening) { break }
            if (-not $espera.IsCompleted) { break }
            $ctx = $listener.EndGetContext($espera)
        } else {
            $ctx = $listener.GetContext()
        }
        $req  = $ctx.Request
        $resp = $ctx.Response
        $path = $req.Url.AbsolutePath
        $claveDada = ''
        try { $claveDada = [string]$req.QueryString['k'] } catch { $claveDada = '' }
        $claveOk = ($claveDada.Length -gt 0 -and $claveDada.Length -eq $claveComparador.Length -and $claveDada -eq $claveComparador)
        if (-not $claveOk) {
            Send-HttpResponse $resp 404 "text/plain" "no encontrado"
            continue
        }

        if ($path -eq "/" -or $path -eq "/index.html") {
            Send-HttpResponse $resp 200 "text/html" $html
        }
        elseif ($path -eq "/scan") {
            try {
                $sj = Get-ProgramasJson
                if ([string]::IsNullOrEmpty($sj)) { $sj = "[]" }
                Send-HttpResponse $resp 200 "application/json" $sj
            } catch {
                # Nunca devolver la conexion vacia: el navegador mostraria el error generico
                $errJson = "{`"error`":`"scan_failed`",`"message`":" + (($_.Exception.Message) | ConvertTo-Json -Compress) + "}"
                Send-HttpResponse $resp 500 "application/json" $errJson
            }
        }
        elseif ($path -eq "/ping") {
            Send-HttpResponse $resp 200 "application/json" "{`"ok`":true}"
        }
        elseif ($path -eq "/shutdown") {
            Send-HttpResponse $resp 200 "text/plain" "ok"
            break
        }
        else {
            Send-HttpResponse $resp 404 "text/plain" "no encontrado"
        }
    } catch {
        if ($null -ne $ctx) {
            try { Send-HttpResponse $ctx.Response 500 "text/plain" "error" } catch {}
        }
    }
}
try { $listener.Stop() } catch {}
try { $listener.Close() } catch {}
try { if ($ventanaComparador -and -not $ventanaComparador.IsDisposed) { $ventanaComparador.Close() } } catch {}
