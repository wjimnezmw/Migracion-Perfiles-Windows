# Reglas de rutas, nombres y comprobación de archivos. Solo disco local.
$ErrorActionPreference = 'Stop'

if (-not $script:VersionHerramienta) {
    $script:VersionHerramienta = '2.0.16'
}

function Test-EsAdministrador {
    $identidad = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identidad)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-CarpetasPermitidas {
    return @('Desktop', 'Documents', 'Downloads', 'Pictures', 'Music', 'Videos')
}

function Get-NombreCarpetaVisible {
    param([string]$Nombre)
    switch ($Nombre) {
        'Desktop'   { return 'Escritorio' }
        'Documents' { return 'Documentos' }
        'Downloads' { return 'Descargas' }
        'Pictures'  { return 'Imágenes' }
        'Music'     { return 'Música' }
        'Videos'    { return 'Vídeos' }
        default     { return $Nombre }
    }
}

function Get-NombreSeguro {
    param([string]$Nombre)
    if ([string]::IsNullOrEmpty($Nombre)) { return 'sin_nombre' }
    $malos = [IO.Path]::GetInvalidFileNameChars()
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $Nombre.ToCharArray()) {
        $esMalo = $false
        if ([int]$ch -lt 32) { $esMalo = $true }
        if (-not $esMalo) {
            foreach ($malo in $malos) {
                if ($ch -eq $malo) { $esMalo = $true; break }
            }
        }
        if ($esMalo) { [void]$sb.Append('_') } else { [void]$sb.Append($ch) }
    }
    $limpio = $sb.ToString().Trim().Trim('.')
    if ([string]::IsNullOrEmpty($limpio) -or $limpio -eq '.' -or $limpio -eq '..') {
        return 'sin_nombre'
    }
    $reservados = @('CON','PRN','AUX','NUL','COM1','COM2','COM3','COM4','COM5','COM6','COM7','COM8','COM9','LPT1','LPT2','LPT3','LPT4','LPT5','LPT6','LPT7','LPT8','LPT9')
    if ($reservados -contains $limpio.ToUpperInvariant()) {
        $limpio = $limpio + '_'
    }
    if ($limpio.Length -gt 80) { $limpio = $limpio.Substring(0, 80) }
    return $limpio
}

function Test-SegmentoSimple {
    param([string]$Nombre)
    if ([string]::IsNullOrEmpty($Nombre)) { return $false }
    if ($Nombre.Length -gt 255) { return $false }
    if ($Nombre -eq '.' -or $Nombre -eq '..') { return $false }
    $malos = [IO.Path]::GetInvalidFileNameChars()
    foreach ($ch in $Nombre.ToCharArray()) {
        if ([int]$ch -lt 32) { return $false }
        foreach ($malo in $malos) {
            if ($ch -eq $malo) { return $false }
        }
    }
    return $true
}

function Test-SidDeUsuario {
    param([string]$Sid)
    if ([string]::IsNullOrEmpty($Sid)) { return $false }
    if ($Sid.Length -gt 184) { return $false }
    return $Sid -match '^S-1-5-21(-\d+){4,12}$'
}

function Test-NombreCuenta {
    param([string]$Nombre)
    if ([string]::IsNullOrEmpty($Nombre)) { return $false }
    if ($Nombre.Length -gt 64) { return $false }
    if ($Nombre -match '[\x00-\x1F\\/:*?"<>|]') { return $false }
    return $true
}

function Test-NombreDominio {
    param([string]$Nombre)
    if ([string]::IsNullOrEmpty($Nombre)) { return $false }
    if ($Nombre.Length -gt 64) { return $false }
    if ($Nombre -match '[\x00-\x1F\\/:*?"<>|]') { return $false }
    return $true
}

function Test-LetraDeUnidad {
    param([string]$Letra)
    if ([string]::IsNullOrEmpty($Letra) -or $Letra.Length -ne 1) { return $false }
    $marca = $Letra.ToUpperInvariant()
    return ($marca[0] -ge [char]'A' -and $marca[0] -le [char]'Z')
}

function Test-RutaUnc {
    param([string]$Ruta)
    if ([string]::IsNullOrEmpty($Ruta) -or $Ruta.Length -lt 5 -or $Ruta.Length -gt 260) { return $false }
    if (-not $Ruta.StartsWith('\\')) { return $false }
    if ($Ruta.IndexOf('/') -ge 0 -or $Ruta.IndexOf('|') -ge 0 -or $Ruta.IndexOf('"') -ge 0 -or $Ruta.IndexOf("'") -ge 0 -or $Ruta.IndexOf(';') -ge 0) { return $false }
    if ($Ruta.IndexOf([char]10) -ge 0 -or $Ruta.IndexOf([char]13) -ge 0) { return $false }
    $resto = $Ruta.Substring(2)
    $corte = $resto.IndexOf('\')
    if ($corte -lt 1 -or $corte -ge ($resto.Length - 1)) { return $false }
    if ($resto.IndexOf('..') -ge 0) { return $false }
    return $true
}

function Test-CuentaDeConexion {
    param([string]$Cuenta)
    if ([string]::IsNullOrEmpty($Cuenta)) { return $true }
    if ($Cuenta.Length -gt 128) { return $false }
    return $Cuenta -match '^[A-Za-z0-9][A-Za-z0-9 ._\-\\]*$'
}

function Test-RutaRelativaPermitida {
    param([string]$Ruta)
    if ([string]::IsNullOrEmpty($Ruta)) { return $false }
    if ($Ruta.Length -gt 4096) { return $false }
    if ($Ruta.IndexOf('\') -ge 0) { return $false }
    if ($Ruta.IndexOf(':') -ge 0) { return $false }
    $partes = $Ruta.Split('/')
    if ($partes.Length -lt 2) { return $false }
    $permitidas = Get-CarpetasPermitidas
    $conocida = $false
    foreach ($item in $permitidas) {
        if ($item -eq $partes[0]) { $conocida = $true; break }
    }
    if (-not $conocida) { return $false }
    foreach ($parte in $partes) {
        if (-not (Test-SegmentoSimple -Nombre $parte)) { return $false }
    }
    return $true
}

function Test-ArchivoOmitido {
    param([string]$Nombre)
    if ([string]::IsNullOrEmpty($Nombre)) { return $true }
    $n = $Nombre.ToLowerInvariant()
    if ($n -eq 'thumbs.db') { return $true }
    if ($n -eq 'ehthumbs.db') { return $true }
    if ($n -eq 'ehthumbs_vista.db') { return $true }
    if ($n.StartsWith('~$')) { return $true }
    if ($n -eq 'desktop.ini') { return $true }
    return $false
}

function Test-IconoDeEscritorio {
    param([string]$RutaRelativa)
    if ([string]::IsNullOrEmpty($RutaRelativa)) { return $false }
    $ruta = $RutaRelativa.Replace('\', '/')
    if (-not $ruta.StartsWith('Desktop/', [StringComparison]::OrdinalIgnoreCase)) { return $false }
    $nombre = $ruta.Substring($ruta.LastIndexOf('/') + 1).ToLowerInvariant()
    if ($nombre.EndsWith('.lnk')) { return $true }
    if ($nombre.EndsWith('.url')) { return $true }
    if ($nombre.EndsWith('.ico')) { return $true }
    return $false
}

function Test-NombrePerfilExcluido {
    param([string]$Nombre)
    if ([string]::IsNullOrEmpty($Nombre)) { return $true }
    $n = $Nombre.ToLowerInvariant()
    $excluidos = @(
        'public', 'default', 'default user', 'all users', 'defaultuser0',
        'wdagutilityaccount', 'systemprofile', 'localservice', 'networkservice',
        'administrator.windows', 'updatususer'
    )
    foreach ($item in $excluidos) {
        if ($n -eq $item) { return $true }
    }
    if ($n.EndsWith('$')) { return $true }
    return $false
}

function Get-RutaCompleta {
    param([string]$Ruta)
    if ([string]::IsNullOrEmpty($Ruta)) { throw 'Falta la ruta.' }
    $trabajo = $Ruta
    if ($trabajo.StartsWith('\\?\')) { $trabajo = $trabajo.Substring(4) }
    if ($trabajo.Length -ge 240) {
        if (-not [IO.Path]::IsPathRooted($trabajo)) { throw 'Falta la ruta.' }
        return (Restore-BarraDeRaiz -Ruta $trabajo)
    }
    $completa = [IO.Path]::GetFullPath($trabajo)
    return (Restore-BarraDeRaiz -Ruta $completa)
}

function Restore-BarraDeRaiz {
    param([string]$Ruta)
    if ([string]::IsNullOrEmpty($Ruta)) { throw 'Falta la ruta.' }
    $raiz = [IO.Path]::GetPathRoot($Ruta)
    $sinBarra = $Ruta.TrimEnd('\')
    if (-not [string]::IsNullOrEmpty($raiz) -and $sinBarra -eq $raiz.TrimEnd('\')) {
        if ($raiz.Length -ge 2 -and $raiz.Substring(1, 1) -eq ':') {
            if ($raiz.EndsWith('\')) { return $raiz }
            return ($raiz + '\')
        }
    }
    return $sinBarra
}

function Test-RutaDeSistema {
    param([string]$RutaCompleta)
    $n = $RutaCompleta.ToLowerInvariant()
    if ($n -match '\\windows($|\\)') { return $true }
    if ($n -match '\\program files($|\\)') { return $true }
    if ($n -match '\\program files \(x86\)($|\\)') { return $true }
    if ($n -match '\\programdata($|\\)') { return $true }
    return $false
}

function Test-HayReparseEnCadena {
    param([string]$Ruta)
    $actual = $Ruta
    while (-not [string]::IsNullOrEmpty($actual)) {
        $raiz = ''
        try { $raiz = [IO.Path]::GetPathRoot($actual) } catch { $raiz = '' }
        $esRaiz = $false
        if (-not [string]::IsNullOrEmpty($raiz) -and $actual.TrimEnd('\') -eq $raiz.TrimEnd('\')) { $esRaiz = $true }
        $revisar = $actual
        if ($esRaiz -and $raiz.Length -ge 2 -and $raiz.Substring(1, 1) -eq ':') {
            if ($raiz.EndsWith('\')) { $revisar = $raiz } else { $revisar = $raiz + '\' }
        }
        try {
            if (Test-Path -LiteralPath $revisar) {
                $item = Get-Item -LiteralPath $revisar -Force
                if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { return $true }
            }
        } catch {
            # Sin permiso para inspeccionar esta carpeta. Se revisa la carpeta superior.
        }
        if ($esRaiz) { break }
        $padre = ''
        try { $padre = Split-Path -Parent $actual } catch { break }
        if ([string]::IsNullOrEmpty($padre) -or $padre -eq $actual) { break }
        $actual = $padre
    }
    return $false
}

function Test-RutaPerfilOrigen {
    param([string]$Ruta)
    $completa = Get-RutaCompleta -Ruta $Ruta
    if (Test-RutaDeSistema -RutaCompleta $completa) { return $false }
    $padre = Split-Path -Parent $completa
    if ([string]::IsNullOrEmpty($padre)) { return $false }
    $nombrePadre = Split-Path -Leaf $padre
    if ($nombrePadre -ne 'Users') { return $false }
    $hoja = Split-Path -Leaf $completa
    if (-not (Test-SegmentoSimple -Nombre $hoja)) { return $false }
    if (Test-NombrePerfilExcluido -Nombre $hoja) { return $false }
    if (Test-HayReparseEnCadena -Ruta $completa) { return $false }
    return $true
}

function Test-EsDiscoDeWindows {
    param([string]$RutaCompleta)
    $raizSistema = ''
    try { $raizSistema = [IO.Path]::GetPathRoot((Get-RutaCompleta -Ruta $env:SystemRoot)) } catch { return $false }
    if ([string]::IsNullOrEmpty($raizSistema)) { return $false }
    $raiz = [IO.Path]::GetPathRoot($RutaCompleta)
    if ([string]::IsNullOrEmpty($raiz)) { return $false }
    return ($raiz.TrimEnd('\') -eq $raizSistema.TrimEnd('\'))
}

function Test-RutaPaquete {
    param([string]$Ruta)
    $completa = Get-RutaCompleta -Ruta $Ruta
    if (Test-RutaDeSistema -RutaCompleta $completa) { return $false }
    $raiz = [IO.Path]::GetPathRoot($completa)
    if ([string]::IsNullOrEmpty($raiz)) { return $false }
    if ($completa.TrimEnd('\') -eq $raiz.TrimEnd('\')) {
        if (Test-EsDiscoDeWindows -RutaCompleta $completa) { return $false }
    }
    if (Test-HayReparseEnCadena -Ruta $completa) { return $false }
    return $true
}

function Join-RutaRelativa {
    param(
        [string]$Raiz,
        [string]$Relativa
    )
    if (-not (Test-RutaRelativaPermitida -Ruta $Relativa)) {
        throw 'La ruta se sale de las carpetas permitidas.'
    }
    $actual = Get-RutaCompleta -Ruta $Raiz
    foreach ($parte in $Relativa.Split('/')) {
        if ($actual.EndsWith('\')) { $actual = $actual + $parte }
        else { $actual = $actual + '\' + $parte }
    }
    $completa = $actual
    if ($actual.Length -lt 240) {
        $completa = Get-RutaCompleta -Ruta $actual
    }
    $raizCompleta = Get-RutaCompleta -Ruta $Raiz
    $prefijo = $raizCompleta + '\'
    if (-not $completa.StartsWith($prefijo, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'La ruta se sale de las carpetas permitidas.'
    }
    $esperada = $Relativa.Replace('/', '\')
    $resto = $completa.Substring($prefijo.Length)
    if (-not $resto.Equals($esperada, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'La ruta se sale de las carpetas permitidas.'
    }
    return $completa
}

function Test-UnaRutaDentroDeOtra {
    param(
        [string]$Interior,
        [string]$Exterior
    )
    $a = (Get-RutaCompleta -Ruta $Interior) + '\'
    $b = (Get-RutaCompleta -Ruta $Exterior) + '\'
    if ($a.Equals($b, [StringComparison]::OrdinalIgnoreCase)) { return $true }
    return $a.StartsWith($b, [StringComparison]::OrdinalIgnoreCase)
}

function Format-Tamano {
    param([int64]$Bytes)
    if ($Bytes -lt 1024) { return ('{0} B' -f $Bytes) }
    $kb = [double]$Bytes / 1KB
    if ($kb -lt 1024) { return ('{0:N1} KB' -f $kb) }
    $mb = [double]$Bytes / 1MB
    if ($mb -lt 1024) { return ('{0:N1} MB' -f $mb) }
    $gb = [double]$Bytes / 1GB
    return ('{0:N1} GB' -f $gb)
}

function Test-RutaPerfilDestino {
    param([string]$Ruta)
    $completa = Get-RutaCompleta -Ruta $Ruta
    if (Test-RutaDeSistema -RutaCompleta $completa) { return $false }
    $padre = Split-Path -Parent $completa
    if ([string]::IsNullOrEmpty($padre)) { return $false }
    if ((Split-Path -Leaf $padre) -ne 'Users') { return $false }
    $hoja = Split-Path -Leaf $completa
    if (-not (Test-SegmentoSimple -Nombre $hoja)) { return $false }
    if (Test-NombrePerfilExcluido -Nombre $hoja) { return $false }
    if (Test-HayReparseEnCadena -Ruta $completa) { return $false }
    return $true
}

function Add-PrefijoLargo {
    param([string]$Ruta)
    if ($Ruta.StartsWith('\\?\')) { return $Ruta }
    if ($Ruta.StartsWith('\\')) { return $Ruta }
    if ($Ruta.Length -ge 240) { return '\\?\' + $Ruta }
    return $Ruta
}

function Test-RutaExiste {
    param([string]$Ruta)
    if ([string]::IsNullOrEmpty($Ruta)) { return $false }
    try {
        if (Test-Path -LiteralPath $Ruta) { return $true }
    } catch {
        if (Test-AccesoDenegado -Excepcion $_.Exception) { return $true }
    }
    try {
        [void][IO.File]::GetAttributes((Add-PrefijoLargo -Ruta $Ruta))
        return $true
    } catch {
        if (Test-AccesoDenegado -Excepcion $_.Exception) { return $true }
    }
    return $false
}

function ConvertTo-Hex {
    param([byte[]]$Bytes)
    $sb = New-Object System.Text.StringBuilder
    foreach ($b in $Bytes) { [void]$sb.Append($b.ToString('x2')) }
    return $sb.ToString()
}

function New-Sha256 {
    try {
        return New-Object System.Security.Cryptography.SHA256Cng
    } catch {
        return New-Object System.Security.Cryptography.SHA256Managed
    }
}

function Get-HashArchivo {
    param(
        [string]$Ruta,
        $AlCancelar,
        $AlTick,
        $AlAvance,
        [int64]$HechoAntes = 0,
        [int64]$TotalBytesAvance = 0,
        [int64]$BytesArchivo = -1,
        [string]$NombreAvance = ''
    )
    $sha = $null
    $entrada = $null
    try {
        $sha = New-Sha256
        $entrada = Open-LecturaArchivo -Ruta $Ruta
        $buffer = New-Object byte[] 1048576
        $desdeAviso = 0
        $bytes = [int64]0
        while (($leidos = $entrada.Read($buffer, 0, $buffer.Length)) -gt 0) {
            if (Test-Cancelado $AlCancelar) {
                return @{ Ok = $false; Cancelado = $true; Hash = ''; Bytes = [int64]0 }
            }
            [void]$sha.TransformBlock($buffer, 0, $leidos, $buffer, 0)
            $bytes += [int64]$leidos
            $desdeAviso += $leidos
            if ($desdeAviso -ge 8388608) {
                $desdeAviso = 0
                if ($AlAvance) {
                    Update-AvanceCopia -AlAvance $AlAvance -Hecho $HechoAntes -Total $TotalBytesAvance -Leidos $bytes -Tamano $BytesArchivo -Nombre $NombreAvance -Comprobando
                }
                if ($AlTick) { & $AlTick }
            }
        }
        [void]$sha.TransformFinalBlock($buffer, 0, 0)
        return @{
            Ok        = $true
            Cancelado = $false
            Hash      = ConvertTo-Hex -Bytes $sha.Hash
            Bytes     = $bytes
        }
    } finally {
        if ($entrada) { $entrada.Dispose() }
        if ($sha) { $sha.Dispose() }
    }
}

function Test-Cancelado {
    param($AlCancelar)
    if (-not $AlCancelar) { return $false }
    return [bool](& $AlCancelar)
}

function Test-AccesoDenegado {
    param($Excepcion)
    $actual = $Excepcion
    $profundidad = 0
    while ($actual -and $profundidad -lt 6) {
        if ($actual -is [System.UnauthorizedAccessException]) { return $true }
        if ($actual -is [System.ComponentModel.Win32Exception] -and [int]$actual.NativeErrorCode -eq 5) { return $true }
        $actual = $actual.InnerException
        $profundidad++
    }
    return $false
}

function Get-MotivoDeError {
    param($Excepcion)
    $codigo = 0
    $actual = $Excepcion
    $profundidad = 0
    while ($actual -and $profundidad -lt 6) {
        if ($actual -is [System.ComponentModel.Win32Exception]) {
            $codigo = [int]$actual.NativeErrorCode
            break
        }
        try {
            $hr = [Runtime.InteropServices.Marshal]::GetHRForException($actual)
            $posible = $hr -band 0xFFFF
            if ($posible -eq 5 -or $posible -eq 32 -or $posible -eq 33 -or $posible -eq 2 -or $posible -eq 3) {
                $codigo = $posible
                break
            }
        } catch { }
        $actual = $actual.InnerException
        $profundidad++
    }
    if ($codigo -eq 32 -or $codigo -eq 33) { return 'está abierto en otro programa' }
    if ($codigo -eq 6001) { return 'está cifrado y no se puede copiar' }
    if ($codigo -eq 2 -or $codigo -eq 3) { return 'no se encontró' }
    return 'no se pudo copiar'
}

function ConvertTo-TextoHtml {
    param([string]$Texto)
    if ($null -eq $Texto) { return '' }
    return $Texto.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;').Replace("'", '&#39;')
}

function Get-PropiedadSegura {
    param($Objeto, [string]$Nombre)
    if ($null -eq $Objeto) { return $null }
    foreach ($p in $Objeto.PSObject.Properties) {
        if ($p.Name -eq $Nombre) { return $p.Value }
    }
    return $null
}

function Add-TextoArchivo {
    param(
        [string]$Ruta,
        [string]$Linea
    )
    $dir = Split-Path -Parent $Ruta
    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir | Out-Null
    }
    $utf8 = New-Object System.Text.UTF8Encoding $false
    [IO.File]::AppendAllText($Ruta, $Linea + "`r`n", $utf8)
}

function Get-BytesLibres {
    param([string]$Ruta)
    try {
        $raiz = [IO.Path]::GetPathRoot((Get-RutaCompleta -Ruta $Ruta))
        $info = New-Object System.IO.DriveInfo $raiz
        if (-not $info.IsReady) { return [int64]-1 }
        return [int64]$info.AvailableFreeSpace
    } catch {
        return [int64]-1
    }
}
