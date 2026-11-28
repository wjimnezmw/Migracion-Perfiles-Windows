# Personas del equipo, perfil de Windows y permisos de sus carpetas.
$ErrorActionPreference = 'Stop'

function Get-NombreSistema {
    try {
        $clave = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        $producto = [string](Get-PropiedadSegura -Objeto $clave -Nombre 'ProductName')
        if (-not [string]::IsNullOrEmpty($producto)) { return $producto }
    } catch { }
    return 'Windows'
}

function Get-CuentaDesdeSid {
    param([string]$Sid)
    if (-not (Test-SidDeUsuario -Sid $Sid)) { return $null }
    try {
        $obj = New-Object System.Security.Principal.SecurityIdentifier($Sid)
        $cuenta = $obj.Translate([System.Security.Principal.NTAccount])
        $valor = [string]$cuenta.Value
        $pos = $valor.IndexOf('\')
        if ($pos -lt 1 -or $pos -ge ($valor.Length - 1)) { return $null }
        return @{
            Dominio = $valor.Substring(0, $pos)
            Usuario = $valor.Substring($pos + 1)
            Texto   = $valor
        }
    } catch {
        return $null
    }
}

function Get-RutaPerfilRegistrada {
    param([string]$Sid)
    if (-not (Test-SidDeUsuario -Sid $Sid)) { return '' }
    $clave = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\' + $Sid
    if (-not (Test-Path -LiteralPath $clave)) { return '' }
    try {
        $props = Get-ItemProperty -LiteralPath $clave
    } catch {
        return ''
    }
    $imagen = [string](Get-PropiedadSegura -Objeto $props -Nombre 'ProfileImagePath')
    if ([string]::IsNullOrEmpty($imagen)) { return '' }
    try {
        $imagen = [System.Environment]::ExpandEnvironmentStrings($imagen)
    } catch {
        $imagen = [System.Environment]::ExpandEnvironmentVariables($imagen)
    }
    $imagen = $imagen.Trim()
    if ($imagen.StartsWith('\\?\')) { $imagen = $imagen.Substring(4) }
    try {
        return (Get-RutaCompleta -Ruta $imagen)
    } catch {
        return ''
    }
}

function Test-SesionAbierta {
    param([string]$Sid)
    if (-not (Test-SidDeUsuario -Sid $Sid)) { return $false }
    return Test-Path -LiteralPath ('Registry::HKEY_USERS\' + $Sid)
}

function Get-PerfilesEquipo {
    $lista = New-Object System.Collections.ArrayList
    $avisos = New-Object System.Collections.ArrayList
    $base = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList'
    if (-not (Test-Path -LiteralPath $base)) {
        throw 'Este equipo no tiene la lista de perfiles de Windows.'
    }
    $equipo = $env:COMPUTERNAME
    foreach ($entrada in @(Get-ChildItem -LiteralPath $base)) {
        $sid = [string]$entrada.PSChildName
        if ($sid.EndsWith('.bak')) { continue }
        if (-not (Test-SidDeUsuario -Sid $sid)) { continue }
        $ruta = Get-RutaPerfilRegistrada -Sid $sid
        if ([string]::IsNullOrEmpty($ruta)) { continue }
        $existePerfil = $false
        try { $existePerfil = Test-Path -LiteralPath $ruta } catch { $existePerfil = $true }
        if (-not $existePerfil) { continue }
        if (-not (Test-RutaPerfilOrigen -Ruta $ruta)) { continue }
        $hoja = Split-Path -Leaf $ruta
        if (Test-NombrePerfilExcluido -Nombre $hoja) { continue }
        $cuenta = Get-CuentaDesdeSid -Sid $sid
        $usuario = $hoja
        $dominio = ''
        $confirmada = $false
        if ($cuenta) {
            $usuario = $cuenta.Usuario
            $dominio = $cuenta.Dominio
            $confirmada = $true
        }
        $esDominio = $false
        if ($confirmada -and $dominio.ToLowerInvariant() -ne $equipo.ToLowerInvariant()) {
            $esDominio = $true
        }
        $rid = $sid.Split('-')[-1]
        $marcar = $false
        if ($esDominio -and $rid -ne '500' -and $rid -ne '501') { $marcar = $true }
        $carpetas = New-Object System.Collections.ArrayList
        foreach ($nombreCarpeta in (Get-CarpetasPermitidas)) {
            $candidato = Join-Path $ruta $nombreCarpeta
            try {
                if (Test-Path -LiteralPath $candidato) {
                    $item = Get-Item -LiteralPath $candidato -Force
                    if (-not ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                        [void]$carpetas.Add($nombreCarpeta)
                    }
                }
            } catch {
                continue
            }
        }
        [void]$lista.Add(@{
            Usuario      = $usuario
            Dominio      = $dominio
            Sid          = $sid
            Ruta         = $ruta
            EsDominio    = $esDominio
            Confirmada   = $confirmada
            Marcar       = $marcar
            SesionAbierta = (Test-SesionAbierta -Sid $sid)
            Carpetas     = $carpetas
        })
    }
    return @{ Usuarios = $lista; Avisos = $avisos }
}

function Get-DirectorioDePerfiles {
    $ruta = ''
    try {
        $clave = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList')
        if ($clave) { $ruta = [string]$clave.GetValue('ProfilesDirectory') }
    } catch { }
    if ([string]::IsNullOrEmpty($ruta)) { $ruta = '%SystemDrive%\Users' }
    $ruta = [Environment]::ExpandEnvironmentVariables($ruta)
    $ruta = Get-RutaCompleta -Ruta $ruta
    if ((Split-Path -Leaf $ruta) -ne 'Users') {
        throw 'Windows no tiene los perfiles en la carpeta Usuarios.'
    }
    if (-not (Test-Path -LiteralPath $ruta)) { throw 'No está la carpeta Usuarios de Windows.' }
    if (Test-HayReparseEnCadena -Ruta $ruta) { throw 'La carpeta Usuarios de Windows no se puede usar.' }
    if (Test-RutaDeSistema -RutaCompleta $ruta) { throw 'La carpeta Usuarios de Windows no se puede usar.' }
    return $ruta
}

function Get-SidDeRutaPerfil {
    param([string]$Ruta)
    $buscada = ''
    try { $buscada = Get-RutaCompleta -Ruta $Ruta } catch { return '' }
    $base = $null
    try {
        $base = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList')
    } catch { return '' }
    if (-not $base) { return '' }
    foreach ($nombre in @($base.GetSubKeyNames())) {
        if ($nombre.EndsWith('.bak')) { continue }
        if (-not (Test-SidDeUsuario -Sid $nombre)) { continue }
        $sub = $base.OpenSubKey($nombre)
        if (-not $sub) { continue }
        $imagen = [string]$sub.GetValue('ProfileImagePath')
        if ([string]::IsNullOrEmpty($imagen)) { continue }
        $imagen = [Environment]::ExpandEnvironmentVariables($imagen)
        try { $imagen = Get-RutaCompleta -Ruta $imagen } catch { continue }
        if ($imagen.Equals($buscada, [StringComparison]::OrdinalIgnoreCase)) { return $nombre }
    }
    return ''
}

function Resolve-CarpetaPerfilLibre {
    param(
        [string]$Directorio,
        [string]$Usuario,
        [string]$Dominio,
        [string]$Sid
    )
    $dir = Get-RutaCompleta -Ruta $Directorio
    if ((Split-Path -Leaf $dir) -ne 'Users') { throw 'La carpeta de usuarios no es la habitual.' }
    if (Test-HayReparseEnCadena -Ruta $dir) { throw 'La carpeta de usuarios no se puede usar.' }
    $nombres = New-Object System.Collections.ArrayList
    [void]$nombres.Add($Usuario)
    $conDominio = $Usuario + '.' + $Dominio
    if ($conDominio.ToLowerInvariant() -ne $Usuario.ToLowerInvariant()) {
        [void]$nombres.Add($conDominio)
    }
    foreach ($nombre in @($nombres)) {
        if (-not (Test-SegmentoSimple -Nombre $nombre)) { continue }
        if (Test-NombrePerfilExcluido -Nombre $nombre) { continue }
        $candidata = Get-RutaCompleta -Ruta (Join-Path $dir $nombre)
        if (-not (Test-RutaPerfilDestino -Ruta $candidata)) { continue }
        $dueno = Get-SidDeRutaPerfil -Ruta $candidata
        if ([string]::IsNullOrEmpty($dueno) -or $dueno -eq $Sid) { return $candidata }
    }
    throw ('Ya hay una carpeta en Usuarios con el nombre de ' + $Usuario + ' y pertenece a otra cuenta.')
}

function Set-RegistroDePerfil {
    param(
        [string]$Sid,
        [string]$Ruta
    )
    if (-not (Test-SidDeUsuario -Sid $Sid)) { throw 'La cuenta no es válida.' }
    if (-not (Test-RutaPerfilDestino -Ruta $Ruta)) { throw 'El perfil no está en la carpeta normal de usuarios.' }
    $ruta = Get-RutaCompleta -Ruta $Ruta
    if (-not (Test-Path -LiteralPath $ruta)) { throw 'La carpeta del perfil todavía no existe.' }
    $base = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList', $true)
    if (-not $base) { throw 'Este equipo no tiene la lista de perfiles de Windows.' }
    $sub = $base.CreateSubKey($Sid)
    if (-not $sub) { throw 'No se pudo anotar el perfil en Windows.' }
    $actual = [string]$sub.GetValue('ProfileImagePath')
    if (-not [string]::IsNullOrEmpty($actual)) {
        $actual = [Environment]::ExpandEnvironmentVariables($actual)
        try { $actual = Get-RutaCompleta -Ruta $actual } catch { $actual = '' }
        if (-not [string]::IsNullOrEmpty($actual) -and (Test-Path -LiteralPath $actual) -and -not $actual.Equals($ruta, [StringComparison]::OrdinalIgnoreCase)) {
            throw 'La cuenta ya tiene otra carpeta de perfil.'
        }
    }
    $sub.SetValue('ProfileImagePath', $ruta, [Microsoft.Win32.RegistryValueKind]::String)
    $sidObj = New-Object System.Security.Principal.SecurityIdentifier($Sid)
    $bytes = New-Object byte[] $sidObj.BinaryLength
    $sidObj.GetBinaryForm($bytes, 0)
    $sub.SetValue('Sid', $bytes, [Microsoft.Win32.RegistryValueKind]::Binary)
    if ($null -eq $sub.GetValue('Flags')) {
        $sub.SetValue('Flags', 0, [Microsoft.Win32.RegistryValueKind]::DWord)
    }
    if ($null -eq $sub.GetValue('RefCount')) {
        $sub.SetValue('RefCount', 0, [Microsoft.Win32.RegistryValueKind]::DWord)
    }
    $ref = 0
    try { $ref = [int]$sub.GetValue('RefCount') } catch { $ref = 0 }
    if ((-not (Test-SesionAbierta -Sid $Sid)) -and $ref -eq 0) {
        $sub.SetValue('State', 0, [Microsoft.Win32.RegistryValueKind]::DWord)
    }
    $sub.Flush()
}

function Copy-PlantillaDePerfil {
    param([string]$RutaPerfil)
    if (-not (Test-RutaPerfilDestino -Ruta $RutaPerfil)) { throw 'El perfil no está en la carpeta normal de usuarios.' }
    $destino = Join-Path (Get-RutaCompleta -Ruta $RutaPerfil) 'NTUSER.DAT'
    if (Test-Path -LiteralPath $destino) { return }
    $origen = Join-Path (Get-DirectorioDePerfiles) 'Default\NTUSER.DAT'
    if (-not (Test-Path -LiteralPath $origen)) { throw 'Windows no tiene la plantilla de un perfil nuevo.' }
    $item = Get-Item -LiteralPath $origen -Force
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'La plantilla del perfil no se puede usar.' }
    $entrada = $null
    $salida = $null
    try {
        $entrada = [IO.File]::Open($origen, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        $salida = [IO.File]::Open($destino, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
        $entrada.CopyTo($salida)
    } finally {
        if ($salida) { $salida.Dispose() }
        if ($entrada) { $entrada.Dispose() }
    }
    $copiado = Get-Item -LiteralPath $destino -Force
    $copiado.Attributes = [IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System
}

function Grant-PerfilAlUsuario {
    param(
        [string]$RutaPerfil,
        [string]$Sid
    )
    if (-not (Test-SidDeUsuario -Sid $Sid)) { throw 'La cuenta no es válida.' }
    if (-not (Test-RutaPerfilDestino -Ruta $RutaPerfil)) { throw 'El perfil no está en la carpeta normal de usuarios.' }
    $completa = Get-RutaCompleta -Ruta $RutaPerfil
    $spec = '*' + $Sid + ':(OI)(CI)F'
    & icacls.exe $completa '/grant' '*S-1-5-18:(OI)(CI)F' '/grant' '*S-1-5-32-544:(OI)(CI)F' '/grant' $spec '/C' > $null 2>&1
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo dar acceso a la carpeta de la persona.' }
    & icacls.exe $completa '/setowner' ('*' + $Sid) '/C' > $null 2>&1
    $hive = Join-Path $completa 'NTUSER.DAT'
    if (Test-Path -LiteralPath $hive) {
        & icacls.exe $hive '/grant' '*S-1-5-18:F' '/grant' '*S-1-5-32-544:F' '/grant' ('*' + $Sid + ':F') '/C' > $null 2>&1
        if ($LASTEXITCODE -ne 0) { throw 'No se pudo dar acceso al perfil de Windows de la persona.' }
        & icacls.exe $hive '/setowner' ('*' + $Sid) '/C' > $null 2>&1
    }
}

function New-PerfilParaCuenta {
    param(
        [string]$Sid,
        [string]$Usuario,
        [string]$Dominio,
        [switch]$RequerirCarpetaDeWindows
    )
    if (-not (Test-SidDeUsuario -Sid $Sid)) { throw 'La cuenta no es válida.' }
    if (-not (Test-NombreCuenta -Nombre $Usuario)) { throw 'El nombre de la cuenta no es válido.' }
    if (-not (Test-NombreDominio -Nombre $Dominio)) { throw 'El dominio no es válido.' }
    if ($env:PROCESSOR_ARCHITEW6432) {
        throw 'Abre el programa con Iniciar.vbs para que la carpeta quede en Usuarios.'
    }
    $cuenta = Get-CuentaDesdeSid -Sid $Sid
    if (-not $cuenta) {
        throw ('Windows no reconoce la cuenta ' + $Dominio + '\' + $Usuario + ' en este equipo.')
    }
    if ($cuenta.Usuario.ToLowerInvariant() -ne $Usuario.ToLowerInvariant() -or $cuenta.Dominio.ToLowerInvariant() -ne $Dominio.ToLowerInvariant()) {
        throw ('La cuenta ' + $Dominio + '\' + $Usuario + ' no coincide con la de este equipo.')
    }
    $directorio = Get-DirectorioDePerfiles
    $existente = Get-RutaPerfilRegistrada -Sid $Sid
    if (-not [string]::IsNullOrEmpty($existente) -and (Test-Path -LiteralPath $existente)) {
        if (-not (Test-RutaPerfilDestino -Ruta $existente)) {
            throw ('El perfil de ' + $Usuario + ' no está en la carpeta normal de usuarios.')
        }
        return $existente
    }
    $codigoCreacion = 0
    $textoCreado = ''
    try {
        $creado = Invoke-CrearPerfilWindows -Sid $Sid -Usuario $Usuario
        $codigoCreacion = [int]$creado.Codigo
        $textoCreado = [string]$creado.Texto
    } catch {
        $codigoCreacion = -1
    }
    $avisoCarpeta = 'No se pudo crear la carpeta de ' + $Usuario + ' en Usuarios.'
    if ($codigoCreacion -ne 0) {
        $codigoVisible = $codigoCreacion
        if ($codigoCreacion -lt 0) { $codigoVisible = $codigoCreacion -band 65535 }
        if ($codigoVisible -ne 0) { $avisoCarpeta = $avisoCarpeta + ' Código ' + $codigoVisible + '.' }
    }
    $ruta = Get-RutaPerfilRegistrada -Sid $Sid
    if ([string]::IsNullOrEmpty($ruta) -and -not [string]::IsNullOrEmpty($textoCreado)) {
        try {
            $posible = Get-RutaCompleta -Ruta $textoCreado
            if (Test-RutaPerfilDestino -Ruta $posible) { $ruta = $posible }
        } catch { }
    }
    if ((-not [string]::IsNullOrEmpty($ruta)) -and (Test-RutaPerfilDestino -Ruta $ruta)) {
        if (-not (Test-Path -LiteralPath $ruta)) {
            [IO.Directory]::CreateDirectory($ruta) | Out-Null
        }
    } elseif ($RequerirCarpetaDeWindows) {
        if ($codigoCreacion -eq 5 -or $codigoCreacion -eq -2147024891) {
            throw 'Hace falta abrir el programa como administrador para preparar los perfiles.'
        }
        throw $avisoCarpeta
    } else {
        $ruta = Resolve-CarpetaPerfilLibre -Directorio $directorio -Usuario $Usuario -Dominio $Dominio -Sid $Sid
        if (-not (Test-Path -LiteralPath $ruta)) {
            [IO.Directory]::CreateDirectory($ruta) | Out-Null
        }
    }
    if ([string]::IsNullOrEmpty($ruta) -or -not (Test-Path -LiteralPath $ruta)) {
        if ($codigoCreacion -eq 5 -or $codigoCreacion -eq -2147024891) {
            throw 'Hace falta abrir el programa como administrador para preparar los perfiles.'
        }
        throw $avisoCarpeta
    }
    if (-not (Test-RutaPerfilDestino -Ruta $ruta)) {
        throw ('El perfil de ' + $Usuario + ' no quedó en la carpeta normal de usuarios.')
    }
    Set-RegistroDePerfil -Sid $Sid -Ruta $ruta
    $registrada = Get-RutaPerfilRegistrada -Sid $Sid
    if ([string]::IsNullOrEmpty($registrada) -or -not $registrada.Equals((Get-RutaCompleta -Ruta $ruta), [StringComparison]::OrdinalIgnoreCase)) {
        throw ('El perfil de ' + $Usuario + ' no quedó asociado a su cuenta.')
    }
    if (-not (Test-Path -LiteralPath $registrada)) {
        throw $avisoCarpeta
    }
    if ($RequerirCarpetaDeWindows -and -not (Test-Path -LiteralPath (Join-Path $registrada 'NTUSER.DAT'))) {
        throw $avisoCarpeta
    }
    return $registrada
}

function Grant-CarpetasAlUsuario {
    param(
        [string]$RutaPerfil,
        [string]$Sid,
        $Carpetas
    )
    if (-not (Test-SidDeUsuario -Sid $Sid)) { throw 'La cuenta no es válida.' }
    if (-not (Test-RutaPerfilDestino -Ruta $RutaPerfil)) {
        throw 'No se pueden ajustar los permisos fuera del perfil.'
    }
    $problemas = New-Object System.Collections.ArrayList
    foreach ($nombre in @($Carpetas)) {
        $permitida = $false
        foreach ($item in (Get-CarpetasPermitidas)) {
            if ($item -eq [string]$nombre) { $permitida = $true; break }
        }
        if (-not $permitida) { continue }
        $destino = Join-Path $RutaPerfil ([string]$nombre)
        if (-not (Test-Path -LiteralPath $destino)) { continue }
        if (-not (Test-RutaPerfilDestino -Ruta (Split-Path -Parent $destino))) {
            # El padre del Escritorio es el perfil; se valida arriba.
        }
        $completa = Get-RutaCompleta -Ruta $destino
        $prefijo = (Get-RutaCompleta -Ruta $RutaPerfil) + '\'
        if (-not $completa.StartsWith($prefijo, [StringComparison]::OrdinalIgnoreCase)) { continue }
        $spec = '*' + $Sid + ':(OI)(CI)F'
        & icacls.exe $completa '/setowner' ('*' + $Sid) '/T' '/C' > $null 2>&1
        if ($LASTEXITCODE -ne 0) {
            [void]$problemas.Add((Get-NombreCarpetaVisible -Nombre $nombre) + ': no se pudo dejar a la persona como dueña de sus archivos.')
        }
        & icacls.exe $completa '/grant' '*S-1-5-18:(OI)(CI)F' '/T' '/C' '/grant' '*S-1-5-32-544:(OI)(CI)F' '/T' '/C' '/grant' $spec '/T' '/C' > $null 2>&1
        if ($LASTEXITCODE -ne 0) {
            [void]$problemas.Add((Get-NombreCarpetaVisible -Nombre $nombre) + ': no se pudo conceder el uso de la carpeta.')
        }
    }
    return $problemas
}

function Remove-RegistroDePerfil {
    param([string]$Sid)
    if (-not (Test-SidDeUsuario -Sid $Sid)) { throw 'La cuenta no es válida.' }
    $base = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList', $true)
    if (-not $base) { return }
    try {
        foreach ($nombre in @($base.GetSubKeyNames())) {
            if ($nombre -eq $Sid) {
                $base.DeleteSubKeyTree($Sid, $false)
                break
            }
        }
    } finally {
        $base.Close()
    }
}

function Move-PerfilParaIngresoLimpio {
    param([string]$Sid)
    if (-not (Test-SidDeUsuario -Sid $Sid)) { throw 'La cuenta no es válida.' }
    if (Test-SesionAbierta -Sid $Sid) {
        throw 'La sesión de la persona está abierta. Ciérrala por completo y vuelve a ejecutar.'
    }
    $ruta = Get-RutaPerfilRegistrada -Sid $Sid
    if ([string]::IsNullOrEmpty($ruta)) { return '' }
    if (-not (Test-Path -LiteralPath $ruta)) {
        Remove-RegistroDePerfil -Sid $Sid
        return ''
    }
    if (-not (Test-RutaPerfilDestino -Ruta $ruta)) {
        throw 'El perfil no está en la carpeta normal de usuarios.'
    }
    $directorio = Split-Path -Parent $ruta
    $hoja = Split-Path -Leaf $ruta
    $baseNombre = $hoja + '.anterior'
    if ($baseNombre.Length -gt 70) { $baseNombre = $hoja.Substring(0, 50) + '.anterior' }
    $destino = Join-Path $directorio $baseNombre
    $indice = 2
    while (Test-Path -LiteralPath $destino) {
        $destino = Join-Path $directorio ($baseNombre + $indice)
        $indice++
        if ($indice -gt 30) { throw 'No se pudo apartar el perfil anterior.' }
    }
    [IO.Directory]::Move($ruta, $destino)
    Remove-RegistroDePerfil -Sid $Sid
    return $destino
}

function Repair-PermisosDePerfil {
    param(
        [string]$RutaPerfil,
        [string]$Sid,
        $Carpetas
    )
    if (-not (Test-SidDeUsuario -Sid $Sid)) { throw 'La cuenta no es válida.' }
    if (-not (Test-RutaPerfilDestino -Ruta $RutaPerfil)) { throw 'El perfil no está en la carpeta normal de usuarios.' }
    if (Test-SesionAbierta -Sid $Sid) {
        throw 'La sesión de la persona está abierta. Ciérrala por completo y vuelve a ejecutar.'
    }
    Grant-PerfilAlUsuario -RutaPerfil $RutaPerfil -Sid $Sid
    $lista = $Carpetas
    if (-not $lista) { $lista = Get-CarpetasPermitidas }
    $problemas = Grant-CarpetasAlUsuario -RutaPerfil $RutaPerfil -Sid $Sid -Carpetas $lista
    if ($problemas.Count -gt 0) { throw [string]$problemas[0] }
    $hive = Join-Path (Get-RutaCompleta -Ruta $RutaPerfil) 'NTUSER.DAT'
    if (-not (Test-Path -LiteralPath $hive)) { throw 'Falta el perfil de Windows de la persona.' }
    $item = Get-Item -LiteralPath $hive -Force
    if ($item.Attributes -band [IO.FileAttributes]::ReadOnly) {
        $item.Attributes = $item.Attributes -bxor [IO.FileAttributes]::ReadOnly
    }
    Invoke-AsegurarHiveUsuario -RutaHive $hive -Sid $Sid
}
