# Segunda copia local. Windows 11 puede vaciar el perfil en el primer ingreso.
$ErrorActionPreference = 'Stop'

function Test-RutaEsperaPermitida {
    param(
        [string]$Ruta,
        [string]$Sid
    )
    if (-not (Test-SidDeUsuario -Sid $Sid)) { return $false }
    $completa = ''
    try { $completa = Get-RutaCompleta -Ruta $Ruta } catch { return $false }
    if ((Split-Path -Leaf $completa) -ne $Sid) { return $false }
    $padre = Split-Path -Parent $completa
    if ([string]::IsNullOrEmpty($padre) -or (Split-Path -Leaf $padre) -ne 'Espera') { return $false }
    if (Test-HayReparseEnCadena -Ruta $completa) { return $false }
    $fija = Get-RutaCompleta -Ruta ('C:\ProgramData\MigracionPerfiles\Espera\' + $Sid)
    if ($completa.Equals($fija, [StringComparison]::OrdinalIgnoreCase)) { return $true }
    $contenedor = Split-Path -Leaf (Split-Path -Parent $padre)
    if ($contenedor -match '^MigracionPerfilesPrueba_[0-9a-fA-F]+$') { return $true }
    return $false
}

function Join-DentroDeRaiz {
    param(
        [string]$Raiz,
        [string]$Relativa,
        [bool]$PermiteCarpeta
    )
    if ([string]::IsNullOrEmpty($Relativa)) { throw 'La ruta se sale de las carpetas permitidas.' }
    if ($Relativa.IndexOf('\') -ge 0 -or $Relativa.IndexOf(':') -ge 0) { throw 'La ruta se sale de las carpetas permitidas.' }
    $partes = $Relativa.Split('/')
    if ($PermiteCarpeta) {
        if ($partes.Length -lt 1) { throw 'La ruta se sale de las carpetas permitidas.' }
    } elseif ($partes.Length -lt 2) {
        throw 'La ruta se sale de las carpetas permitidas.'
    }
    $conocida = $false
    foreach ($item in (Get-CarpetasPermitidas)) {
        if ($item -eq $partes[0]) { $conocida = $true; break }
    }
    if (-not $conocida) { throw 'La ruta se sale de las carpetas permitidas.' }
    $actual = Get-RutaCompleta -Ruta $Raiz
    foreach ($parte in $partes) {
        if (-not (Test-SegmentoSimple -Nombre $parte)) { throw 'La ruta se sale de las carpetas permitidas.' }
        $actual = Join-Path $actual $parte
    }
    $completa = Get-RutaCompleta -Ruta $actual
    $raizCompleta = Get-RutaCompleta -Ruta $Raiz
    $prefijo = $raizCompleta + '\'
    if (-not $completa.StartsWith($prefijo, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'La ruta se sale de las carpetas permitidas.'
    }
    $resto = $completa.Substring($prefijo.Length)
    $esperada = $Relativa.Replace('/', '\')
    if (-not $resto.Equals($esperada, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'La ruta se sale de las carpetas permitidas.'
    }
    return $completa
}

function Test-ArbolSinReparse {
    param([string]$Ruta)
    if (-not (Test-Path -LiteralPath $Ruta)) { return $true }
    $pila = New-Object System.Collections.Stack
    $pila.Push((Get-RutaCompleta -Ruta $Ruta))
    $raiz = Get-RutaCompleta -Ruta $Ruta
    $prefijo = $raiz + '\'
    while ($pila.Count -gt 0) {
        $actual = [string]$pila.Pop()
        $dentro = $actual.Equals($raiz, [StringComparison]::OrdinalIgnoreCase) -or $actual.StartsWith($prefijo, [StringComparison]::OrdinalIgnoreCase)
        if (-not $dentro) { return $false }
        $info = Get-Item -LiteralPath $actual -Force
        if ($info.Attributes -band [IO.FileAttributes]::ReparsePoint) { return $false }
        if (-not $info.PSIsContainer) { continue }
        foreach ($entrada in @([IO.Directory]::GetFileSystemEntries($actual))) {
            $pila.Push((Get-RutaCompleta -Ruta ([string]$entrada)))
        }
    }
    return $true
}

function Copy-CarpetasAEspera {
    param(
        [string]$RutaPerfil,
        [string]$Sid,
        [string]$RutaEspera
    )
    if (-not (Test-SidDeUsuario -Sid $Sid)) { throw 'La cuenta no es válida.' }
    if (-not (Test-RutaPerfilDestino -Ruta $RutaPerfil)) { throw 'El perfil no está en la carpeta normal de usuarios.' }
    if (-not (Test-RutaEsperaPermitida -Ruta $RutaEspera -Sid $Sid)) { throw 'La copia de respaldo no se puede guardar ahí.' }
    if ((Test-UnaRutaDentroDeOtra -Interior $RutaPerfil -Exterior $RutaEspera) -or (Test-UnaRutaDentroDeOtra -Interior $RutaEspera -Exterior $RutaPerfil)) {
        throw 'La copia de respaldo no puede estar dentro del perfil.'
    }
    $perfil = Get-RutaCompleta -Ruta $RutaPerfil
    $espera = Get-RutaCompleta -Ruta $RutaEspera
    $prefijoPerfil = $perfil + '\'
    if (-not (Test-Path -LiteralPath $espera)) {
        New-Item -ItemType Directory -Path $espera | Out-Null
    }
    $copiados = 0
    foreach ($nombreCarpeta in (Get-CarpetasPermitidas)) {
        $origenCarpeta = Join-Path $perfil $nombreCarpeta
        if (-not (Test-Path -LiteralPath $origenCarpeta)) { continue }
        $itemRaiz = Get-Item -LiteralPath $origenCarpeta -Force
        if ($itemRaiz.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
        $destinoCarpeta = Join-DentroDeRaiz -Raiz $espera -Relativa $nombreCarpeta -PermiteCarpeta $true
        if (-not (Test-Path -LiteralPath $destinoCarpeta)) {
            New-Item -ItemType Directory -Path $destinoCarpeta | Out-Null
        }
        $pila = New-Object System.Collections.Stack
        $pila.Push($origenCarpeta)
        while ($pila.Count -gt 0) {
            $actual = [string]$pila.Pop()
            if (-not $actual.StartsWith($prefijoPerfil, [StringComparison]::OrdinalIgnoreCase)) { continue }
            foreach ($entrada in @([IO.Directory]::GetFileSystemEntries($actual))) {
                $completa = Get-RutaCompleta -Ruta ([string]$entrada)
                if (-not $completa.StartsWith($prefijoPerfil, [StringComparison]::OrdinalIgnoreCase)) { continue }
                $info = Get-Item -LiteralPath $completa -Force
                if ($info.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
                $rel = $completa.Substring($prefijoPerfil.Length).Replace('\', '/')
                if ($info.PSIsContainer) {
                    $destinoDir = Join-DentroDeRaiz -Raiz $espera -Relativa $rel -PermiteCarpeta $true
                    if (-not (Test-Path -LiteralPath $destinoDir)) {
                        New-Item -ItemType Directory -Path $destinoDir | Out-Null
                    }
                    $pila.Push($completa)
                    continue
                }
                if (Test-ArchivoOmitido -Nombre $info.Name) { continue }
                if (Test-IconoDeEscritorio -RutaRelativa $rel) { continue }
                if (-not (Test-RutaRelativaPermitida -Ruta $rel)) { continue }
                $destino = Join-DentroDeRaiz -Raiz $espera -Relativa $rel -PermiteCarpeta $false
                $padreDestino = Split-Path -Parent $destino
                if (-not (Test-Path -LiteralPath $padreDestino)) {
                    New-Item -ItemType Directory -Path $padreDestino | Out-Null
                }
                $prefijoEspera = $espera + '\'
                if (-not $destino.StartsWith($prefijoEspera, [StringComparison]::OrdinalIgnoreCase)) { continue }
                if (Test-Path -LiteralPath $destino) {
                    $ya = Get-Item -LiteralPath $destino -Force
                    if ($ya.PSIsContainer -or ($ya.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
                    $mismo = $false
                    if ([int64]$ya.Length -eq [int64]$info.Length) {
                        $hO = Get-HashArchivo -Ruta $completa
                        $hD = Get-HashArchivo -Ruta $destino
                        if ($hO.Hash -eq $hD.Hash) { $mismo = $true }
                    }
                    if ($mismo) { continue }
                    [IO.File]::Delete($destino)
                }
                $enlazado = $false
                if ([IO.Path]::GetPathRoot($completa) -eq [IO.Path]::GetPathRoot($destino)) {
                    $enlazado = Invoke-EnlaceDuro -Nuevo $destino -Existente $completa
                }
                if (-not $enlazado) {
                    [IO.File]::Copy($completa, $destino, $false)
                }
                $copiados++
            }
        }
    }
    return $copiados
}

function Remove-ArbolEspera {
    param(
        [string]$Ruta,
        [string]$Sid
    )
    if (-not (Test-RutaEsperaPermitida -Ruta $Ruta -Sid $Sid)) { return $false }
    $raiz = Get-RutaCompleta -Ruta $Ruta
    if (-not (Test-Path -LiteralPath $raiz)) { return $true }
    if (-not (Test-ArbolSinReparse -Ruta $raiz)) { return $false }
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

function Clear-MarcaDeSoloLectura {
    param([string]$Ruta)
    if (-not (Test-Path -LiteralPath $Ruta)) { return }
    $item = Get-Item -LiteralPath $Ruta -Force
    if ($item.PSIsContainer) { return }
    if ($item.Attributes -band [IO.FileAttributes]::ReadOnly) {
        $item.Attributes = $item.Attributes -bxor [IO.FileAttributes]::ReadOnly
    }
}

function Enable-EscrituraDeEspera {
    param(
        [string]$Ruta,
        [string]$Sid
    )
    if (-not (Test-RutaEsperaPermitida -Ruta $Ruta -Sid $Sid)) { return }
    $completa = Get-RutaCompleta -Ruta $Ruta
    if (Test-HayReparseEnCadena -Ruta $completa) { return }
    & icacls.exe $completa '/C' '/grant' '*S-1-5-18:(OI)(CI)F' '/grant' '*S-1-5-32-544:(OI)(CI)F' > $null 2>&1
    & icacls.exe $completa '/T' '/C' '/grant' '*S-1-5-18:F' '/grant' '*S-1-5-32-544:F' > $null 2>&1
    try { [void](Grant-AccesoAdministrador -Ruta $completa) } catch { }
    $archivo = Join-Path $completa 'Conexiones.txt'
    if (Test-Path -LiteralPath $archivo) {
        Clear-MarcaDeSoloLectura -Ruta $archivo
        try { [void](Grant-AccesoAdministrador -Ruta $archivo) } catch { }
    }
}

function Protect-EsperaDelUsuario {
    param(
        [string]$Ruta,
        [string]$Sid
    )
    if (-not (Test-RutaEsperaPermitida -Ruta $Ruta -Sid $Sid)) { throw 'La copia de respaldo no se puede guardar ahí.' }
    $completa = Get-RutaCompleta -Ruta $Ruta
    if (Test-HayReparseEnCadena -Ruta $completa) { throw 'La copia de respaldo no se puede proteger.' }
    $spec = '*' + $Sid + ':(OI)(CI)RX'
    $lectura = '*' + $Sid + ':RX'
    & icacls.exe $completa '/inheritance:r' '/C' '/grant:r' '*S-1-5-18:(OI)(CI)F' '/grant:r' '*S-1-5-32-544:(OI)(CI)F' '/grant:r' $spec > $null 2>&1
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo proteger la copia de respaldo.' }
    & icacls.exe $completa '/T' '/C' '/grant' '*S-1-5-18:F' '/grant' '*S-1-5-32-544:F' '/grant' $lectura > $null 2>&1
    $padre = Split-Path -Parent $completa
    if ((Split-Path -Leaf $padre) -eq 'Espera') {
        & icacls.exe $padre '/inheritance:r' '/C' '/grant:r' '*S-1-5-18:(OI)(CI)F' '/grant:r' '*S-1-5-32-544:(OI)(CI)F' '/grant:r' '*S-1-5-32-545:(X)' > $null 2>&1
    }
}

function Copy-CompletadorLocal {
    $origen = Join-Path $script:RaizHerramienta 'Completar-PrimerIngreso.ps1'
    if (-not (Test-Path -LiteralPath $origen)) { throw 'Falta el programa que vuelve a colocar las carpetas.' }
    $dir = 'C:\ProgramData\MigracionPerfiles'
    if (Test-HayReparseEnCadena -Ruta $dir) { throw 'No se pudo guardar el programa de primer ingreso.' }
    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir | Out-Null
    }
    $destino = Join-Path $dir 'Completar-PrimerIngreso.ps1'
    [IO.File]::Copy($origen, $destino, $true)
    & icacls.exe $destino '/inheritance:r' '/C' '/grant:r' '*S-1-5-18:F' '/grant:r' '*S-1-5-32-544:F' '/grant:r' '*S-1-5-32-545:RX' > $null 2>&1
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo proteger el programa de primer ingreso.' }
}

function Register-ActiveSetupDePerfil {
    param([string]$Sid)
    if (-not (Test-SidDeUsuario -Sid $Sid)) { throw 'La cuenta no es válida.' }
    $nombre = 'MigracionPerfiles-' + $Sid
    if ($nombre -notmatch '^MigracionPerfiles-S-1-5-21(-\d+){4,12}$') { throw 'La cuenta no es válida.' }
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $programa = 'C:\ProgramData\MigracionPerfiles\Completar-PrimerIngreso.ps1'
    $stub = '"' + $ps + '" -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $programa + '" -Sid ' + $Sid
    $ancla = New-Object System.DateTime 2026, 1, 1, 0, 0, 0, ([System.DateTimeKind]::Utc)
    $marca = [int]([DateTime]::UtcNow.Subtract($ancla).TotalMinutes)
    if ($marca -lt 1) { $marca = 1 }
    $version = '1,0,0,' + [string]$marca
    $padre = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Microsoft\Active Setup\Installed Components', $true)
    if (-not $padre) { throw 'Windows no admite preparar el primer ingreso.' }
    $sub = $padre.CreateSubKey($nombre)
    $sub.SetValue('', 'Migracion de perfiles')
    $sub.SetValue('Version', $version)
    $sub.SetValue('StubPath', $stub)
    $sub.Flush()
}

function Register-TareaPrimerIngreso {
    param(
        [string]$Sid,
        [string]$Dominio,
        [string]$Usuario
    )
    if (-not (Test-SidDeUsuario -Sid $Sid)) { throw 'La cuenta no es válida.' }
    if (-not (Test-NombreCuenta -Nombre $Usuario)) { throw 'El nombre de la cuenta no es válido.' }
    if (-not (Test-NombreDominio -Nombre $Dominio)) { throw 'El dominio no es válido.' }
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $programa = 'C:\ProgramData\MigracionPerfiles\Completar-PrimerIngreso.ps1'
    $servicio = New-Object -ComObject 'Schedule.Service'
    $servicio.Connect()
    $carpeta = $null
    try { $carpeta = $servicio.GetFolder('\MigracionPerfiles') } catch { $carpeta = $null }
    if (-not $carpeta) {
        $raiz = $servicio.GetFolder('\')
        $carpeta = $raiz.CreateFolder('MigracionPerfiles')
    }
    $def = $servicio.NewTask(0)
    $def.RegistrationInfo.Description = 'Vuelve a colocar las carpetas despues del primer ingreso'
    $def.Settings.Enabled = $true
    $def.Settings.StartWhenAvailable = $true
    $def.Settings.DisallowStartIfOnBatteries = $false
    $def.Settings.StopIfGoingOnBatteries = $false
    $def.Settings.AllowDemandStart = $false
    $def.Settings.ExecutionTimeLimit = 'PT15M'
    $def.Settings.MultipleInstances = 2
    $disparo = $def.Triggers.Create(9)
    $disparo.Enabled = $true
    $disparo.UserId = $Dominio + '\' + $Usuario
    $disparo.Delay = 'PT30S'
    $accion = $def.Actions.Create(0)
    $accion.Path = $ps
    $accion.Arguments = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $programa + '" -Sid ' + $Sid
    $def.Principal.UserId = 'SYSTEM'
    $def.Principal.LogonType = 5
    $def.Principal.RunLevel = 1
    [void]$carpeta.RegisterTaskDefinition($Sid, $def, 6, 'SYSTEM', $null, 5, $null)
    try {
        $defRed = $servicio.NewTask(0)
        $defRed.RegistrationInfo.Description = 'Vuelve a conectar las unidades de red despues de entrar'
        $defRed.Settings.Enabled = $true
        $defRed.Settings.StartWhenAvailable = $true
        $defRed.Settings.DisallowStartIfOnBatteries = $false
        $defRed.Settings.StopIfGoingOnBatteries = $false
        $defRed.Settings.AllowDemandStart = $false
        $defRed.Settings.ExecutionTimeLimit = 'PT10M'
        $defRed.Settings.MultipleInstances = 2
        $disparoRed = $defRed.Triggers.Create(9)
        $disparoRed.Enabled = $true
        $disparoRed.UserId = $Dominio + '\' + $Usuario
        $disparoRed.Delay = 'PT60S'
        $accionRed = $defRed.Actions.Create(0)
        $accionRed.Path = $ps
        $accionRed.Arguments = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $programa + '" -Sid ' + $Sid
        $defRed.Principal.UserId = $Dominio + '\' + $Usuario
        $defRed.Principal.LogonType = 3
        $defRed.Principal.RunLevel = 0
        [void]$carpeta.RegisterTaskDefinition(($Sid + 'Red'), $defRed, 6, ($Dominio + '\' + $Usuario), $null, 3, $null)
    } catch {
        throw 'La carpeta quedó en Usuarios. No se pudo dejar la tarea que conecta las unidades al entrar.'
    }
}

function Unregister-EsperaPrimerIngreso {
    param([string]$Sid)
    if (-not (Test-SidDeUsuario -Sid $Sid)) { throw 'La cuenta no es válida.' }
    $nombre = 'MigracionPerfiles-' + $Sid
    try {
        $padre = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Microsoft\Active Setup\Installed Components', $true)
        if ($padre -and ($nombre -match '^MigracionPerfiles-S-1-5-21(-\d+){4,12}$')) {
            $padre.DeleteSubKeyTree($nombre, $false)
        }
    } catch { }
    try {
        $servicio = New-Object -ComObject 'Schedule.Service'
        $servicio.Connect()
        $carpeta = $servicio.GetFolder('\MigracionPerfiles')
        $carpeta.DeleteTask($Sid, 0)
        try { $carpeta.DeleteTask(($Sid + 'Red'), 0) } catch { }
    } catch { }
    $espera = 'C:\ProgramData\MigracionPerfiles\Espera\' + $Sid
    if (Test-RutaEsperaPermitida -Ruta $espera -Sid $Sid) {
        [void](Remove-ArbolEspera -Ruta $espera -Sid $Sid)
    }
}

function Get-TextoDeConexiones {
    param(
        $Unidades
    )
    $lineas = New-Object System.Collections.ArrayList
    if ($Unidades) {
        foreach ($unidad in @($Unidades)) {
            if (-not $unidad) { continue }
            $letra = ([string]$unidad.Letra).ToUpperInvariant()
            $rutaUnc = [string]$unidad.Ruta
            $cuenta = [string]$unidad.Cuenta
            if (-not (Test-LetraDeUnidad -Letra $letra)) { continue }
            if (-not (Test-RutaUnc -Ruta $rutaUnc)) { continue }
            if (-not (Test-CuentaDeConexion -Cuenta $cuenta)) { $cuenta = '' }
            if ($lineas.Count -ge 96) { break }
            [void]$lineas.Add('U|' + $letra + '|' + $rutaUnc + '|' + $cuenta)
        }
    }
    $texto = ''
    foreach ($linea in @($lineas)) { $texto += $linea + "`r`n" }
    return $texto
}

function Set-ConexionesEnPerfil {
    param(
        [string]$RutaPerfil,
        [string]$Sid,
        $Unidades
    )
    if (-not (Test-SidDeUsuario -Sid $Sid)) { return -87 }
    $texto = Get-TextoDeConexiones -Unidades $Unidades
    if ([string]::IsNullOrEmpty($texto)) { return 0 }
    $hive = Join-Path $RutaPerfil 'NTUSER.DAT'
    return [int](Set-ConexionesEnHive -RutaHive $hive -Sid $Sid -Texto $texto)
}

function Write-ConexionesDeEspera {
    param(
        [string]$Ruta,
        $Unidades
    )
    $sid = Split-Path -Leaf $Ruta
    if (-not (Test-RutaEsperaPermitida -Ruta $Ruta -Sid $sid)) { return }
    $texto = Get-TextoDeConexiones -Unidades $Unidades
    if ([string]::IsNullOrEmpty($texto)) { return }
    $destino = Join-Path $Ruta 'Conexiones.txt'
    $completa = Get-RutaCompleta -Ruta $destino
    $raiz = Get-RutaCompleta -Ruta $Ruta
    if (-not $completa.StartsWith($raiz + '\', [StringComparison]::OrdinalIgnoreCase)) { return }
    if ((Split-Path -Leaf $completa) -ne 'Conexiones.txt') { return }
    $utf8 = New-Object System.Text.UTF8Encoding $true
    Clear-MarcaDeSoloLectura -Ruta $completa
    try {
        [IO.File]::WriteAllText($completa, $texto, $utf8)
    } catch {
        Enable-EscrituraDeEspera -Ruta $Ruta -Sid $sid
        Clear-MarcaDeSoloLectura -Ruta $completa
        if (Test-Path -LiteralPath $completa) {
            try { [IO.File]::Delete($completa) } catch { }
        }
        [IO.File]::WriteAllText($completa, $texto, $utf8)
    }
}

function Publish-EsperaPrimerIngreso {
    param(
        [string]$Sid,
        [string]$RutaPerfil,
        [string]$Dominio,
        [string]$Usuario,
        $Unidades,
        [switch]$SoloCarpeta
    )
    if (-not (Test-EsAdministrador)) { throw 'Hay que abrir el programa como administrador.' }
    if ($env:PROCESSOR_ARCHITEW6432) { throw 'Abre el programa con Iniciar.bat.' }
    $espera = Get-RutaCompleta -Ruta ('C:\ProgramData\MigracionPerfiles\Espera\' + $Sid)
    if (-not (Test-RutaEsperaPermitida -Ruta $espera -Sid $Sid)) { throw 'No se pudo guardar la copia de respaldo.' }
    $padre = Split-Path -Parent $espera
    $abuelo = Split-Path -Parent $padre
    foreach ($dir in @($abuelo, $padre)) {
        if (Test-HayReparseEnCadena -Ruta $dir) { throw 'No se pudo guardar la copia de respaldo.' }
        if (-not (Test-Path -LiteralPath $dir)) {
            New-Item -ItemType Directory -Path $dir | Out-Null
        }
    }
    if (-not (Test-Path -LiteralPath $espera)) {
        New-Item -ItemType Directory -Path $espera | Out-Null
    }
    Enable-EscrituraDeEspera -Ruta $espera -Sid $Sid
    if ($SoloCarpeta) {
        Protect-EsperaDelUsuario -Ruta $espera -Sid $Sid
        return
    }
    if (-not [string]::IsNullOrEmpty($RutaPerfil)) {
        [void](Copy-CarpetasAEspera -RutaPerfil $RutaPerfil -Sid $Sid -RutaEspera $espera)
    }
    $errorConex = ''
    try {
        Write-ConexionesDeEspera -Ruta $espera -Unidades $Unidades
    } catch {
        $errorConex = $_.Exception.Message
    }
    Protect-EsperaDelUsuario -Ruta $espera -Sid $Sid
    Copy-CompletadorLocal
    Register-ActiveSetupDePerfil -Sid $Sid
    Register-TareaPrimerIngreso -Sid $Sid -Dominio $Dominio -Usuario $Usuario
    if (-not [string]::IsNullOrEmpty($errorConex)) {
        throw 'La carpeta quedó en Usuarios. No se pudo guardar la lista de unidades. Al entrar se conectan con las que quedaron en el perfil.'
    }
}
