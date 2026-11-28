# Vuelve a colocar Escritorio, Documentos, Descargas, Imágenes, Música y Vídeos
# despues del primer ingreso. No usa internet y no borra la copia del disco externo.
# No declara param(Sid): si la línea trae -Sid dos veces, PowerShell abortaría antes de entrar.
$ErrorActionPreference = 'Stop'
$Sid = ''
for ($i = 0; $i -lt $args.Count; $i++) {
    $token = [string]$args[$i]
    if ($token -eq '-Sid') {
        $i++
        if ($i -lt $args.Count -and [string]::IsNullOrEmpty($Sid)) {
            $Sid = [string]$args[$i]
        }
        continue
    }
    if ([string]::IsNullOrEmpty($Sid) -and ($token -match '^S-1-5-21(-\d+){4,12}$')) {
        $Sid = $token
    }
}

function Test-SidLocal {
    param([string]$Valor)
    if ([string]::IsNullOrEmpty($Valor)) { return $false }
    if ($Valor.Length -gt 184) { return $false }
    return $Valor -match '^S-1-5-21(-\d+){4,12}$'
}

function Test-SegmentoLocal {
    param([string]$Nombre)
    if ([string]::IsNullOrEmpty($Nombre) -or $Nombre.Length -gt 255) { return $false }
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

function Add-NotaLocal {
    param([string]$Texto)
    try {
        $dir = 'C:\ProgramData\MigracionPerfiles\Registro'
        if (-not (Test-Path -LiteralPath $dir)) {
            New-Item -ItemType Directory -Path $dir | Out-Null
        }
        $archivo = Join-Path $dir ($script:SidLocal + '.txt')
        $completa = [IO.Path]::GetFullPath($archivo)
        $esperada = [IO.Path]::GetFullPath((Join-Path $dir ($script:SidLocal + '.txt')))
        if (-not $completa.Equals($esperada, [StringComparison]::OrdinalIgnoreCase)) { return }
        $linea = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '  ' + $Texto
        $utf8 = New-Object System.Text.UTF8Encoding $false
        [IO.File]::AppendAllText($completa, $linea + "`r`n", $utf8)
    } catch { }
}

function Get-HashLocal {
    param([string]$Ruta)
    $sha = $null
    $entrada = $null
    try {
        try { $sha = New-Object System.Security.Cryptography.SHA256Cng } catch { $sha = New-Object System.Security.Cryptography.SHA256Managed }
        $entrada = [IO.File]::Open($Ruta, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        $buffer = New-Object byte[] 1048576
        while (($leidos = $entrada.Read($buffer, 0, $buffer.Length)) -gt 0) {
            [void]$sha.TransformBlock($buffer, 0, $leidos, $buffer, 0)
        }
        [void]$sha.TransformFinalBlock($buffer, 0, 0)
        $sb = New-Object System.Text.StringBuilder
        foreach ($b in $sha.Hash) { [void]$sb.Append($b.ToString('x2')) }
        return $sb.ToString()
    } finally {
        if ($entrada) { $entrada.Dispose() }
        if ($sha) { $sha.Dispose() }
    }
}

function Join-DestinoLocal {
    param(
        [string]$Raiz,
        [string]$Relativa
    )
    $partes = $Relativa.Split('/')
    if ($partes.Length -lt 2) { return '' }
    $conocidas = @('Desktop', 'Documents', 'Downloads', 'Pictures', 'Music', 'Videos')
    $conocida = $false
    foreach ($item in $conocidas) {
        if ($item -eq $partes[0]) { $conocida = $true; break }
    }
    if (-not $conocida) { return '' }
    $actual = [IO.Path]::GetFullPath($Raiz)
    foreach ($parte in $partes) {
        if (-not (Test-SegmentoLocal -Nombre $parte)) { return '' }
        $actual = Join-Path $actual $parte
    }
    $completa = [IO.Path]::GetFullPath($actual)
    $prefijo = [IO.Path]::GetFullPath($Raiz) + '\'
    if (-not $completa.StartsWith($prefijo, [StringComparison]::OrdinalIgnoreCase)) { return '' }
    $resto = $completa.Substring($prefijo.Length).Replace('\', '/')
    if (-not $resto.Equals($Relativa, [StringComparison]::OrdinalIgnoreCase)) { return '' }
    return $completa
}

function Remove-EsperaLocal {
    param(
        [string]$Raiz,
        [string]$SidValor
    )
    $raiz = [IO.Path]::GetFullPath($Raiz)
    $fija = [IO.Path]::GetFullPath('C:\ProgramData\MigracionPerfiles\Espera\' + $SidValor)
    if (-not $raiz.Equals($fija, [StringComparison]::OrdinalIgnoreCase)) { return $false }
    if (-not (Test-Path -LiteralPath $raiz)) { return $true }
    $prefijo = $raiz + '\'
    $dirs = New-Object System.Collections.ArrayList
    $pila = New-Object System.Collections.Stack
    $pila.Push($raiz)
    while ($pila.Count -gt 0) {
        $actual = [string]$pila.Pop()
        $dentro = $actual.Equals($raiz, [StringComparison]::OrdinalIgnoreCase) -or $actual.StartsWith($prefijo, [StringComparison]::OrdinalIgnoreCase)
        if (-not $dentro) { return $false }
        [void]$dirs.Add($actual)
        foreach ($entrada in @([IO.Directory]::GetFileSystemEntries($actual))) {
            $completa = [IO.Path]::GetFullPath([string]$entrada)
            if (-not $completa.StartsWith($prefijo, [StringComparison]::OrdinalIgnoreCase)) { return $false }
            $info = Get-Item -LiteralPath $completa -Force
            if ($info.Attributes -band [IO.FileAttributes]::ReparsePoint) { return $false }
            if ($info.PSIsContainer) { $pila.Push($completa) } else { [IO.File]::Delete($completa) }
        }
    }
    $orden = @($dirs.ToArray() | Sort-Object { $_.Length } -Descending)
    foreach ($dir in $orden) {
        if (Test-Path -LiteralPath $dir) { [IO.Directory]::Delete($dir, $false) }
    }
    return -not (Test-Path -LiteralPath $raiz)
}

if (-not (Test-SidLocal -Valor $Sid)) { exit 1 }
$script:SidLocal = $Sid

$identidad = [Security.Principal.WindowsIdentity]::GetCurrent()
$actual = [string]$identidad.User.Value
if ($actual -ne $Sid -and $actual -ne 'S-1-5-18') { exit 0 }

$espera = [IO.Path]::GetFullPath('C:\ProgramData\MigracionPerfiles\Espera\' + $Sid)
$fijaEspera = [IO.Path]::GetFullPath('C:\ProgramData\MigracionPerfiles\Espera\' + $Sid)
if (-not $espera.Equals($fijaEspera, [StringComparison]::OrdinalIgnoreCase)) { exit 1 }
if (-not (Test-Path -LiteralPath $espera)) { exit 0 }

$clave = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\' + $Sid)
if (-not $clave) {
    Add-NotaLocal -Texto 'Todavia no hay carpeta de la persona.'
    exit 0
}
$imagen = [string]$clave.GetValue('ProfileImagePath')
if ([string]::IsNullOrEmpty($imagen)) { exit 0 }
$imagen = [Environment]::ExpandEnvironmentVariables($imagen)
$perfil = ''
try { $perfil = [IO.Path]::GetFullPath($imagen) } catch { exit 1 }
$padrePerfil = Split-Path -Parent $perfil
if ([string]::IsNullOrEmpty($padrePerfil) -or (Split-Path -Leaf $padrePerfil) -ne 'Users') { exit 1 }
$hojaPerfil = Split-Path -Leaf $perfil
if (-not (Test-SegmentoLocal -Nombre $hojaPerfil)) { exit 1 }
if (-not (Test-Path -LiteralPath $perfil)) {
    Add-NotaLocal -Texto 'La carpeta de la persona todavia no esta.'
    exit 0
}
$itemPerfil = Get-Item -LiteralPath $perfil -Force
if ($itemPerfil.Attributes -band [IO.FileAttributes]::ReparsePoint) { exit 1 }

$problemas = 0
$copiados = 0
$prefijoEspera = $espera + '\'
$conocidas = @('Desktop', 'Documents', 'Downloads', 'Pictures', 'Music', 'Videos')
foreach ($nombreCarpeta in $conocidas) {
    $origenCarpeta = Join-Path $espera $nombreCarpeta
    if (-not (Test-Path -LiteralPath $origenCarpeta)) { continue }
    $itemCarpeta = Get-Item -LiteralPath $origenCarpeta -Force
    if ($itemCarpeta.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
    $pila = New-Object System.Collections.Stack
    $pila.Push($origenCarpeta)
    while ($pila.Count -gt 0) {
        $actualDir = [string]$pila.Pop()
        if (-not $actualDir.StartsWith($prefijoEspera, [StringComparison]::OrdinalIgnoreCase)) { $problemas++; continue }
        foreach ($entrada in @([IO.Directory]::GetFileSystemEntries($actualDir))) {
            $completa = ''
            try { $completa = [IO.Path]::GetFullPath([string]$entrada) } catch { $problemas++; continue }
            if (-not $completa.StartsWith($prefijoEspera, [StringComparison]::OrdinalIgnoreCase)) { $problemas++; continue }
            $info = Get-Item -LiteralPath $completa -Force
            if ($info.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            $rel = $completa.Substring($prefijoEspera.Length).Replace('\', '/')
            if ($info.PSIsContainer) { $pila.Push($completa); continue }
            $nombreBajo = $info.Name.ToLowerInvariant()
            if ($nombreBajo -eq 'thumbs.db' -or $nombreBajo -eq 'ehthumbs.db' -or $nombreBajo -eq 'ehthumbs_vista.db' -or $nombreBajo -eq 'desktop.ini' -or $nombreBajo.StartsWith('~$')) { continue }
            if ($rel.StartsWith('Desktop/', [StringComparison]::OrdinalIgnoreCase) -and ($nombreBajo.EndsWith('.lnk') -or $nombreBajo.EndsWith('.url') -or $nombreBajo.EndsWith('.ico'))) { continue }
            $destino = Join-DestinoLocal -Raiz $perfil -Relativa $rel
            if ([string]::IsNullOrEmpty($destino)) { $problemas++; continue }
            $prefijoPerfil = $perfil + '\'
            if (-not $destino.StartsWith($prefijoPerfil, [StringComparison]::OrdinalIgnoreCase)) { $problemas++; continue }
            try {
                if (Test-Path -LiteralPath $destino) {
                    $ya = Get-Item -LiteralPath $destino -Force
                    if ($ya.PSIsContainer -or ($ya.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $problemas++; continue }
                    if ([int64]$ya.Length -eq [int64]$info.Length -and (Get-HashLocal -Ruta $completa) -eq (Get-HashLocal -Ruta $destino)) { continue }
                    continue
                }
                $padreDestino = Split-Path -Parent $destino
                if (-not (Test-Path -LiteralPath $padreDestino)) {
                    New-Item -ItemType Directory -Path $padreDestino | Out-Null
                }
                [IO.File]::Copy($completa, $destino, $false)
                $copiados++
            } catch {
                $problemas++
            }
        }
    }
}

Add-NotaLocal -Texto ('Colocados: ' + $copiados + '. Pendientes: ' + $problemas)

if ($actual -ne 'S-1-5-18') { exit 0 }
if ($problemas -gt 0) { exit 0 }

foreach ($nombreCarpeta in $conocidas) {
    $destinoCarpeta = Join-Path $perfil $nombreCarpeta
    if (-not (Test-Path -LiteralPath $destinoCarpeta)) { continue }
    $completaCarpeta = [IO.Path]::GetFullPath($destinoCarpeta)
    if (-not $completaCarpeta.StartsWith(($perfil + '\'), [StringComparison]::OrdinalIgnoreCase)) { continue }
    $spec = '*' + $Sid + ':(OI)(CI)F'
    & icacls.exe $completaCarpeta '/setowner' ('*' + $Sid) '/T' '/C' > $null 2>&1
    & icacls.exe $completaCarpeta '/grant' $spec '/C' > $null 2>&1
}

$nombreClave = 'MigracionPerfiles-' + $Sid
try {
    $padreReg = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Microsoft\Active Setup\Installed Components', $true)
    if ($padreReg -and ($nombreClave -match '^MigracionPerfiles-S-1-5-21(-\d+){4,12}$')) {
        $padreReg.DeleteSubKeyTree($nombreClave, $false)
    }
} catch { }
try {
    $servicio = New-Object -ComObject 'Schedule.Service'
    $servicio.Connect()
    $carpetaTarea = $servicio.GetFolder('\MigracionPerfiles')
    $carpetaTarea.DeleteTask($Sid, 0)
} catch { }
[void](Remove-EsperaLocal -Raiz $espera -SidValor $Sid)
exit 0
