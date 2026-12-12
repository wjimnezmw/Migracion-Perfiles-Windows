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
    $clave = $null
    try {
        $clave = [Microsoft.Win32.Registry]::Users.OpenSubKey($Sid)
        if ($clave) { return $true }
    } catch { }
    finally {
        if ($clave) { $clave.Close() }
    }
    return $false
}

function Get-SidDuenoDeRuta {
    param([string]$Ruta)
    try {
        $acl = Get-Acl -LiteralPath $Ruta
        $texto = [string]$acl.Owner
        if ([string]::IsNullOrEmpty($texto)) { return '' }
        $cuenta = New-Object System.Security.Principal.NTAccount($texto)
        return [string]$cuenta.Translate([System.Security.Principal.SecurityIdentifier]).Value
    } catch {
        return ''
    }
}

function Get-RutaPerfilDeSesion {
    param([string]$Sid)
    if (-not (Test-SidDeUsuario -Sid $Sid)) { return '' }
    $clave = $null
    try {
        $clave = [Microsoft.Win32.Registry]::Users.OpenSubKey($Sid + '\Volatile Environment')
        if (-not $clave) { return '' }
        $ruta = [string]$clave.GetValue('USERPROFILE')
        if ([string]::IsNullOrEmpty($ruta)) { return '' }
        return (Get-RutaCompleta -Ruta $ruta)
    } catch {
        return ''
    } finally {
        if ($clave) { $clave.Close() }
    }
}

function Test-CuentaApartada {
    param(
        [string]$Dominio,
        [string]$Usuario
    )
    if ([string]::IsNullOrEmpty($Usuario) -or [string]::IsNullOrEmpty($Dominio)) { return $false }
    $nombre = $Usuario.Trim().ToLowerInvariant()
    $dominioLimpio = $Dominio.Trim().ToLowerInvariant()
    if ($nombre -eq 'mcvadmin' -and $dominioLimpio -ne 'mcvdomain') { return $true }
    if ($dominioLimpio -ne 'mcvdomain') { return $false }
    if ($nombre -eq 'help desk') { return $true }
    if ($nombre -eq 'epoadmin') { return $true }
    if ($nombre -eq 'administrador') { return $true }
    return $false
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
        if (Test-CuentaApartada -Dominio $dominio -Usuario $usuario) { $marcar = $false }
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

function Test-HiveDePerfil {
    param([string]$Ruta)
    if ([string]::IsNullOrEmpty($Ruta)) { return $false }
    if (-not (Test-RutaPerfilDestino -Ruta $Ruta)) { return $false }
    if (-not (Test-Path -LiteralPath $Ruta)) { return $false }
    return (Test-Path -LiteralPath (Join-Path (Get-RutaCompleta -Ruta $Ruta) 'NTUSER.DAT'))
}

function Get-RutaPerfilBak {
    param([string]$Sid)
    if (-not (Test-SidDeUsuario -Sid $Sid)) { return '' }
    $clave = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\' + $Sid + '.bak'
    if (-not (Test-Path -LiteralPath $clave)) { return '' }
    try { $props = Get-ItemProperty -LiteralPath $clave } catch { return '' }
    $imagen = [string](Get-PropiedadSegura -Objeto $props -Nombre 'ProfileImagePath')
    if ([string]::IsNullOrEmpty($imagen)) { return '' }
    try { $imagen = [Environment]::ExpandEnvironmentVariables($imagen) } catch { return '' }
    $imagen = $imagen.Trim()
    if ($imagen.StartsWith('\\?\')) { $imagen = $imagen.Substring(4) }
    try { return (Get-RutaCompleta -Ruta $imagen) } catch { return '' }
}

function Remove-ClaveDePerfil {
    param(
        [string]$Sid,
        [string]$Nombre
    )
    if (-not (Test-SidDeUsuario -Sid $Sid)) { return }
    if ($Nombre -ne $Sid -and $Nombre -ne ($Sid + '.bak')) { return }
    $base = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList', $true)
    if (-not $base) { return }
    try {
        foreach ($item in @($base.GetSubKeyNames())) {
            if ($item -eq $Nombre) {
                $base.DeleteSubKeyTree($Nombre, $false)
                break
            }
        }
    } finally {
        $base.Close()
    }
}

function Test-CarpetaLibreParaCuenta {
    param(
        [string]$Ruta,
        [string]$Sid
    )
    if (-not (Test-RutaPerfilDestino -Ruta $Ruta)) { return $false }
    $dueno = Get-SidDeRutaPerfil -Ruta $Ruta
    if ([string]::IsNullOrEmpty($dueno) -or $dueno -eq $Sid) { return $true }
    return $false
}

function Get-CarpetaApartada {
    param(
        [string]$Sid,
        [string]$Usuario,
        [string]$Dominio
    )
    $dir = Get-DirectorioDePerfiles
    $bases = New-Object System.Collections.ArrayList
    [void]$bases.Add($Usuario)
    $conDominio = $Usuario + '.' + $Dominio
    if ($conDominio.ToLowerInvariant() -ne $Usuario.ToLowerInvariant()) {
        [void]$bases.Add($conDominio)
    }
    $mejor = ''
    $mejorIndice = -1
    foreach ($baseNombre in @($bases)) {
        $indice = 0
        while ($indice -le 30) {
            $nombre = $baseNombre + '.anterior'
            if ($indice -gt 0) { $nombre = $baseNombre + '.anterior' + $indice }
            $candidata = Join-Path $dir $nombre
            if ((Test-HiveDePerfil -Ruta $candidata) -and (Test-CarpetaLibreParaCuenta -Ruta $candidata -Sid $Sid)) {
                if ($indice -ge $mejorIndice) {
                    $mejor = Get-RutaCompleta -Ruta $candidata
                    $mejorIndice = $indice
                }
            }
            $indice++
        }
    }
    return $mejor
}

function Restore-CarpetaApartada {
    param(
        [string]$Sid,
        [string]$Usuario,
        [string]$Dominio
    )
    $apartada = Get-CarpetaApartada -Sid $Sid -Usuario $Usuario -Dominio $Dominio
    if ([string]::IsNullOrEmpty($apartada)) { return '' }
    $dir = Get-DirectorioDePerfiles
    $destino = Get-RutaCompleta -Ruta (Join-Path $dir $Usuario)
    if (Test-Path -LiteralPath $destino) { return '' }
    if (-not (Test-CarpetaLibreParaCuenta -Ruta $destino -Sid $Sid)) { return '' }
    [IO.Directory]::Move($apartada, $destino)
    return $destino
}

function Move-CarpetaSinPerfil {
    param(
        [string]$Ruta,
        [string]$Sid
    )
    if (-not (Test-CarpetaLibreParaCuenta -Ruta $Ruta -Sid $Sid)) { return $false }
    if (Test-HiveDePerfil -Ruta $Ruta) { return $false }
    if (-not (Test-Path -LiteralPath $Ruta)) { return $false }
    $completa = Get-RutaCompleta -Ruta $Ruta
    $dir = Split-Path -Parent $completa
    $hoja = Split-Path -Leaf $completa
    $baseNombre = $hoja + '.anterior'
    if ($baseNombre.Length -gt 70) { $baseNombre = $hoja.Substring(0, 50) + '.anterior' }
    $destino = Join-Path $dir $baseNombre
    $indice = 2
    while (Test-Path -LiteralPath $destino) {
        $destino = Join-Path $dir ($baseNombre + $indice)
        $indice++
        if ($indice -gt 30) { return $false }
    }
    [IO.Directory]::Move($completa, $destino)
    return $true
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
        throw 'Abre el programa con Iniciar.bat para que la carpeta quede en Usuarios.'
    }
    $cuenta = Get-CuentaDesdeSid -Sid $Sid
    if (-not $cuenta) {
        throw ('Windows no reconoce la cuenta ' + $Dominio + '\' + $Usuario + ' en este equipo.')
    }
    if ($cuenta.Usuario.ToLowerInvariant() -ne $Usuario.ToLowerInvariant() -or $cuenta.Dominio.ToLowerInvariant() -ne $Dominio.ToLowerInvariant()) {
        throw ('La cuenta ' + $Dominio + '\' + $Usuario + ' no coincide con la de este equipo.')
    }
    $directorio = Get-DirectorioDePerfiles
    if (Test-SesionAbierta -Sid $Sid) {
        $deSesion = Use-CarpetaDeCuenta -Sid $Sid -Ruta (Get-RutaPerfilDeSesion -Sid $Sid)
        if (-not [string]::IsNullOrEmpty($deSesion)) { return $deSesion }
        $halladaAbierta = Use-CarpetaDeCuenta -Sid $Sid -Ruta (Find-CarpetaConHiveDeCuenta -Sid $Sid -Usuario $Usuario -Dominio $Dominio)
        if (-not [string]::IsNullOrEmpty($halladaAbierta)) { return $halladaAbierta }
        throw ('La sesión de ' + $Usuario + ' está abierta. Ciérrala por completo, entra con otra cuenta de administrador y vuelve a ejecutar.')
    }
    $existente = Get-RutaPerfilRegistrada -Sid $Sid
    if (-not [string]::IsNullOrEmpty($existente) -and (Test-Path -LiteralPath $existente)) {
        if (-not (Test-RutaPerfilDestino -Ruta $existente)) {
            throw ('El perfil de ' + $Usuario + ' no está en la carpeta normal de usuarios.')
        }
        if (Test-HiveDePerfil -Ruta $existente) {
            Remove-ClaveDePerfil -Sid $Sid -Nombre ($Sid + '.bak')
            return (Get-RutaCompleta -Ruta $existente)
        }
        if (-not $RequerirCarpetaDeWindows) {
            return (Get-RutaCompleta -Ruta $existente)
        }
        if (-not (Move-CarpetaSinPerfil -Ruta $existente -Sid $Sid)) {
            throw ('Windows no pudo crear la carpeta de ' + $Usuario + ' en Usuarios. Cierra su sesión por completo, reinicia el equipo y vuelve a ejecutar.')
        }
        Remove-RegistroDePerfil -Sid $Sid
    } elseif (-not [string]::IsNullOrEmpty($existente)) {
        Remove-RegistroDePerfil -Sid $Sid
    }
    $bak = Get-RutaPerfilBak -Sid $Sid
    if (Test-HiveDePerfil -Ruta $bak) {
        if (-not (Test-CarpetaLibreParaCuenta -Ruta $bak -Sid $Sid)) {
            throw ('Ya hay una carpeta en Usuarios con el nombre de ' + $Usuario + ' y pertenece a otra cuenta.')
        }
        Set-RegistroDePerfil -Sid $Sid -Ruta $bak
        Remove-ClaveDePerfil -Sid $Sid -Nombre ($Sid + '.bak')
        return (Get-RutaCompleta -Ruta $bak)
    }
    Remove-ClaveDePerfil -Sid $Sid -Nombre ($Sid + '.bak')
    $nombres = New-Object System.Collections.ArrayList
    [void]$nombres.Add($Usuario)
    $conDominio = $Usuario + '.' + $Dominio
    if ($conDominio.ToLowerInvariant() -ne $Usuario.ToLowerInvariant()) { [void]$nombres.Add($conDominio) }
    foreach ($nombre in @($nombres)) {
        $candidata = Join-Path $directorio $nombre
        if (-not (Test-HiveDePerfil -Ruta $candidata)) { continue }
        if (-not (Test-CarpetaLibreParaCuenta -Ruta $candidata -Sid $Sid)) {
            throw ('Ya hay una carpeta en Usuarios con el nombre de ' + $Usuario + ' y pertenece a otra cuenta.')
        }
        Set-RegistroDePerfil -Sid $Sid -Ruta $candidata
        return (Get-RutaCompleta -Ruta $candidata)
    }
    if ($RequerirCarpetaDeWindows) {
        $recuperada = Restore-CarpetaApartada -Sid $Sid -Usuario $Usuario -Dominio $Dominio
        if (Test-HiveDePerfil -Ruta $recuperada) {
            Set-RegistroDePerfil -Sid $Sid -Ruta $recuperada
            return (Get-RutaCompleta -Ruta $recuperada)
        }
        $hallada = Use-CarpetaDeCuenta -Sid $Sid -Ruta (Find-CarpetaConHiveDeCuenta -Sid $Sid -Usuario $Usuario -Dominio $Dominio)
        if (-not [string]::IsNullOrEmpty($hallada)) { return $hallada }
    }
    $codigoCreacion = 0
    $textoCreado = ''
    $intento = 0
    while ($intento -lt 2) {
        $intento++
        $codigoCreacion = 0
        $textoCreado = ''
        try {
            $creado = Invoke-CrearPerfilWindows -Sid $Sid -Usuario $Usuario
            $codigoCreacion = [int]$creado.Codigo
            $textoCreado = [string]$creado.Texto
        } catch {
            $codigoCreacion = -1
        }
        $ruta = Get-RutaPerfilRegistrada -Sid $Sid
        if ([string]::IsNullOrEmpty($ruta) -and -not [string]::IsNullOrEmpty($textoCreado)) {
            try {
                $posible = Get-RutaCompleta -Ruta $textoCreado
                if (Test-RutaPerfilDestino -Ruta $posible) { $ruta = $posible }
            } catch { }
        }
        if ((Test-HiveDePerfil -Ruta $ruta) -and (Test-CarpetaLibreParaCuenta -Ruta $ruta -Sid $Sid)) {
            Set-RegistroDePerfil -Sid $Sid -Ruta $ruta
            return (Get-RutaCompleta -Ruta $ruta)
        }
        if (-not $RequerirCarpetaDeWindows) { break }
        $listaNombres = @($Usuario)
        if ($conDominio.ToLowerInvariant() -ne $Usuario.ToLowerInvariant()) { $listaNombres += $conDominio }
        foreach ($nombreHecho in $listaNombres) {
            $hecho = Join-Path $directorio $nombreHecho
            if ((Test-HiveDePerfil -Ruta $hecho) -and (Test-CarpetaLibreParaCuenta -Ruta $hecho -Sid $Sid)) {
                Set-RegistroDePerfil -Sid $Sid -Ruta $hecho
                return (Get-RutaCompleta -Ruta $hecho)
            }
        }
        $estorba = Join-Path $directorio $Usuario
        if (($intento -eq 1) -and $codigoCreacion -ne 0 -and (Test-Path -LiteralPath $estorba) -and -not (Test-HiveDePerfil -Ruta $estorba)) {
            if (-not (Move-CarpetaSinPerfil -Ruta $estorba -Sid $Sid)) { break }
            continue
        }
        break
    }
    if ($RequerirCarpetaDeWindows) {
        $halladaFinal = Use-CarpetaDeCuenta -Sid $Sid -Ruta (Find-CarpetaConHiveDeCuenta -Sid $Sid -Usuario $Usuario -Dominio $Dominio)
        if (-not [string]::IsNullOrEmpty($halladaFinal)) { return $halladaFinal }
    }
    if (-not $RequerirCarpetaDeWindows) {
        $ruta = Resolve-CarpetaPerfilLibre -Directorio $directorio -Usuario $Usuario -Dominio $Dominio -Sid $Sid
        if (-not (Test-Path -LiteralPath $ruta)) {
            [IO.Directory]::CreateDirectory($ruta) | Out-Null
        }
        if (-not (Test-RutaPerfilDestino -Ruta $ruta)) {
            throw ('El perfil de ' + $Usuario + ' no quedó en la carpeta normal de usuarios.')
        }
        Set-RegistroDePerfil -Sid $Sid -Ruta $ruta
        return (Get-RutaCompleta -Ruta $ruta)
    }
    $bajo = [int]($codigoCreacion -band 65535)
    if ($bajo -lt 0) { $bajo += 65536 }
    if ($codigoCreacion -eq 5 -or $codigoCreacion -eq -2147024891 -or $bajo -eq 5) {
        throw 'Hace falta abrir el programa como administrador para preparar los perfiles.'
    }
    if ($bajo -eq 183 -or $bajo -eq 80) {
        throw ('Windows todavía recuerda el perfil de ' + $Usuario + '. Reinicia el equipo con su sesión cerrada y vuelve a ejecutar.')
    }
    throw ('Windows no pudo crear la carpeta de ' + $Usuario + ' en Usuarios. Código ' + $bajo + '. Reinicia el equipo y vuelve a ejecutar.')
}

function Invoke-Icacls {
    param([string[]]$Argumentos)
    $anterior = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & icacls.exe @Argumentos > $null 2>&1
    } catch { }
    finally {
        $ErrorActionPreference = $anterior
    }
}

function Set-AccesoEnArbol {
    param(
        [string]$Ruta,
        [string]$Sid,
        [bool]$ParaUsuario,
        [int]$Profundidad = 0
    )
    if ($Profundidad -gt 80) { return }
    if ($ParaUsuario) {
        [void](Grant-AccesoUsuario -Ruta $Ruta -Sid $Sid)
    } else {
        [void](Grant-AccesoAdministrador -Ruta $Ruta)
    }
    $listado = Get-ListadoDirectorio -Ruta $Ruta
    if ([string]::IsNullOrEmpty($listado) -or -not $listado.StartsWith('OK')) { return }
    $lineas = $listado.Split([char[]]@(10), [StringSplitOptions]::RemoveEmptyEntries)
    foreach ($linea in @($lineas)) {
        if ($linea -eq 'OK') { continue }
        $trozos = $linea.Split([char[]]@(9), 3)
        if ($trozos.Length -lt 3) { continue }
        $atributos = [uint32]$trozos[0]
        if (($atributos -band 1024) -ne 0) { continue }
        $nombre = $trozos[2].TrimEnd([char]13)
        if ($nombre -eq '.' -or $nombre -eq '..') { continue }
        $hijo = Join-Path $Ruta $nombre
        if (($atributos -band 16) -ne 0) {
            Set-AccesoEnArbol -Ruta $hijo -Sid $Sid -ParaUsuario $ParaUsuario -Profundidad ($Profundidad + 1)
        } elseif ($ParaUsuario) {
            [void](Grant-AccesoUsuario -Ruta $hijo -Sid $Sid)
        } else {
            [void](Grant-AccesoAdministrador -Ruta $hijo)
        }
    }
}

function Grant-EntradaAlPerfil {
    param(
        [string]$RutaPerfil,
        [string]$Sid
    )
    if (-not (Test-RutaPerfilDestino -Ruta $RutaPerfil)) { return }
    if (-not (Test-SidDeUsuario -Sid $Sid)) { return }
    $raiz = Get-RutaCompleta -Ruta $RutaPerfil
    [void](Grant-AccesoAdministrador -Ruta $raiz)
    foreach ($nombre in (Get-CarpetasPermitidas)) {
        $carpeta = Join-Path $raiz ([string]$nombre)
        if (-not (Test-Path -LiteralPath $carpeta)) {
            New-Item -ItemType Directory -Path $carpeta | Out-Null
        }
        Set-AccesoEnArbol -Ruta $carpeta -Sid $Sid -ParaUsuario $false
    }
}

function Grant-PerfilAlUsuario {
    param(
        [string]$RutaPerfil,
        [string]$Sid
    )
    if (-not (Test-RutaPerfilDestino -Ruta $RutaPerfil)) { return }
    if (-not (Test-SidDeUsuario -Sid $Sid)) { return }
    $raiz = Get-RutaCompleta -Ruta $RutaPerfil
    [void](Grant-AccesoUsuario -Ruta $raiz -Sid $Sid)
    foreach ($nombre in (Get-CarpetasPermitidas)) {
        $carpeta = Join-Path $raiz ([string]$nombre)
        if (-not (Test-Path -LiteralPath $carpeta)) { continue }
        Set-AccesoEnArbol -Ruta $carpeta -Sid $Sid -ParaUsuario $true
    }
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

function Find-CarpetaConHiveDeCuenta {
    param(
        [string]$Sid,
        [string]$Usuario,
        [string]$Dominio
    )
    $dir = Get-DirectorioDePerfiles
    $mejor = ''
    foreach ($entrada in @([IO.Directory]::GetDirectories($dir))) {
        $completa = ''
        try { $completa = Get-RutaCompleta -Ruta ([string]$entrada) } catch { continue }
        if (-not (Test-RutaPerfilDestino -Ruta $completa)) { continue }
        $hoja = Split-Path -Leaf $completa
        if (Test-NombrePerfilExcluido -Nombre $hoja) { continue }
        if (-not (Test-HiveDePerfil -Ruta $completa)) { continue }
        $nombreOk = Test-NombreDeCarpetaDeCuenta -Nombre $hoja -Usuario $Usuario -Dominio $Dominio
        $dueno = Get-SidDuenoDeRuta -Ruta $completa
        $duenoHive = Get-SidDuenoDeRuta -Ruta (Join-Path $completa 'NTUSER.DAT')
        if (-not [string]::IsNullOrEmpty($duenoHive) -and $duenoHive.StartsWith('S-1-5-21-') -and $duenoHive -ne $Sid) { continue }
        if (-not $nombreOk -and $dueno -ne $Sid -and $duenoHive -ne $Sid) { continue }
        if (-not [string]::IsNullOrEmpty($dueno) -and $dueno.StartsWith('S-1-5-21-') -and $dueno -ne $Sid -and -not $nombreOk) { continue }
        $mejor = $completa
        if ($nombreOk) { break }
    }
    return $mejor
}

function Use-CarpetaDeCuenta {
    param(
        [string]$Sid,
        [string]$Ruta
    )
    if (-not (Test-HiveDePerfil -Ruta $Ruta)) { return '' }
    if (-not (Test-CarpetaLibreParaCuenta -Ruta $Ruta -Sid $Sid)) { return '' }
    Set-RegistroDePerfil -Sid $Sid -Ruta $Ruta
    Remove-ClaveDePerfil -Sid $Sid -Nombre ($Sid + '.bak')
    return (Get-RutaCompleta -Ruta $Ruta)
}

function Test-NombreDeCarpetaDeCuenta {
    param(
        [string]$Nombre,
        [string]$Usuario,
        [string]$Dominio
    )
    if (-not (Test-SegmentoSimple -Nombre $Nombre)) { return $false }
    if (-not (Test-NombreCuenta -Nombre $Usuario)) { return $false }
    if (-not (Test-NombreDominio -Nombre $Dominio)) { return $false }
    $n = $Nombre.ToLowerInvariant()
    $u = $Usuario.ToLowerInvariant()
    $d = $Dominio.ToLowerInvariant()
    if ($n -eq $u -or $n -eq ($u + '.' + $d)) { return $true }
    $marcas = New-Object System.Collections.ArrayList
    [void]$marcas.Add($u + '.anterior')
    [void]$marcas.Add($u + '.' + $d + '.anterior')
    foreach ($marca in @($marcas)) {
        if ($n.StartsWith([string]$marca)) {
            $resto = $n.Substring(([string]$marca).Length)
            if ($resto -eq '' -or $resto -match '^\d+$') { return $true }
        }
    }
    $cortes = New-Object System.Collections.ArrayList
    [void]$cortes.Add($u + '.')
    [void]$cortes.Add($u + '.' + $d + '.')
    foreach ($corte in @($cortes)) {
        $texto = [string]$corte
        if ($n.StartsWith($texto)) {
            $resto = $n.Substring($texto.Length)
            if ($resto -match '^\d{3}$') { return $true }
        }
    }
    return $false
}

function Remove-ArbolBajoUsuarios {
    param(
        [string]$Ruta,
        [string]$Sid
    )
    if (-not (Test-CarpetaLibreParaCuenta -Ruta $Ruta -Sid $Sid)) { return $false }
    if (-not (Test-RutaPerfilDestino -Ruta $Ruta)) { return $false }
    $raiz = Get-RutaCompleta -Ruta $Ruta
    $users = Get-DirectorioDePerfiles
    $prefijoUsers = $users + '\'
    if (-not $raiz.StartsWith($prefijoUsers, [StringComparison]::OrdinalIgnoreCase)) { return $false }
    if (-not (Test-Path -LiteralPath $raiz)) { return $true }
    $item = Get-Item -LiteralPath $raiz -Force
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { return $false }
    & icacls.exe $raiz '/setowner' '*S-1-5-32-544' '/T' '/C' > $null 2>&1
    & icacls.exe $raiz '/grant' '*S-1-5-32-544:(OI)(CI)F' '/T' '/C' > $null 2>&1
    $dirs = New-Object System.Collections.ArrayList
    $pila = New-Object System.Collections.Stack
    $pila.Push($raiz)
    $prefijo = $raiz + '\'
    while ($pila.Count -gt 0) {
        $actual = [string]$pila.Pop()
        $dentro = $actual.Equals($raiz, [StringComparison]::OrdinalIgnoreCase) -or $actual.StartsWith($prefijo, [StringComparison]::OrdinalIgnoreCase)
        if (-not $dentro) { return $false }
        [void]$dirs.Add($actual)
        foreach ($entrada in @([IO.Directory]::GetFileSystemEntries($actual))) {
            $completa = Get-RutaCompleta -Ruta ([string]$entrada)
            if (-not $completa.StartsWith($prefijo, [StringComparison]::OrdinalIgnoreCase)) { return $false }
            $info = Get-Item -LiteralPath $completa -Force
            if ($info.Attributes -band [IO.FileAttributes]::ReparsePoint) { return $false }
            if ($info.Attributes -band [IO.FileAttributes]::ReadOnly) {
                $info.Attributes = $info.Attributes -bxor [IO.FileAttributes]::ReadOnly
            }
            if ($info.PSIsContainer) { $pila.Push($completa) } else { [IO.File]::Delete($completa) }
        }
    }
    $orden = @($dirs.ToArray() | Sort-Object { $_.Length } -Descending)
    foreach ($dir in $orden) {
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        [IO.Directory]::Delete($dir, $false)
    }
    return -not (Test-Path -LiteralPath $raiz)
}

function Clear-RastrosDeCuenta {
    param(
        [string]$Sid,
        [string]$Usuario,
        [string]$Dominio
    )
    if (-not (Test-EsAdministrador)) { throw 'Hay que abrir el programa como administrador.' }
    if ($env:PROCESSOR_ARCHITEW6432) { throw 'Abre el programa con Iniciar.bat.' }
    if (-not (Test-SidDeUsuario -Sid $Sid)) { throw 'La cuenta no es válida.' }
    if (-not (Test-NombreCuenta -Nombre $Usuario)) { throw 'El nombre de la cuenta no es válido.' }
    if (-not (Test-NombreDominio -Nombre $Dominio)) { throw 'El dominio no es válido.' }
    if (Test-SesionAbierta -Sid $Sid) {
        throw 'La sesión de la persona está abierta. Ciérrala por completo, hasta la pantalla de inicio, y vuelve a ejecutar.'
    }
    $cuenta = Get-CuentaDesdeSid -Sid $Sid
    if (-not $cuenta) { throw ('Windows no reconoce la cuenta ' + $Dominio + '\' + $Usuario + ' en este equipo.') }
    if ($cuenta.Usuario.ToLowerInvariant() -ne $Usuario.ToLowerInvariant() -or $cuenta.Dominio.ToLowerInvariant() -ne $Dominio.ToLowerInvariant()) {
        throw ('La cuenta ' + $Dominio + '\' + $Usuario + ' no coincide con la de este equipo.')
    }
    $avisos = New-Object System.Collections.ArrayList
    $dir = Get-DirectorioDePerfiles
    $vistas = New-Object System.Collections.ArrayList
    $rutasAnotadas = New-Object System.Collections.ArrayList
    $rutaAnotada = Get-RutaPerfilRegistrada -Sid $Sid
    $rutaAnotadaBak = Get-RutaPerfilBak -Sid $Sid
    if (-not [string]::IsNullOrEmpty([string]$rutaAnotada)) { [void]$rutasAnotadas.Add([string]$rutaAnotada) }
    if (-not [string]::IsNullOrEmpty([string]$rutaAnotadaBak)) { [void]$rutasAnotadas.Add([string]$rutaAnotadaBak) }
    foreach ($extra in @($rutasAnotadas)) {
        if ([string]::IsNullOrEmpty([string]$extra)) { continue }
        if (-not (Test-RutaPerfilDestino -Ruta ([string]$extra))) { continue }
        if (-not (Test-Path -LiteralPath ([string]$extra))) { continue }
        [void]$vistas.Add((Get-RutaCompleta -Ruta ([string]$extra)))
    }
    foreach ($entrada in @([IO.Directory]::GetFileSystemEntries($dir))) {
        $nombre = Split-Path -Leaf ([string]$entrada)
        if (-not (Test-NombreDeCarpetaDeCuenta -Nombre $nombre -Usuario $Usuario -Dominio $Dominio)) { continue }
        $completa = ''
        try { $completa = Get-RutaCompleta -Ruta ([string]$entrada) } catch { continue }
        if (-not (Test-RutaPerfilDestino -Ruta $completa)) { continue }
        [void]$vistas.Add($completa)
    }
    foreach ($candidata in @($vistas)) {
        if (-not (Test-CarpetaLibreParaCuenta -Ruta $candidata -Sid $Sid)) {
            [void]$avisos.Add((Split-Path -Leaf $candidata) + ': no se tocó, pertenece a otra cuenta.')
            continue
        }
        $bien = $false
        try { $bien = Remove-ArbolBajoUsuarios -Ruta $candidata -Sid $Sid } catch { $bien = $false }
        if ($bien) {
            [void]$avisos.Add('Se borró la carpeta ' + (Split-Path -Leaf $candidata) + ' de Usuarios.')
        } else {
            [void]$avisos.Add('No se pudo borrar la carpeta ' + (Split-Path -Leaf $candidata) + '.')
        }
    }
    Remove-ClaveDePerfil -Sid $Sid -Nombre $Sid
    Remove-ClaveDePerfil -Sid $Sid -Nombre ($Sid + '.bak')
    [void]$avisos.Add('Se quitó la nota de Windows de esa persona.')
    $espera = 'C:\ProgramData\MigracionPerfiles\Espera\' + $Sid
    if ((Test-RutaEsperaPermitida -Ruta $espera -Sid $Sid) -and (Test-Path -LiteralPath $espera)) {
        & icacls.exe $espera '/setowner' '*S-1-5-32-544' '/T' '/C' > $null 2>&1
        & icacls.exe $espera '/grant' '*S-1-5-32-544:(OI)(CI)F' '/T' '/C' > $null 2>&1
    }
    try { Unregister-EsperaPrimerIngreso -Sid $Sid } catch { }
    [void]$avisos.Add('Se quitó la copia escondida que volvía a poner los archivos al entrar.')
    $nota = 'C:\ProgramData\MigracionPerfiles\Registro\' + $Sid + '.txt'
    if (Test-Path -LiteralPath $nota) {
        $completaNota = Get-RutaCompleta -Ruta $nota
        $esperadaNota = Get-RutaCompleta -Ruta ('C:\ProgramData\MigracionPerfiles\Registro\' + $Sid + '.txt')
        if ($completaNota.Equals($esperadaNota, [StringComparison]::OrdinalIgnoreCase)) {
            [IO.File]::Delete($completaNota)
        }
    }
    if ($avisos.Count -eq 0) { [void]$avisos.Add('No había restos de esa persona en este equipo.') }
    return $avisos
}
