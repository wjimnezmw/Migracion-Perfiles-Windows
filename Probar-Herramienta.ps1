# Comprueba la herramienta. No migra personas reales.
param(
    [switch]$ProbarPerfilDeWindows
)

$ErrorActionPreference = 'Stop'
if ([Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') {
    $exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $lista = @('-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File', $MyInvocation.MyCommand.Path)
    if ($ProbarPerfilDeWindows) { $lista += '-ProbarPerfilDeWindows' }
    $proceso = Start-Process -FilePath $exe -ArgumentList $lista -Wait -PassThru
    exit $proceso.ExitCode
}

$script:RaizHerramienta = Split-Path -Parent $MyInvocation.MyCommand.Path
$script:VersionHerramienta = '1.0.8'
. (Join-Path $script:RaizHerramienta 'lib\Nativo.ps1')
. (Join-Path $script:RaizHerramienta 'lib\Seguridad.ps1')
. (Join-Path $script:RaizHerramienta 'lib\Paquete.ps1')
. (Join-Path $script:RaizHerramienta 'lib\Perfiles.ps1')
. (Join-Path $script:RaizHerramienta 'lib\Informe.ps1')
. (Join-Path $script:RaizHerramienta 'lib\PrimerIngreso.ps1')
. (Join-Path $script:RaizHerramienta 'lib\Copia.ps1')
. (Join-Path $script:RaizHerramienta 'lib\Ventana.ps1')

$script:Fallos = 0
$script:Ok = 0

function Assert-Cierto {
    param([bool]$Condicion, [string]$Mensaje)
    if ($Condicion) {
        $script:Ok++
        Write-Host ('OK  ' + $Mensaje)
    } else {
        $script:Fallos++
        Write-Host ('FALLO  ' + $Mensaje)
    }
}

function Assert-Falla {
    param([scriptblock]$Accion, [string]$Mensaje)
    $lanzo = $false
    try { & $Accion } catch { $lanzo = $true }
    Assert-Cierto -Condicion $lanzo -Mensaje $Mensaje
}

function Test-AcePermite {
    param([string]$Ruta, [string]$SidBuscado)
    $acl = Get-Acl -LiteralPath $Ruta
    foreach ($ace in @($acl.Access)) {
        if ([string]$ace.AccessControlType -ne 'Allow') { continue }
        $valor = ''
        try {
            if ($ace.IdentityReference -is [System.Security.Principal.SecurityIdentifier]) {
                $valor = [string]$ace.IdentityReference.Value
            } else {
                $valor = [string]$ace.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value
            }
        } catch { continue }
        if ($valor -eq $SidBuscado) { return $true }
    }
    return $false
}

Write-Host '--- Seguridad del código ---'
$patrones = @(
    'Invoke-Expression', '\biex\b', 'Invoke-WebRequest', 'Invoke-RestMethod', 'WebClient',
    'DownloadString', 'DownloadFile', 'Start-BitsTransfer', 'bitsadmin', 'System\.Net\.Http',
    'FromBase64String', 'Set-ExecutionPolicy', 'Remove-Item', 'Invoke-Command', 'Enter-PSSession',
    'Start-Job', 'cmd\.exe', 'net\.exe', 'reg\.exe', 'Add-Type\s+-Path'
)
$productos = New-Object System.Collections.ArrayList
foreach ($archivo in @(Get-ChildItem -LiteralPath $script:RaizHerramienta -Recurse)) {
    if ($archivo.PSIsContainer) { continue }
    $nombre = $archivo.Name.ToLowerInvariant()
    if ($nombre -eq 'probar-herramienta.ps1') { continue }
    if ($nombre -notmatch '\.(ps1|bat)$') { continue }
    [void]$productos.Add($archivo.FullName)
}
Assert-Cierto -Condicion ($productos.Count -ge 6) -Mensaje 'Hay archivos del programa para revisar'
foreach ($ruta in @($productos)) {
    $texto = [IO.File]::ReadAllText($ruta)
    foreach ($patron in $patrones) {
        if ($texto -match $patron) {
            Assert-Cierto -Condicion $false -Mensaje ('Patron no permitido en ' + (Split-Path -Leaf $ruta) + ': ' + $patron)
        }
    }
    $ensambles = [regex]::Matches($texto, 'Add-Type\s+-AssemblyName\s+([A-Za-z0-9\.]+)')
    foreach ($coincidencia in @($ensambles)) {
        $ensamble = $coincidencia.Groups[1].Value
        $permitido = ($ensamble -eq 'System.Windows.Forms' -or $ensamble -eq 'System.Drawing')
        Assert-Cierto -Condicion $permitido -Mensaje ('Ensamblado permitido: ' + $ensamble)
    }
}
Assert-Cierto -Condicion $true -Mensaje 'Revisión de patrones terminada'

Write-Host '--- Reglas de copia ---'
$vacio = Join-Path ([IO.Path]::GetTempPath()) ('vacio_' + [guid]::NewGuid().ToString('N') + '.txt')
[IO.File]::WriteAllText($vacio, '')
$hashVacio = Get-HashArchivo -Ruta $vacio
Assert-Cierto -Condicion ($hashVacio.Hash -eq 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855') -Mensaje 'La comprobación de un archivo vacío es estable'
[IO.File]::Delete($vacio)
Assert-Cierto -Condicion (-not (Test-RutaRelativaPermitida -Ruta 'Desktop/../../Windows/notepad.exe')) -Mensaje 'Rechaza una ruta que sale de la carpeta'
Assert-Cierto -Condicion (-not (Test-RutaRelativaPermitida -Ruta 'AppData/secreto.txt')) -Mensaje 'Rechaza carpetas que no son las seis permitidas'
Assert-Cierto -Condicion (Test-RutaRelativaPermitida -Ruta 'Documents/a&b.txt') -Mensaje 'Acepta un archivo dentro de Documentos'
Assert-Cierto -Condicion (Test-IconoDeEscritorio -RutaRelativa 'Desktop/Word.lnk') -Mensaje 'Un icono del escritorio se reconoce'
Assert-Cierto -Condicion (-not (Test-IconoDeEscritorio -RutaRelativa 'Documents/Word.lnk')) -Mensaje 'Un acceso dentro de Documentos no se trata como icono del escritorio'
Assert-Cierto -Condicion ((ConvertTo-TextoHtml -Texto '<script>') -eq '&lt;script&gt;') -Mensaje 'El informe no interpreta nombres como página'
Assert-Cierto -Condicion (Test-SidDeUsuario -Sid 'S-1-5-21-9-8-7-1001') -Mensaje 'Acepta una cuenta con forma válida'
Assert-Cierto -Condicion (-not (Test-SidDeUsuario -Sid 'S-1-5-21-1')) -Mensaje 'Rechaza una cuenta incompleta'
Assert-Cierto -Condicion (-not (Test-SidDeUsuario -Sid '..\..\Windows')) -Mensaje 'Rechaza una cuenta que es una ruta'
Assert-Cierto -Condicion (-not (Test-SidDeUsuario -Sid 'S-1-5-21-1-2-3-4;calc')) -Mensaje 'Rechaza una cuenta con un comando añadido'
Assert-Falla -Accion { Invoke-AsegurarHiveUsuario -RutaHive 'C:\Users\Default\NTUSER.DAT' -Sid 'S-1-5-21-9-8-7-1001' } -Mensaje 'No modifica el perfil plantilla de Windows'
Assert-Falla -Accion { Invoke-AsegurarHiveUsuario -RutaHive 'C:\Windows\System32\config\SYSTEM' -Sid 'S-1-5-21-9-8-7-1001' } -Mensaje 'No abre el registro interno de Windows'
Assert-Falla -Accion { Invoke-AsegurarHiveUsuario -RutaHive 'C:\Users\alguien\NTUSER.DAT' -Sid '..\..\Windows' } -Mensaje 'No aplica permisos a una cuenta que es una ruta'

$base = $null
$candidatas = @(
    (Join-Path ([IO.Path]::GetTempPath()) ('MigracionPerfilesPrueba_' + [guid]::NewGuid().ToString('N'))),
    ('C:\MigracionPerfilesPrueba_' + [guid]::NewGuid().ToString('N'))
)
foreach ($candidata in $candidatas) {
    try {
        New-Item -ItemType Directory -Path $candidata | Out-Null
        $paquetePrueba = Join-Path $candidata 'Paquete'
        $perfilPrueba = Join-Path (Join-Path $candidata 'Users') 'operador01'
        New-Item -ItemType Directory -Path $paquetePrueba | Out-Null
        New-Item -ItemType Directory -Path $perfilPrueba | Out-Null
        if ((Test-RutaPaquete -Ruta $paquetePrueba) -and (Test-RutaPerfilOrigen -Ruta $perfilPrueba)) {
            $base = $candidata
            break
        }
    } catch { }
    if (Test-Path -LiteralPath $candidata) {
        Remove-Item -LiteralPath $candidata -Recurse -Force -ErrorAction SilentlyContinue
    }
}
Assert-Cierto -Condicion (-not [string]::IsNullOrEmpty($base)) -Mensaje 'Hay una carpeta local para probar la copia de verdad'

if ($base) {
    try {
        $perfil = Join-Path (Join-Path $base 'Users') 'operador01'
        $desktop = Join-Path $perfil 'Desktop'
        $documents = Join-Path $perfil 'Documents'
        New-Item -ItemType Directory -Path $desktop | Out-Null
        New-Item -ItemType Directory -Path $documents | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $documents 'Trabajo') | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $perfil 'AppData') | Out-Null
        $utf8 = New-Object System.Text.UTF8Encoding $false
        $nombreRaro = 'informe_' + [char]0x00E1 + '.txt'
        [IO.File]::WriteAllText((Join-Path $desktop 'nota.txt'), 'en el escritorio', $utf8)
        [IO.File]::WriteAllText((Join-Path $desktop 'desktop.ini'), '[.ShellClassInfo]', $utf8)
        [IO.File]::WriteAllText((Join-Path $documents 'carta.txt'), 'documento', $utf8)
        [IO.File]::WriteAllText((Join-Path $documents 'leeme.txt'), 'texto', $utf8)
        $nombreLargo = 'informe_' + ('n' * 80) + '.txt'
        [IO.File]::WriteAllText((Join-Path $documents $nombreLargo), 'largo', $utf8)
        New-Item -ItemType Directory -Path (Join-Path $perfil 'Documentos') | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $perfil 'Imagenes') | Out-Null
        [IO.File]::WriteAllText((Join-Path (Join-Path $perfil 'Documentos') 'extra.txt'), 'extra', $utf8)
        [IO.File]::WriteAllText((Join-Path (Join-Path $perfil 'Imagenes') 'paisaje.txt'), 'imagen', $utf8)
        [IO.File]::WriteAllText((Join-Path $documents 'a&b.txt'), 'documento', $utf8)
        [IO.File]::WriteAllText((Join-Path (Join-Path $documents 'Trabajo') $nombreRaro), 'con acento', $utf8)
        [IO.File]::WriteAllText((Join-Path (Join-Path $perfil 'AppData') 'secreto-appdata.txt'), 'no-copiar', $utf8)
        $fuera = Join-Path $base 'fuera'
        New-Item -ItemType Directory -Path $fuera | Out-Null
        [IO.File]::WriteAllText((Join-Path $fuera 'secreto-union.txt'), 'no-copiar-union', $utf8)
        $enlace = Join-Path $desktop 'puente'
        & cmd.exe /c ('mklink /J "' + $enlace + '" "' + $fuera + '"') | Out-Null
        $hayUnion = Test-Path -LiteralPath $enlace

        $perfilObjeto = @{
            Usuario = 'operador01'
            Dominio = 'EMPRESA'
            Sid = 'S-1-5-21-9-8-7-1001'
            Ruta = $perfil
            EsDominio = $true
        }
        $salida = Join-Path $base 'Salida'
        New-Item -ItemType Directory -Path $salida | Out-Null
        $exportado = $false
        $rutaPaquete = ''
        if (Test-EsAdministrador) {
            $resultado = Export-Paquete -RutaSalida $salida -Perfiles @($perfilObjeto)
            $exportado = $true
            $rutaPaquete = $resultado.Ruta
        } else {
            $rev = Get-ArchivosDePerfil -RutaPerfil $perfil
            $carpetaUsuario = Join-Path (Join-Path $salida 'PC') 'operador01'
            New-Item -ItemType Directory -Path $carpetaUsuario | Out-Null
            $buenos = New-Object System.Collections.ArrayList
            foreach ($archivo in @($rev.Archivos)) {
                $origen = [string]$archivo.Origen
                if ([string]::IsNullOrEmpty($origen) -or -not (Test-RutaDeDatosUsuario -RutaPerfil $perfil -Ruta $origen)) {
                    $origen = Join-RutaRelativa -Raiz $perfil -Relativa $archivo.Ruta
                }
                $destino = Join-RutaRelativa -Raiz $carpetaUsuario -Relativa $archivo.Ruta
                $copia = Copy-ArchivoVerificado -Origen $origen -Destino $destino -HashEsperado '' -BytesEsperados ([int64]-1) -AsegurarLecturaAdmin
                if ($copia.Estado -eq 'copiado') {
                    [void]$buenos.Add(@{ Ruta = $archivo.Ruta; Sha256 = $copia.Hash; Bytes = $copia.Bytes })
                }
            }
            $usuarioXml = @{
                Usuario = 'operador01'
                Dominio = 'EMPRESA'
                Sid = 'S-1-5-21-9-8-7-1001'
                Carpeta = 'operador01'
                Carpetas = $rev.Carpetas
                Avisos = $rev.Avisos
                Archivos = $buenos
            }
            $rutaPaquete = Join-Path $salida 'PC'
            Write-DatosMigracion -RutaArchivo (Join-Path $rutaPaquete 'DatosMigracion.xml') -Equipo 'PC-PLANTA' -Sistema 'Windows' -Fecha '2026-11-26T12:00:00' -Usuarios @($usuarioXml)
            $exportado = $true
        }
        Assert-Cierto -Condicion $exportado -Mensaje 'La copia de carpetas se ejecutó'
        Assert-Cierto -Condicion (Test-Path -LiteralPath (Join-Path $desktop 'nota.txt')) -Mensaje 'El archivo original del escritorio sigue en su sitio'
        $datos = Read-DatosMigracion -RutaXml (Join-Path $rutaPaquete 'DatosMigracion.xml')
        $rutas = New-Object System.Collections.ArrayList
        foreach ($usuario in @($datos.Usuarios)) {
            foreach ($archivo in @($usuario.Archivos)) { [void]$rutas.Add([string]$archivo.Ruta) }
        }
        $tieneNota = $false
        $tieneRaro = $false
        $tieneSecreto = $false
        $tieneIni = $false
        $tieneIcono = $false
        $tieneCarta = $false
        $tieneTexto = $false
        $tieneLargo = $false
        $tieneExtra = $false
        $tienePaisaje = $false
        foreach ($rel in @($rutas)) {
            if ($rel -eq 'Desktop/nota.txt') { $tieneNota = $true }
            if ($rel -eq 'Documents/carta.txt') { $tieneCarta = $true }
            if ($rel -eq 'Documents/leeme.txt') { $tieneTexto = $true }
            if ($rel -eq ('Documents/' + $nombreLargo)) { $tieneLargo = $true }
            if ($rel -eq 'Documents/extra.txt') { $tieneExtra = $true }
            if ($rel -eq 'Pictures/paisaje.txt') { $tienePaisaje = $true }
            if ($rel -like 'Documents/Trabajo/*') { $tieneRaro = $true }
            if ($rel -like '*secreto*') { $tieneSecreto = $true }
            if ($rel -like '*puente*') { $tieneSecreto = $true }
            if ($rel -like '*desktop.ini') { $tieneIni = $true }
            if ($rel -like '*.lnk' -or $rel -like '*.url' -or $rel -like '*.ico') { $tieneIcono = $true }
        }
        Assert-Cierto -Condicion $tieneNota -Mensaje 'El escritorio quedó en la copia'
        Assert-Cierto -Condicion $tieneCarta -Mensaje 'Los documentos quedan en la copia'
        Assert-Cierto -Condicion $tieneTexto -Mensaje 'Los archivos de texto quedan en la copia'
        Assert-Cierto -Condicion $tieneLargo -Mensaje 'Un archivo con nombre largo queda en la copia'
        Assert-Cierto -Condicion $tieneExtra -Mensaje 'Lo guardado en Documentos también queda en la copia'
        Assert-Cierto -Condicion $tienePaisaje -Mensaje 'Lo guardado en Imagenes queda en la copia'
        Assert-Cierto -Condicion (-not $tieneIni) -Mensaje 'No se copia la configuración del Explorador'
        Assert-Cierto -Condicion (-not $tieneIcono) -Mensaje 'No se copian los iconos del escritorio'
        Assert-Cierto -Condicion $tieneRaro -Mensaje 'Un archivo dentro de una subcarpeta quedó en la copia'
        Assert-Cierto -Condicion (-not $tieneSecreto) -Mensaje 'No se copió AppData ni el acceso a otra carpeta'
        if ($hayUnion) {
            Assert-Cierto -Condicion (-not (Test-Path -LiteralPath (Join-Path $rutaPaquete 'operador01\Desktop\puente\secreto-union.txt'))) -Mensaje 'El contenido detrás del acceso no se copió'
        } else {
            Assert-Cierto -Condicion $false -Mensaje 'No se pudo preparar el acceso de prueba'
        }
        $notaCopia = Join-RutaRelativa -Raiz (Join-Path $rutaPaquete 'operador01') -Relativa 'Desktop/nota.txt'
        $textoCopiado = [IO.File]::ReadAllText($notaCopia)
        Assert-Cierto -Condicion ($textoCopiado -eq 'en el escritorio') -Mensaje 'El contenido copiado es el mismo'
        $permisoCopia = Grant-PermisoDeCopia -Ruta $notaCopia
        Assert-Cierto -Condicion $permisoCopia -Mensaje 'La copia acepta el permiso de lectura del administrador'
        Assert-Cierto -Condicion (Test-AcePermite -Ruta $notaCopia -SidBuscado 'S-1-5-32-544') -Mensaje 'La copia la puede leer el grupo Administradores'
        $sidActual = [string]([Security.Principal.WindowsIdentity]::GetCurrent().User.Value)
        Assert-Cierto -Condicion (Test-AcePermite -Ruta $notaCopia -SidBuscado $sidActual) -Mensaje 'La copia la puede leer quien la está haciendo'
        $incluyeMcvadmin = $false
        $sidMcvadmin = ''
        foreach ($sidCopia in @(Get-SidsLecturaDeCopia)) {
            try {
                $cuentaCopia = (New-Object System.Security.Principal.SecurityIdentifier([string]$sidCopia)).Translate([System.Security.Principal.NTAccount]).Value
                if ($cuentaCopia -match '(?i)(^|\\)mcvadmin$') { $incluyeMcvadmin = $true; $sidMcvadmin = [string]$sidCopia }
            } catch { }
        }
        if ($incluyeMcvadmin) {
            Assert-Cierto -Condicion (Test-AcePermite -Ruta $notaCopia -SidBuscado $sidMcvadmin) -Mensaje 'La copia incluye el permiso de mcvadmin'
        } else {
            Assert-Cierto -Condicion $true -Mensaje 'En este equipo no existe la cuenta mcvadmin y la copia no depende de ella'
        }
        Assert-Cierto -Condicion (-not (Grant-PermisoDeCopia -Ruta 'C:\Windows')) -Mensaje 'No cambia los permisos de Windows'
        $restringido = Join-Path $base 'restringido.txt'
        [IO.File]::WriteAllText($restringido, 'solo-dueno', $utf8)
        $aclRestrictiva = Get-Acl -LiteralPath $restringido
        $aclRestrictiva.SetAccessRuleProtection($true, $false)
        foreach ($reglaVieja in @($aclRestrictiva.Access)) { [void]$aclRestrictiva.RemoveAccessRule($reglaVieja) }
        $soloActual = New-Object System.Security.AccessControl.FileSystemAccessRule(([Security.Principal.WindowsIdentity]::GetCurrent().User), 'FullControl', 'Allow')
        $aclRestrictiva.AddAccessRule($soloActual)
        Set-Acl -LiteralPath $restringido -AclObject $aclRestrictiva
        Assert-Cierto -Condicion (Grant-PermisoDeCopia -Ruta $restringido) -Mensaje 'Una ACL solo del dueño se puede reemplazar en la copia'
        Assert-Cierto -Condicion (Test-AcePermite -Ruta $restringido -SidBuscado 'S-1-5-32-544') -Mensaje 'Después del reemplazo, Administradores puede leer'
        Assert-Cierto -Condicion (([IO.File]::ReadAllText($restringido)) -eq 'solo-dueno') -Mensaje 'El archivo sigue legible después de ajustar el permiso'

        $destinoPerfil = Join-Path (Join-Path (Join-Path $base 'destino') 'Users') 'operador01'
        New-Item -ItemType Directory -Path $destinoPerfil | Out-Null
        $usuarioLeido = $datos.Usuarios[0]
        $primera = Copy-ArchivosAlPerfil -RutaPaqueteUsuario (Join-Path $rutaPaquete 'operador01') -RutaPerfil $destinoPerfil -Archivos $usuarioLeido.Archivos -Carpetas $usuarioLeido.Carpetas -TotalBytes 100 -HechoInicial 0
        $notaDestino = Join-Path $destinoPerfil 'Desktop\nota.txt'
        Assert-Cierto -Condicion (([IO.File]::ReadAllText($notaDestino)) -eq 'en el escritorio') -Mensaje 'Al preparar el perfil, el escritorio llega igual'
        $listaMixta = New-Object System.Collections.ArrayList
        foreach ($archivoLista in @($usuarioLeido.Archivos)) {
            if ([string]$archivoLista.Ruta -eq 'Desktop/nota.txt') { [void]$listaMixta.Add($archivoLista) }
        }
        [void]$listaMixta.Add(@{ Ruta = 'Desktop/no-existe-pendiente.txt'; Sha256 = '0'; Bytes = 1 })
        $perfilMixto = Join-Path (Join-Path (Join-Path $base 'destino') 'Users') 'mixto'
        New-Item -ItemType Directory -Path $perfilMixto | Out-Null
        $mixto = $null
        $lanzoMixto = $false
        try {
            $mixto = Copy-ArchivosAlPerfil -RutaPaqueteUsuario (Join-Path $rutaPaquete 'operador01') -RutaPerfil $perfilMixto -Archivos $listaMixta -Carpetas @('Desktop') -TotalBytes 100 -HechoInicial 0
        } catch { $lanzoMixto = $true }
        Assert-Cierto -Condicion (-not $lanzoMixto) -Mensaje 'Un archivo con acceso denegado o ausente no detiene a la persona'
        Assert-Cierto -Condicion ($mixto -and [int]$mixto.Copiados -ge 1 -and [int]$mixto.Problemas -ge 1) -Mensaje 'El archivo pendiente se anota y el resto sí se copia'
        $listaConIni = New-Object System.Collections.ArrayList
        foreach ($archivoLista in @($usuarioLeido.Archivos)) { [void]$listaConIni.Add($archivoLista) }
        [void]$listaConIni.Add(@{ Ruta = 'Desktop/desktop.ini'; Sha256 = '0'; Bytes = 1 })
        [void]$listaConIni.Add(@{ Ruta = 'Desktop/programa.lnk'; Sha256 = '0'; Bytes = 1 })
        [IO.File]::WriteAllText((Join-Path (Join-Path (Join-Path $rutaPaquete 'operador01') 'Desktop') 'desktop.ini'), '[.ShellClassInfo]', $utf8)
        $conIni = Copy-ArchivosAlPerfil -RutaPaqueteUsuario (Join-Path $rutaPaquete 'operador01') -RutaPerfil $destinoPerfil -Archivos $listaConIni -Carpetas $usuarioLeido.Carpetas -TotalBytes 100 -HechoInicial 0
        Assert-Cierto -Condicion (-not (Test-Path -LiteralPath (Join-Path $destinoPerfil 'Desktop\desktop.ini'))) -Mensaje 'Una copia antigua tampoco trae la configuración del Explorador'
        Assert-Cierto -Condicion (-not (Test-Path -LiteralPath (Join-Path $destinoPerfil 'Desktop\programa.lnk'))) -Mensaje 'Una copia antigua tampoco trae los iconos del escritorio'
        Assert-Cierto -Condicion ($conIni.Problemas -eq 0) -Mensaje 'Omitir esa configuración no cuenta como fallo'
        $sidPrueba = 'S-1-5-21-9-8-7-1001'
        $esperaPrueba = Join-Path $base ('Espera\' + $sidPrueba)
        $nombreLibre = Resolve-CarpetaPerfilLibre -Directorio (Join-Path $base 'Users') -Usuario 'cuenta02' -Dominio 'EMPRESA' -Sid 'S-1-5-21-9-8-7-1002'
        Assert-Cierto -Condicion ((Split-Path -Leaf $nombreLibre) -eq 'cuenta02') -Mensaje 'Elige un nombre libre dentro de Usuarios'
        Assert-Cierto -Condicion (-not (Test-Path -LiteralPath $nombreLibre)) -Mensaje 'Elegir el nombre no crea la carpeta todavía'
        $nEspera = Copy-CarpetasAEspera -RutaPerfil $destinoPerfil -Sid $sidPrueba -RutaEspera $esperaPrueba
        $notaEspera = Join-Path $esperaPrueba 'Desktop\nota.txt'
        Assert-Cierto -Condicion ($nEspera -ge 1) -Mensaje 'La copia de respaldo guardó archivos'
        Assert-Cierto -Condicion (([IO.File]::ReadAllText($notaEspera)) -eq 'en el escritorio') -Mensaje 'La copia de respaldo tiene el mismo escritorio'
        Assert-Cierto -Condicion (Test-RutaEsperaPermitida -Ruta $esperaPrueba -Sid $sidPrueba) -Mensaje 'La copia de respaldo está en su lugar'
        Assert-Cierto -Condicion (-not (Test-RutaEsperaPermitida -Ruta (Join-Path $base ('no\Espera\' + $sidPrueba)) -Sid $sidPrueba)) -Mensaje 'No acepta una copia de respaldo fuera de su lugar'
        Assert-Falla -Accion { Copy-CarpetasAEspera -RutaPerfil $destinoPerfil -Sid $sidPrueba -RutaEspera (Join-Path $base 'fuera') } -Mensaje 'No guarda la copia de respaldo en una carpeta cualquiera'
        Assert-Falla -Accion { Copy-CarpetasAEspera -RutaPerfil $destinoPerfil -Sid '..\..\Windows' -RutaEspera $esperaPrueba } -Mensaje 'No guarda la copia de respaldo para una cuenta inválida'
        $enlace = Join-Path $base 'enlace-nota.txt'
        $pudoEnlace = $false
        if ([IO.Path]::GetPathRoot($notaDestino) -eq [IO.Path]::GetPathRoot($enlace)) {
            $pudoEnlace = Invoke-EnlaceDuro -Nuevo $enlace -Existente $notaDestino
        }
        if ($pudoEnlace) {
            [IO.File]::Delete($notaDestino)
            Assert-Cierto -Condicion (([IO.File]::ReadAllText($enlace)) -eq 'en el escritorio') -Mensaje 'Si se borra el archivo del perfil, la otra copia del mismo disco sigue'
            [IO.File]::WriteAllText($notaDestino, 'en el escritorio', $utf8)
            [IO.File]::Delete($enlace)
        } else {
            Assert-Cierto -Condicion (Test-Path -LiteralPath $notaEspera) -Mensaje 'Si no se puede enlazar, la copia de respaldo sigue en su sitio'
        }
        [IO.File]::WriteAllText($notaDestino, 'cambio posterior', $utf8)
        $segunda = Copy-ArchivosAlPerfil -RutaPaqueteUsuario (Join-Path $rutaPaquete 'operador01') -RutaPerfil $destinoPerfil -Archivos $usuarioLeido.Archivos -Carpetas $usuarioLeido.Carpetas -TotalBytes 100 -HechoInicial 0
        Assert-Cierto -Condicion (([IO.File]::ReadAllText($notaDestino)) -eq 'cambio posterior') -Mensaje 'Si el archivo ya existía distinto, no se reemplaza'
        Assert-Cierto -Condicion ($segunda.Distintos -ge 1) -Mensaje 'Ese archivo queda avisado como no reemplazado'

        $archivoPaquete = Join-RutaRelativa -Raiz (Join-Path $rutaPaquete 'operador01') -Relativa 'Desktop/nota.txt'
        [IO.File]::WriteAllText($archivoPaquete, 'alterado', $utf8)
        $perfilTamperado = Join-Path (Join-Path (Join-Path $base 'destino') 'Users') 'otro'
        New-Item -ItemType Directory -Path $perfilTamperado | Out-Null
        $tanteo = Copy-ArchivosAlPerfil -RutaPaqueteUsuario (Join-Path $rutaPaquete 'operador01') -RutaPerfil $perfilTamperado -Archivos $usuarioLeido.Archivos -Carpetas $usuarioLeido.Carpetas -TotalBytes 100 -HechoInicial 0
        Assert-Cierto -Condicion (-not (Test-Path -LiteralPath (Join-Path $perfilTamperado 'Desktop\nota.txt'))) -Mensaje 'Un archivo alterado no entra al perfil'
        Assert-Cierto -Condicion ($tanteo.Problemas -ge 1) -Mensaje 'La alteración queda registrada como problema'
        Assert-Cierto -Condicion ($primera.Problemas -eq 0) -Mensaje 'La primera preparación no tuvo problemas'

        $malo = Join-Path $base 'malo.xml'
        $xmlMalo = @'
<?xml version="1.0" encoding="utf-8"?>
<migracion formato="1">
  <equipo nombre="PC" sistema="Windows" fecha="2026-01-01T00:00:00"/>
  <usuario cuenta="operador01" dominio="EMPRESA" sid="S-1-5-21-1-2-3-1001" carpeta="operador01">
    <archivo ruta="Desktop/../../Windows/notepad.exe" sha256="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" bytes="1"/>
  </usuario>
</migracion>
'@
        [IO.File]::WriteAllText($malo, $xmlMalo, $utf8)
        Assert-Falla -Accion { Read-DatosMigracion -RutaXml $malo } -Mensaje 'Un archivo de control que pide salir de las carpetas es rechazado'
        $xmlTipo = $xmlMalo.Replace('Desktop/../../Windows/notepad.exe', 'AppData/secreto.txt')
        $malo2 = Join-Path $base 'malo2.xml'
        [IO.File]::WriteAllText($malo2, $xmlTipo, $utf8)
        Assert-Falla -Accion { Read-DatosMigracion -RutaXml $malo2 } -Mensaje 'Un archivo de control que pide AppData es rechazado'
        $malo3 = Join-Path $base 'malo3.xml'
        [IO.File]::WriteAllText($malo3, ('<!DOCTYPE foo [<!ENTITY x "y">]>' + $xmlMalo), $utf8)
        Assert-Falla -Accion { Read-DatosMigracion -RutaXml $malo3 } -Mensaje 'Un archivo de control con instrucciones embebidas es rechazado'
    } catch {
        Assert-Cierto -Condicion $false -Mensaje ('Error inesperado en la copia: ' + $_.Exception.Message)
    } finally {
        if ($base -and (Test-Path -LiteralPath $base) -and ($base -like '*MigracionPerfilesPrueba*')) {
            Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Write-Host '--- Este equipo ---'
$inv = Get-PerfilesEquipo
$incluyeSistema = $false
foreach ($perfil in @($inv.Usuarios)) {
    $hoja = (Split-Path -Leaf $perfil.Ruta).ToLowerInvariant()
    if ($hoja -eq 'public' -or $hoja -eq 'default' -or $hoja -eq 'systemprofile') { $incluyeSistema = $true }
    Assert-Cierto -Condicion (Test-RutaPerfilOrigen -Ruta $perfil.Ruta) -Mensaje ('Perfil en carpeta normal: ' + $perfil.Usuario)
}
Assert-Cierto -Condicion (-not $incluyeSistema) -Mensaje 'La lista no incluye las cuentas internas de Windows'
$alguno = $null
foreach ($perfil in @($inv.Usuarios)) {
    if (-not [string]::IsNullOrEmpty([string]$perfil.Ruta)) { $alguno = $perfil; break }
}
if ($alguno) {
    $propuesta = ''
    $lanzoPropuesta = $false
    try {
        $propuesta = Resolve-CarpetaPerfilLibre -Directorio (Split-Path -Parent $alguno.Ruta) -Usuario $alguno.Usuario -Dominio 'OTRODOM' -Sid 'S-1-5-21-9-8-7-1001'
    } catch {
        $lanzoPropuesta = $true
    }
    $noEsAjena = $lanzoPropuesta -or ([string]$propuesta -ne [string]$alguno.Ruta)
    Assert-Cierto -Condicion $noEsAjena -Mensaje 'No reutiliza la carpeta de otra persona'
    if (-not $lanzoPropuesta -and -not [string]::IsNullOrEmpty([string]$propuesta)) {
        Assert-Cierto -Condicion (-not (Test-Path -LiteralPath $propuesta)) -Mensaje 'Elegir otro nombre no crea una carpeta en Usuarios'
    }
} else {
    Assert-Cierto -Condicion $false -Mensaje 'No reutiliza la carpeta de otra persona'
}
$union = Get-UnionDelEquipo
Assert-Cierto -Condicion ($union.Estado -ge 2) -Mensaje 'Se puede leer si el equipo está en un dominio o en un grupo de trabajo'

Write-Host '--- Primer ingreso ---'
$completador = Join-Path $script:RaizHerramienta 'Completar-PrimerIngreso.ps1'
$exePs = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$procAjeno = Start-Process -FilePath $exePs -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $completador, '-Sid', 'S-1-5-21-9-8-7-1001') -Wait -PassThru -WindowStyle Hidden
Assert-Cierto -Condicion ($procAjeno.ExitCode -eq 0) -Mensaje 'No coloca archivos de una cuenta que no es la que entró'
$procMalo = Start-Process -FilePath $exePs -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $completador, '-Sid', 'S-1-5-21-1') -Wait -PassThru -WindowStyle Hidden
Assert-Cierto -Condicion ($procMalo.ExitCode -eq 1) -Mensaje 'Una cuenta incompleta no sigue'
$procRuta = Start-Process -FilePath $exePs -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $completador, '-Sid', '..\..\Windows') -Wait -PassThru -WindowStyle Hidden
Assert-Cierto -Condicion ($procRuta.ExitCode -eq 1) -Mensaje 'Una ruta disfrazada de cuenta no sigue'
$procDoble = Start-Process -FilePath $exePs -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $completador, '-Sid', 'S-1-5-21-9-8-7-1001', '-Sid', 'S-1-5-21-9-8-7-1001') -Wait -PassThru -WindowStyle Hidden
Assert-Cierto -Condicion ($procDoble.ExitCode -eq 0) -Mensaje 'Si Sid viene repetido, no se aborta el primer ingreso'
$lineaSid = Get-ArgumentosCompletar -Sid 'S-1-5-21-9-8-7-1001'
$vecesSid = [regex]::Matches($lineaSid, '(?i)(?:^|\s)-Sid(?:\s|$)').Count
Assert-Cierto -Condicion ($vecesSid -eq 1) -Mensaje 'La tarea y el primer ingreso llevan Sid una sola vez'

Write-Host '--- Ventana ---'
$form = $null
try {
    $form = New-FormularioPrincipal
    Assert-Cierto -Condicion ($form.Text -eq 'Migración de perfiles') -Mensaje 'La ventana tiene el título del programa'
    Assert-Cierto -Condicion ($script:ui.Accion.Text -eq 'Copiar carpetas') -Mensaje 'El botón principal copia carpetas'
    Assert-Cierto -Condicion ($script:ui.Lista.CheckBoxes) -Mensaje 'La lista permite elegir personas'
    $form.Show()
    $form.Refresh()
    $anchoAntes = $script:ui.Lista.Width
    $form.Width = $form.Width + 40
    [System.Windows.Forms.Application]::DoEvents()
    Assert-Cierto -Condicion ($script:ui.Lista.Width -ge $anchoAntes) -Mensaje 'Al cambiar el tamaño de la ventana, la lista sigue en su sitio'
    $form.Close()
} catch {
    Assert-Cierto -Condicion $false -Mensaje ('La ventana no pudo abrirse: ' + $_.Exception.Message)
} finally {
    if ($form) { $form.Dispose() }
}

if ($ProbarPerfilDeWindows) {
    Write-Host '--- Perfil real de Windows ---'
        if (-not (Test-EsAdministrador)) {
        Write-Host 'Se omite el perfil real: esta sesión no es administrador.'
    } else {
        $nombre = 'pmprueba' + (Get-Random -Minimum 10000 -Maximum 99999)
        $sidReal = ''
        $carpetaReal = ''
        try {
            $clave = 'A' + [guid]::NewGuid().ToString('N') + 'a1!'
            $computer = [ADSI]('WinNT://' + $env:COMPUTERNAME + ',computer')
            $nuevo = $computer.Create('user', $nombre)
            $nuevo.SetPassword($clave)
            $nuevo.SetInfo()
            $cuentaNt = New-Object System.Security.Principal.NTAccount($env:COMPUTERNAME, $nombre)
            $sidReal = $cuentaNt.Translate([System.Security.Principal.SecurityIdentifier]).Value
            $carpetaReal = 'C:\MigracionPerfilesPruebaReal_' + $nombre
            $usuarioCarpeta = Join-Path $carpetaReal $nombre
            $escritorioReal = Join-Path $usuarioCarpeta 'Desktop'
            New-Item -ItemType Directory -Path $escritorioReal | Out-Null
            $utf8b = New-Object System.Text.UTF8Encoding $false
            [IO.File]::WriteAllText((Join-Path $escritorioReal 'hola.txt'), 'hola-prueba', $utf8b)
            $hash = Get-HashArchivo -Ruta (Join-Path $escritorioReal 'hola.txt')
            $usuarioReal = @{
                Usuario = $nombre
                Dominio = $env:COMPUTERNAME
                Sid = $sidReal
                Carpeta = $nombre
                Carpetas = @('Desktop')
                Avisos = @()
                Archivos = @(@{ Ruta = 'Desktop/hola.txt'; Sha256 = $hash.Hash; Bytes = $hash.Bytes })
            }
            Write-DatosMigracion -RutaArchivo (Join-Path $carpetaReal 'DatosMigracion.xml') -Equipo 'EQUIPO-ORIGEN' -Sistema 'Windows' -Fecha '2026-11-26T12:00:00' -Usuarios @($usuarioReal)
            $importado = Import-Paquete -RutaPaquete $carpetaReal -Sids @($sidReal)
            $rutaReal = Get-RutaPerfilRegistrada -Sid $sidReal
            Assert-Cierto -Condicion (-not [string]::IsNullOrEmpty($rutaReal)) -Mensaje 'La carpeta de la persona quedó en Usuarios'
            $notaEnPerfil = Join-Path $rutaReal 'Desktop\hola.txt'
            Assert-Cierto -Condicion (Test-Path -LiteralPath $notaEnPerfil) -Mensaje 'El archivo quedó en la carpeta de la persona'
            Assert-Cierto -Condicion (([IO.File]::ReadAllText($notaEnPerfil)) -eq 'hola-prueba') -Mensaje 'El archivo de la persona es el que se copió'
            $esperaReal = Join-Path (Join-Path 'C:\ProgramData\MigracionPerfiles\Espera' $sidReal) 'Desktop\hola.txt'
            Assert-Cierto -Condicion (Test-Path -LiteralPath $esperaReal) -Mensaje 'Quedó una copia de respaldo por si al entrar falta algo'
            Assert-Cierto -Condicion (([IO.File]::ReadAllText($esperaReal)) -eq 'hola-prueba') -Mensaje 'La copia de respaldo es el archivo que se copió'
            Assert-Cierto -Condicion (-not (Test-Path -LiteralPath (Join-Path (Split-Path -Parent $esperaReal) 'desktop.ini'))) -Mensaje 'La espera no trae configuración del Explorador'
            $acl = Get-Acl -LiteralPath $esperaReal
            $dueño = [string]$acl.Owner
            $tienePermiso = $false
            foreach ($ace in @($acl.Access)) {
                if ([string]$ace.IdentityReference.Value -like ('*' + $nombre)) { $tienePermiso = $true }
            }
            Assert-Cierto -Condicion ($tienePermiso -or ($dueño -like ('*' + $nombre))) -Mensaje 'La persona puede leer su archivo al entrar'
            Assert-Cierto -Condicion (-not $importado.Cancelado) -Mensaje 'La preparación del perfil terminó'
        } catch {
            Assert-Cierto -Condicion $false -Mensaje ('Perfil real: ' + $_.Exception.Message)
        } finally {
            if (-not [string]::IsNullOrEmpty($carpetaReal) -and $carpetaReal.StartsWith('C:\MigracionPerfilesPruebaReal_') -and (Test-Path -LiteralPath $carpetaReal)) {
                Remove-Item -LiteralPath $carpetaReal -Recurse -Force -ErrorAction SilentlyContinue
            }
            if (-not [string]::IsNullOrEmpty($sidReal)) {
                try { Unregister-EsperaPrimerIngreso -Sid $sidReal } catch { }
                $notaRegistro = Join-Path 'C:\ProgramData\MigracionPerfiles\Registro' ($sidReal + '.txt')
                if (Test-Path -LiteralPath $notaRegistro) {
                    Remove-Item -LiteralPath $notaRegistro -Force -ErrorAction SilentlyContinue
                }
                try {
                    $computerFin = [ADSI]('WinNT://' + $env:COMPUTERNAME + ',computer')
                    $computerFin.Delete('user', $nombre)
                } catch { }
                $rutaBorrar = Get-RutaPerfilRegistrada -Sid $sidReal
                if (-not [string]::IsNullOrEmpty($rutaBorrar)) {
                    $hojaBorrar = Split-Path -Leaf $rutaBorrar
                    $padreBorrar = Split-Path -Leaf (Split-Path -Parent $rutaBorrar)
                    if ($padreBorrar -eq 'Users' -and $hojaBorrar -like 'pmprueba*') {
                        Remove-Item -LiteralPath $rutaBorrar -Recurse -Force -ErrorAction SilentlyContinue
                    }
                }
                $claveReg = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\' + $sidReal
                if (Test-Path -LiteralPath $claveReg) {
                    $imagen = Get-RutaPerfilRegistrada -Sid $sidReal
                    if ([string]::IsNullOrEmpty($imagen) -or ((Split-Path -Leaf $imagen) -like 'pmprueba*')) {
                        Remove-Item -LiteralPath $claveReg -ErrorAction SilentlyContinue
                    }
                }
            }
        }
    }
}

Write-Host ''
Write-Host ('Resultado: ' + $script:Ok + ' correctas, ' + $script:Fallos + ' fallos')
if ($script:Fallos -gt 0) { exit 1 }
exit 0
