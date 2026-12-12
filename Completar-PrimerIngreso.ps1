# Vuelve a colocar Escritorio, Documentos, Descargas, Imágenes, Música y Vídeos
# despues del primer ingreso. No usa internet y no borra la copia del disco externo.
param(
    [string]$Sid = ''
)

$ErrorActionPreference = 'Stop'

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

function Test-UncLocal {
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

function Test-CuentaLocal {
    param([string]$Cuenta)
    if ([string]::IsNullOrEmpty($Cuenta)) { return $true }
    if ($Cuenta.Length -gt 128) { return $false }
    return $Cuenta -match '^[A-Za-z0-9][A-Za-z0-9 ._\-\\]*$'
}

function Add-ConexionesLocal {
    param(
        [string]$RutaEspera,
        [string]$SidPersona,
        [string]$SidActual
    )
    if ($SidActual -ne $SidPersona) { return 0 }
    $texto = ''
    $archivo = Join-Path $RutaEspera 'Conexiones.txt'
    if (Test-Path -LiteralPath $archivo) {
        $completa = ''
        try { $completa = [IO.Path]::GetFullPath($archivo) } catch { $completa = '' }
        $esperada = [IO.Path]::GetFullPath((Join-Path $RutaEspera 'Conexiones.txt'))
        if ($completa.Equals($esperada, [StringComparison]::OrdinalIgnoreCase)) {
            $info = Get-Item -LiteralPath $completa -Force
            if ((-not $info.PSIsContainer) -and -not ($info.Attributes -band [IO.FileAttributes]::ReparsePoint) -and [int64]$info.Length -le 65536) {
                $texto = [IO.File]::ReadAllText($completa)
            }
        }
    }
    $definicion = @'
using System;
using System.Runtime.InteropServices;
public class ConexionesDePerfil {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct Recurso {
        public int Alcance;
        public int Tipo;
        public int Presentacion;
        public int Uso;
        public string Local;
        public string Remoto;
        public string Comentario;
        public string Proveedor;
    }
    [DllImport("mpr.dll", CharSet = CharSet.Unicode, EntryPoint = "WNetAddConnection2")]
    public static extern int Conectar(ref Recurso recurso, string secreto, string cuenta, int banderas);
    [DllImport("mpr.dll", CharSet = CharSet.Unicode, EntryPoint = "WNetCancelConnection2")]
    public static extern int Desconectar(string nombre, int banderas, bool forzar);
}
'@
    $puedeConectar = $false
    try {
        if (-not ('ConexionesDePerfil' -as [type])) {
            Add-Type -TypeDefinition $definicion
        }
        $puedeConectar = $true
    } catch {
        Add-NotaLocal -Texto 'No se pudieron preparar las unidades de red.'
    }
    $hechas = 0
    $unidades = @{}
    $opciones = New-Object byte[] 124
    $opciones[0] = 68
    $opciones[1] = 101
    $opciones[2] = 102
    $opciones[3] = 67
    $opciones[4] = 124
    $opciones[8] = 4
    $opciones[10] = 116
    $opciones[14] = 2
    $opciones[16] = 3
    $opciones[60] = 111
    $opciones[122] = 128
    foreach ($linea in @($texto.Split([char[]]@(10), [StringSplitOptions]::RemoveEmptyEntries))) {
        $limpia = $linea.Trim().TrimEnd([char]13)
        if ($limpia.StartsWith('U|')) {
            if ($unidades.Count -ge 32) { continue }
            $trozos = $limpia.Split([char[]]@('|'), 4)
            if ($trozos.Length -lt 4) { continue }
            $letra = $trozos[1].ToUpperInvariant()
            $rutaUnc = $trozos[2]
            $cuenta = $trozos[3]
            if ($letra.Length -ne 1) { continue }
            $marca = $letra[0]
            if ($marca -lt [char]'A' -or $marca -gt [char]'Z') { continue }
            if (-not (Test-UncLocal -Ruta $rutaUnc)) { continue }
            if (-not (Test-CuentaLocal -Cuenta $cuenta)) { $cuenta = '' }
            $unidades[$letra] = @{ Ruta = $rutaUnc; Cuenta = $cuenta }
        }
    }
    if ($unidades.Count -eq 0) {
    try {
        $redGuardada = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Network')
        if ($redGuardada) {
            foreach ($nombreRed in @($redGuardada.GetSubKeyNames())) {
                if ($unidades.Count -ge 32) { break }
                if ($nombreRed.Length -ne 1) { continue }
                $letraReg = $nombreRed.ToUpperInvariant()
                $marcaReg = $letraReg[0]
                if ($marcaReg -lt [char]'A' -or $marcaReg -gt [char]'Z') { continue }
                if ($unidades.ContainsKey($letraReg)) { continue }
                $subRed = $redGuardada.OpenSubKey($nombreRed)
                if (-not $subRed) { continue }
                $tipoCon = 1
                $valorTipo = $subRed.GetValue('ConnectionType')
                if ($null -ne $valorTipo) { $tipoCon = [int]$valorTipo }
                $rutaReg = [string]$subRed.GetValue('RemotePath')
                $subRed.Close()
                if ($tipoCon -ne 1) { continue }
                if (-not (Test-UncLocal -Ruta $rutaReg)) { continue }
                $unidades[$letraReg] = @{ Ruta = $rutaReg; Cuenta = '' }
            }
            $redGuardada.Close()
        }
    } catch { }
    }
    $fallosUnidad = 0
    foreach ($letra in @($unidades.Keys)) {
        $datosUnidad = $unidades[$letra]
        $rutaUnc = [string]$datosUnidad.Ruta
        $cuenta = [string]$datosUnidad.Cuenta
        try {
            $red = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Network\' + $letra)
            $red.SetValue('RemotePath', $rutaUnc)
            $red.SetValue('ProviderName', 'Microsoft Windows Network')
            $red.SetValue('ProviderType', 131072, [Microsoft.Win32.RegistryValueKind]::DWord)
            $red.SetValue('ConnectionType', 1, [Microsoft.Win32.RegistryValueKind]::DWord)
            $red.SetValue('DeferFlags', 4, [Microsoft.Win32.RegistryValueKind]::DWord)
            $red.SetValue('ConnectFlags', 0, [Microsoft.Win32.RegistryValueKind]::DWord)
            if ([string]::IsNullOrEmpty($cuenta)) {
                $red.SetValue('UserName', 0, [Microsoft.Win32.RegistryValueKind]::DWord)
                $red.SetValue('UseOptions', $opciones, [Microsoft.Win32.RegistryValueKind]::Binary)
            } else {
                $red.SetValue('UserName', $cuenta)
            }
            $red.Close()
            if ($puedeConectar) {
                $recurso = New-Object ConexionesDePerfil+Recurso
                $recurso.Tipo = 1
                $recurso.Local = $letra + ':'
                $recurso.Remoto = $rutaUnc
                $recurso.Proveedor = 'Microsoft Windows Network'
                $codigoRed = [ConexionesDePerfil]::Conectar([ref]$recurso, $null, $null, 0)
                if ($codigoRed -eq 1202) {
                    [void][ConexionesDePerfil]::Desconectar(($letra + ':'), 0, $true)
                    $codigoRed = [ConexionesDePerfil]::Conectar([ref]$recurso, $null, $null, 0)
                }
                if ($codigoRed -ne 0 -and $codigoRed -ne 85) {
                    $fallosUnidad++
                    Add-NotaLocal -Texto ('No se pudo conectar la unidad ' + $letra + ': ' + $rutaUnc)
                    continue
                }
            } else {
                $fallosUnidad++
                continue
            }
            $hechas++
        } catch {
            $fallosUnidad++
            Add-NotaLocal -Texto ('No se pudo anotar la unidad ' + $letra)
        }
    }
    if ($fallosUnidad -gt 0) { return 0 }
    if ($hechas -gt 0) { Add-NotaLocal -Texto 'Se anotaron las unidades de red.' }
    return $hechas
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
$anotadas = 0
try { $anotadas = [int](Add-ConexionesLocal -RutaEspera $espera -SidPersona $Sid -SidActual $actual) } catch { $anotadas = 0 }
if ($actual -eq $Sid -and $anotadas -gt 0) {
    try {
        $marca = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Software\MigracionPerfiles')
        if ($marca) {
            $marca.SetValue('Conexiones', 1, [Microsoft.Win32.RegistryValueKind]::DWord)
            $marca.Close()
        }
    } catch { }
}

if ($actual -ne 'S-1-5-18') { exit 0 }
if ($problemas -gt 0) { exit 0 }
$yaAnotadas = $false
try {
    $claveMarca = [Microsoft.Win32.Registry]::Users.OpenSubKey($Sid + '\Software\MigracionPerfiles')
    if ($claveMarca) {
        $valorMarca = $claveMarca.GetValue('Conexiones')
        if ($null -ne $valorMarca -and [int]$valorMarca -eq 1) { $yaAnotadas = $true }
        $claveMarca.Close()
    }
} catch { }
if (-not $yaAnotadas) {
    $archivoConex = Join-Path $espera 'Conexiones.txt'
    $hayLista = Test-Path -LiteralPath $archivoConex
    $hayEnPerfil = $false
    try {
        $redPerfil = [Microsoft.Win32.Registry]::Users.OpenSubKey($Sid + '\Network')
        if ($redPerfil) {
            foreach ($nombreRed in @($redPerfil.GetSubKeyNames())) {
                if ($nombreRed.Length -eq 1) { $hayEnPerfil = $true; break }
            }
            $redPerfil.Close()
        }
    } catch { }
    if ($hayLista -or $hayEnPerfil) { exit 0 }
}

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
    try { $carpetaTarea.DeleteTask(($Sid + 'Red'), 0) } catch { }
} catch { }
[void](Remove-EsperaLocal -Raiz $espera -SidValor $Sid)
exit 0
