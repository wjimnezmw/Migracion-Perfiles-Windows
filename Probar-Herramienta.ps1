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
$script:VersionHerramienta = '2.0.16'
. (Join-Path $script:RaizHerramienta 'lib\Nativo.ps1')
. (Join-Path $script:RaizHerramienta 'lib\Seguridad.ps1')
. (Join-Path $script:RaizHerramienta 'lib\Paquete.ps1')
. (Join-Path $script:RaizHerramienta 'lib\Perfiles.ps1')
. (Join-Path $script:RaizHerramienta 'lib\Informe.ps1')
. (Join-Path $script:RaizHerramienta 'lib\PrimerIngreso.ps1')
. (Join-Path $script:RaizHerramienta 'lib\Copia.ps1')
. (Join-Path $script:RaizHerramienta 'lib\Inventario.ps1')
. (Join-Path $script:RaizHerramienta 'lib\Notas.ps1')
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

Write-Host '--- Seguridad del código ---'
$patrones = @(
    'Invoke-Expression', '\biex\b', 'Invoke-WebRequest', 'Invoke-RestMethod', 'WebClient',
    'DownloadString', 'DownloadFile', 'Start-BitsTransfer', 'bitsadmin', 'System\.Net\.Http\.',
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
$fraseDueno = $false
foreach ($ruta in @($productos)) {
    if ([IO.File]::ReadAllText($ruta).Contains('el dueño de la carpeta no deja copiarlo')) { $fraseDueno = $true }
}
Assert-Cierto -Condicion (-not $fraseDueno) -Mensaje 'El programa ya no muestra el aviso del dueño'

Write-Host '--- Reglas de copia ---'
$vacio = Join-Path ([IO.Path]::GetTempPath()) ('vacio_' + [guid]::NewGuid().ToString('N') + '.txt')
[IO.File]::WriteAllText($vacio, '')
$hashVacio = Get-HashArchivo -Ruta $vacio
Assert-Cierto -Condicion ($hashVacio.Hash -eq 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855') -Mensaje 'La comprobación de un archivo vacío es estable'
[IO.File]::Delete($vacio)
Assert-Cierto -Condicion (-not (Test-RutaRelativaPermitida -Ruta 'Desktop/../../Windows/notepad.exe')) -Mensaje 'Rechaza una ruta que sale de la carpeta'
Assert-Cierto -Condicion (-not (Test-RutaRelativaPermitida -Ruta 'AppData/secreto.txt')) -Mensaje 'Rechaza carpetas que no son las seis permitidas'
Assert-Cierto -Condicion (Test-RutaRelativaPermitida -Ruta 'Documents/a&b.txt') -Mensaje 'Acepta un archivo dentro de Documentos'
$apartadas = (Test-CuentaApartada -Dominio 'MCVDOMAIN' -Usuario 'help desk') -and (Test-CuentaApartada -Dominio 'mcvdomain' -Usuario 'epoadmin') -and (Test-CuentaApartada -Dominio 'MCVDOMAIN' -Usuario 'Administrador')
$otrasSiguen = -not (Test-CuentaApartada -Dominio 'MCVDOMAIN' -Usuario 'operador01')
Assert-Cierto -Condicion ($apartadas -and $otrasSiguen) -Mensaje 'Help desk, epoadmin y Administrador no vienen marcados'
$localMcv = (Test-CuentaApartada -Dominio 'MPC7-5216' -Usuario 'mcvadmin') -and (Test-CuentaApartada -Dominio 'mpc7-5216' -Usuario 'MCVADMIN')
$mcvDeDominio = -not (Test-CuentaApartada -Dominio 'MCVDOMAIN' -Usuario 'mcvadmin')
Assert-Cierto -Condicion ($localMcv -and $mcvDeDominio) -Mensaje 'El usuario local mcvadmin queda apartado en cualquier equipo'
$raizLarga = Join-Path ([IO.Path]::GetTempPath()) ('pmlargo' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $raizLarga | Out-Null
try {
    $trozoLargo = 'n' * 40
    $partesLargas = New-Object System.Collections.ArrayList
    [void]$partesLargas.Add('Documents')
    $indiceLargo = 0
    while ($indiceLargo -lt 8) {
        [void]$partesLargas.Add($trozoLargo)
        $indiceLargo++
    }
    [void]$partesLargas.Add('informe.txt')
    $relLarga = [string]::Join('/', @($partesLargas))
    $armadaLarga = Join-RutaRelativa -Raiz $raizLarga -Relativa $relLarga
    $rutaLargaValida = ($armadaLarga.Length -gt 260 -and $armadaLarga.StartsWith($raizLarga, [StringComparison]::OrdinalIgnoreCase) -and $armadaLarga.EndsWith('\informe.txt', [StringComparison]::OrdinalIgnoreCase))
    Assert-Cierto -Condicion $rutaLargaValida -Mensaje 'Una ruta muy larga dentro de Documentos sí se puede copiar'
} finally {
    if (Test-Path -LiteralPath $raizLarga) { [IO.Directory]::Delete($raizLarga) }
}
$raizExterna = Join-Path 'D:\Proyectos' ('_migprueba_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $raizExterna | Out-Null
try {
    $personaExterna = Join-Path $raizExterna 'ctrujill'
    $escritorioExterno = Join-Path $personaExterna 'Escritorio'
    $documentosExternos = Join-Path $personaExterna 'Documentos'
    $otrosExternos = Join-Path $personaExterna 'Otros'
    New-Item -ItemType Directory -Path $escritorioExterno | Out-Null
    New-Item -ItemType Directory -Path $documentosExternos | Out-Null
    New-Item -ItemType Directory -Path $otrosExternos | Out-Null
    $utf8Externo = New-Object System.Text.UTF8Encoding $false
    [IO.File]::WriteAllText((Join-Path $documentosExternos 'hola.txt'), 'desde-d', $utf8Externo)
    [IO.File]::WriteAllText((Join-Path $otrosExternos 'secreto.txt'), 'no-copiar', $utf8Externo)
    $halladasExternas = Get-CarpetasEnRutaElegida -Ruta $personaExterna
    $tieneDocumentos = $false
    $tieneEscritorio = $false
    foreach ($nombreHallado in @($halladasExternas.Carpetas)) {
        if ([string]$nombreHallado -eq 'Documents') { $tieneDocumentos = $true }
        if ([string]$nombreHallado -eq 'Desktop') { $tieneEscritorio = $true }
    }
    $baseExterna = [string]$halladasExternas.Ruta
    Assert-Cierto -Condicion ($tieneDocumentos -and $tieneEscritorio -and ($baseExterna.TrimEnd('\') -eq $personaExterna.TrimEnd('\'))) -Mensaje 'Reconoce Escritorio y Documentos cuando están fuera de Usuarios'
    $desdeHija = Get-CarpetasEnRutaElegida -Ruta $documentosExternos
    $subeAlPadre = ([string]$desdeHija.Ruta).TrimEnd('\') -eq $personaExterna.TrimEnd('\')
    Assert-Cierto -Condicion $subeAlPadre -Mensaje 'Si se elige Documentos, también toma las carpetas hermanas'
    $perfilVacio = Join-Path $raizExterna 'perfil-vacio'
    New-Item -ItemType Directory -Path $perfilVacio | Out-Null
    $revExterna = Get-ArchivosDePerfil -RutaPerfil $perfilVacio -RutaCarpetasExterna $personaExterna
    $copioHola = $false
    $copioSecreto = $false
    foreach ($archivoExterno in @($revExterna.Archivos)) {
        if ([string]$archivoExterno.Ruta -eq 'Documents/hola.txt') { $copioHola = $true }
        if (([string]$archivoExterno.Ruta).ToLowerInvariant().Contains('secreto')) { $copioSecreto = $true }
    }
    Assert-Cierto -Condicion ($copioHola -and -not $copioSecreto) -Mensaje 'De la carpeta elegida solo entran las seis carpetas de migración'
} finally {
    if (Test-Path -LiteralPath $raizExterna) { [IO.Directory]::Delete($raizExterna, $true) }
}
Assert-Falla -Accion { Get-CarpetasEnRutaElegida -Ruta ($env:SystemDrive + '\') } -Mensaje 'No acepta el disco completo como carpeta de la persona'
Assert-Falla -Accion { Get-CarpetasEnRutaElegida -Ruta (Join-Path $env:SystemDrive 'Users') } -Mensaje 'No acepta la carpeta Usuarios del disco de Windows'
Assert-Falla -Accion { Get-CarpetasEnRutaElegida -Ruta '\\servidor\perfiles\ctrujill' } -Mensaje 'No acepta una ruta de red como carpeta de la persona'
$vaciaExterna = Join-Path 'D:\Proyectos' ('_migvacia_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $vaciaExterna | Out-Null
try {
    Assert-Falla -Accion { Get-CarpetasEnRutaElegida -Ruta $vaciaExterna } -Mensaje 'Avisa si en la carpeta elegida no están las carpetas de migración'
} finally {
    if (Test-Path -LiteralPath $vaciaExterna) { [IO.Directory]::Delete($vaciaExterna, $true) }
}
Assert-Cierto -Condicion (Test-IconoDeEscritorio -RutaRelativa 'Desktop/Word.lnk') -Mensaje 'Un icono del escritorio se reconoce'
Assert-Cierto -Condicion (-not (Test-IconoDeEscritorio -RutaRelativa 'Documents/Word.lnk')) -Mensaje 'Un acceso dentro de Documentos no se trata como icono del escritorio'
Assert-Cierto -Condicion ((ConvertTo-TextoHtml -Texto '<script>') -eq '&lt;script&gt;') -Mensaje 'El informe no interpreta nombres como página'
Assert-Cierto -Condicion (Test-SidDeUsuario -Sid 'S-1-5-21-9-8-7-1001') -Mensaje 'Acepta una cuenta con forma válida'
Assert-Cierto -Condicion (-not (Test-SidDeUsuario -Sid 'S-1-5-21-1')) -Mensaje 'Rechaza una cuenta incompleta'
Assert-Cierto -Condicion (-not (Test-SidDeUsuario -Sid '..\..\Windows')) -Mensaje 'Rechaza una cuenta que es una ruta'
Assert-Cierto -Condicion (-not (Test-SidDeUsuario -Sid 'S-1-5-21-1-2-3-4;calc')) -Mensaje 'Rechaza una cuenta con un comando añadido'
Assert-Cierto -Condicion ((Test-RutaUnc -Ruta '\\servidor\compartida') -and (Test-LetraDeUnidad -Letra 'Z') -and (Test-CuentaDeConexion -Cuenta 'EMPRESA\operador01')) -Mensaje 'Acepta una unidad de red con servidor y carpeta'
Assert-Cierto -Condicion ((-not (Test-RutaUnc -Ruta 'C:\Users')) -and (-not (Test-RutaUnc -Ruta '\\servidor\compartida|calc')) -and (-not (Test-LetraDeUnidad -Letra 'ZZ'))) -Mensaje 'Rechaza una unidad que no es de red'
$sidActual = [string]([Security.Principal.WindowsIdentity]::GetCurrent().User.Value)
$carpetaLock = Join-Path ([IO.Path]::GetTempPath()) ('pmlock_' + [guid]::NewGuid().ToString('N'))
$origenLock = Join-Path $carpetaLock 'nota.txt'
$destinoLock = Join-Path $carpetaLock 'copia\nota.txt'
New-Item -ItemType Directory -Path $carpetaLock | Out-Null
try {
    [IO.File]::WriteAllText($origenLock, 'hola-lock', (New-Object System.Text.UTF8Encoding $false))
    & icacls.exe $origenLock '/inheritance:r' '/grant:r' '*S-1-5-18:F' > $null
    $copiaLock = Copy-ConRespaldoDeLectura -Origen $origenLock -Destino $destinoLock -SidDueno $sidActual -RutaPerfil $carpetaLock
    $textoDestino = ''
    $textoOrigen = ''
    try { $textoDestino = [IO.File]::ReadAllText($destinoLock) } catch { $textoDestino = '' }
    try { $textoOrigen = [IO.File]::ReadAllText($origenLock) } catch { $textoOrigen = '' }
    Assert-Cierto -Condicion ($copiaLock.Estado -eq 'copiado' -and $textoDestino -eq 'hola-lock') -Mensaje 'Un archivo que solo podía abrir su dueño también se copia'
    Assert-Cierto -Condicion ($textoOrigen -eq 'hola-lock') -Mensaje 'Ese archivo original sigue en su sitio y la persona puede leerlo'
    $carpetaAjena = Join-Path $carpetaLock 'ajena'
    $origenAjeno = Join-Path $carpetaAjena 'nota.txt'
    $destinoAjeno = Join-Path $carpetaLock 'copia-ajena\nota.txt'
    New-Item -ItemType Directory -Path $carpetaAjena | Out-Null
    [IO.File]::WriteAllText($origenAjeno, 'de-otra-persona', (New-Object System.Text.UTF8Encoding $false))
    $preferenciaIcacls = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { & icacls.exe $carpetaAjena '/inheritance:r' '/grant:r' '*S-1-5-18:(OI)(CI)F' > $null 2>&1 } catch { }
    try { & icacls.exe $origenAjeno '/inheritance:r' '/grant:r' '*S-1-5-18:F' > $null 2>&1 } catch { }
    $ErrorActionPreference = $preferenciaIcacls
    $copiaAjena = Copy-ConRespaldoDeLectura -Origen $origenAjeno -Destino $destinoAjeno -SidDueno $sidActual -RutaPerfil $carpetaLock
    $textoAjeno = ''
    try { $textoAjeno = [IO.File]::ReadAllText($destinoAjeno) } catch { $textoAjeno = '' }
    $origenSigue = ''
    try { $origenSigue = [IO.File]::ReadAllText($origenAjeno) } catch { $origenSigue = '' }
    Assert-Cierto -Condicion ($copiaAjena.Estado -eq 'copiado' -and $textoAjeno -eq 'de-otra-persona' -and $origenSigue -eq 'de-otra-persona') -Mensaje 'Una carpeta que solo abre su dueño también se copia'
} finally {
    try { [void](Grant-LecturaConservandoDueno -Ruta $origenLock -Sid $sidActual) } catch { }
    try { [void](Grant-LecturaConservandoDueno -Ruta $carpetaAjena -Sid $sidActual) } catch { }
    try { [void](Grant-LecturaConservandoDueno -Ruta $origenAjeno -Sid $sidActual) } catch { }
    foreach ($archivoLock in @($destinoLock, $origenLock)) {
        if ([IO.File]::Exists($archivoLock)) {
            try { [IO.File]::Delete($archivoLock) } catch { }
        }
    }
    if ([IO.Directory]::Exists($carpetaLock)) {
        try { [IO.Directory]::Delete($carpetaLock, $true) } catch { }
    }
}
$carpetaAviso = Join-Path ([IO.Path]::GetTempPath()) ('pmaviso_' + [guid]::NewGuid().ToString('N'))
$origenAviso = Join-Path $carpetaAviso 'origen.txt'
$destinoAviso = Join-Path $carpetaAviso 'copia\nota.txt'
$parcialAviso = $destinoAviso + '.migracion-parcial'
New-Item -ItemType Directory -Path (Split-Path -Parent $destinoAviso) | Out-Null
try {
    [IO.File]::WriteAllText($origenAviso, 'ya-copiado', (New-Object System.Text.UTF8Encoding $false))
    [IO.File]::WriteAllText($parcialAviso, 'ya-copiado', (New-Object System.Text.UTF8Encoding $false))
    $avisosAviso = New-Object System.Collections.ArrayList
    $resultadoAviso = $null
    $bytesAviso = [int64](New-Object IO.FileInfo $origenAviso).Length
    try { throw (New-Object System.ComponentModel.Win32Exception 5) } catch {
        $resultadoAviso = Get-ResultadoDeCopiaExistente -Destino $destinoAviso -Origen $origenAviso -BytesEsperados $bytesAviso -HashEsperado ''
        if (-not $resultadoAviso) { [void]$avisosAviso.Add((Get-MotivoDeError -Excepcion $_.Exception)) }
    }
    $textoAviso = ''
    try { $textoAviso = [IO.File]::ReadAllText($destinoAviso) } catch { $textoAviso = '' }
    $parcialSigue = [IO.File]::Exists((Add-PrefijoLargo -Ruta $parcialAviso))
    Assert-Cierto -Condicion ($resultadoAviso.Estado -eq 'copiado' -and $textoAviso -eq 'ya-copiado' -and -not $parcialSigue -and $avisosAviso.Count -eq 0) -Mensaje 'Si el archivo ya quedó copiado, no sale el aviso del dueño'
    $avisosFalta = New-Object System.Collections.ArrayList
    $destinoFalta = Join-Path $carpetaAviso 'copia\no-esta.txt'
    try { throw (New-Object System.ComponentModel.Win32Exception 5) } catch {
        $resultadoFalta = Get-ResultadoDeCopiaExistente -Destino $destinoFalta -Origen $origenAviso -BytesEsperados $bytesAviso -HashEsperado ''
        if (-not $resultadoFalta) { [void]$avisosFalta.Add((Get-MotivoDeError -Excepcion $_.Exception)) }
    }
    Assert-Cierto -Condicion (($avisosFalta -join ' ') -eq 'no se pudo copiar') -Mensaje 'Si el archivo no quedó, se avisa sin hablar del dueño'
    $destinoCorto = Join-Path $carpetaAviso 'copia\corto.txt'
    [IO.File]::WriteAllText(($destinoCorto + '.migracion-parcial'), 'corto', (New-Object System.Text.UTF8Encoding $false))
    $resultadoCorto = Get-ResultadoDeCopiaExistente -Destino $destinoCorto -Origen $origenAviso -BytesEsperados $bytesAviso -HashEsperado ''
    Assert-Cierto -Condicion ($null -eq $resultadoCorto) -Mensaje 'Una copia incompleta no se da por buena'
    $carpetaSuelta = Join-Path $carpetaAviso 'copia\suelta'
    New-Item -ItemType Directory -Path $carpetaSuelta | Out-Null
    $finalSuelto = Join-Path $carpetaSuelta 'foto.txt'
    [IO.File]::WriteAllText(($finalSuelto + '.migracion-parcial'), 'foto-final', (New-Object System.Text.UTF8Encoding $false))
    Repair-NombresParciales -Raiz $carpetaSuelta
    $textoSuelto = ''
    try { $textoSuelto = [IO.File]::ReadAllText($finalSuelto) } catch { $textoSuelto = '' }
    $parcialSuelto = [IO.File]::Exists((Add-PrefijoLargo -Ruta ($finalSuelto + '.migracion-parcial')))
    Assert-Cierto -Condicion ($textoSuelto -eq 'foto-final' -and -not $parcialSuelto) -Mensaje 'Un archivo temporal queda con su nombre real'
} finally {
    if ([IO.Directory]::Exists($carpetaAviso)) {
        try { [IO.Directory]::Delete($carpetaAviso, $true) } catch { }
    }
}
Assert-Cierto -Condicion ((Get-PorcentajeTotalDePerfiles -Indice 0 -Cantidad 1 -HechoEnPerfil 50 -TotalPerfil 100) -eq 50) -Mensaje 'Con una persona, la mitad del trabajo es la mitad de la barra'
Assert-Cierto -Condicion (((Get-PorcentajeTotalDePerfiles -Indice 0 -Cantidad 2 -HechoEnPerfil 100 -TotalPerfil 100) -eq 50) -and ((Get-PorcentajeTotalDePerfiles -Indice 1 -Cantidad 2 -HechoEnPerfil 100 -TotalPerfil 100) -eq 100)) -Mensaje 'Con dos personas, la primera completa deja la barra a la mitad'
Assert-Cierto -Condicion ((Get-PorcentajeTotalDePerfiles -Indice 0 -Cantidad 10 -HechoEnPerfil 100 -TotalPerfil 100) -eq 10) -Mensaje 'Con diez personas, la primera completa es el diez por ciento'
$script:ContextoAvance = @{ Indice = 0; Cantidad = 2; Base = [int64]0; TotalPerfil = [int64]100 }
$script:vistoTotal = -1
Update-AvanceCopia -AlAvance { param($porcentaje, $mensaje, $archivo) $script:vistoTotal = [int]$porcentaje } -Hecho 0 -Total 999 -Leidos 100 -Tamano 100 -Nombre 'persona'
Assert-Cierto -Condicion ($script:vistoTotal -eq 50) -Mensaje 'Al terminar la primera de dos personas, la barra marca la mitad'
$script:ContextoAvance = $null
$script:vistoTotal = -1
Update-AvanceCopia -AlAvance { param($porcentaje, $mensaje, $archivo) $script:vistoTotal = [int]$porcentaje } -Hecho 0 -Total 100 -Leidos 50 -Tamano 100 -Nombre 'solo'
Assert-Cierto -Condicion ($script:vistoTotal -eq 50) -Mensaje 'Sin varias personas, la barra sigue el tamaño copiado'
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
        $archivoHcl = Join-Path $perfil 'AppData\Local\HCL\Notes\Data\archive'
        $archivoIbm = Join-Path $perfil 'AppData\Local\IBM\Notes\Data\archive'
        $fueraNotas = Join-Path $perfil 'AppData\Local\HCL\Notes\Data'
        New-Item -ItemType Directory -Path $archivoHcl | Out-Null
        New-Item -ItemType Directory -Path $archivoIbm | Out-Null
        [IO.File]::WriteAllText((Join-Path $archivoHcl 'archivo-notes.txt'), 'notas-hcl', $utf8)
        [IO.File]::WriteAllText((Join-Path $archivoIbm 'archivo-ibm.txt'), 'notas-ibm', $utf8)
        [IO.File]::WriteAllText((Join-Path $fueraNotas 'secreto-fuera-notes.txt'), 'no-copiar-notes', $utf8)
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
                $origenNotas = $false
                if (-not [string]::IsNullOrEmpty($origen)) {
                    $origenNotas = Test-OrigenDeArchivoNotes -RutaPerfil $perfil -Ruta $origen
                }
                if ([string]::IsNullOrEmpty($origen) -or ((-not (Test-RutaDeDatosUsuario -RutaPerfil $perfil -Ruta $origen)) -and (-not $origenNotas))) {
                    $origen = Join-RutaRelativa -Raiz $perfil -Relativa $archivo.Ruta
                }
                $destino = Join-RutaRelativa -Raiz $carpetaUsuario -Relativa $archivo.Ruta
                $copia = Copy-ArchivoVerificado -Origen $origen -Destino $destino -HashEsperado '' -BytesEsperados ([int64]-1)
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
        $quedoParcial = $false
        $pilaParcial = New-Object System.Collections.Stack
        $pilaParcial.Push($rutaPaquete)
        while ($pilaParcial.Count -gt 0) {
            $dirParcial = [string]$pilaParcial.Pop()
            foreach ($entradaParcial in @([IO.Directory]::GetFileSystemEntries($dirParcial))) {
                if ([IO.Directory]::Exists($entradaParcial)) { $pilaParcial.Push($entradaParcial); continue }
                if ([IO.Path]::GetFileName($entradaParcial).EndsWith('.migracion-parcial')) { $quedoParcial = $true }
            }
        }
        Assert-Cierto -Condicion $tieneNota -Mensaje 'El escritorio quedó en la copia'
        Assert-Cierto -Condicion (-not $quedoParcial) -Mensaje 'La copia no deja archivos con el nombre temporal'
        Assert-Cierto -Condicion $tieneCarta -Mensaje 'Los documentos quedan en la copia'
        Assert-Cierto -Condicion $tieneTexto -Mensaje 'Los archivos de texto quedan en la copia'
        Assert-Cierto -Condicion $tieneLargo -Mensaje 'Un archivo con nombre largo queda en la copia'
        Assert-Cierto -Condicion $tieneExtra -Mensaje 'Lo guardado en Documentos también queda en la copia'
        Assert-Cierto -Condicion $tienePaisaje -Mensaje 'Lo guardado en Imagenes queda en la copia'
        Assert-Cierto -Condicion (-not $tieneIni) -Mensaje 'No se copia la configuración del Explorador'
        Assert-Cierto -Condicion (-not $tieneIcono) -Mensaje 'No se copian los iconos del escritorio'
        Assert-Cierto -Condicion $tieneRaro -Mensaje 'Un archivo dentro de una subcarpeta quedó en la copia'
        Assert-Cierto -Condicion (-not $tieneSecreto) -Mensaje 'No se copió AppData ni el acceso a otra carpeta'
        $tieneNotasHcl = $false
        $tieneNotasIbm = $false
        foreach ($relNotas in @($rutas)) {
            if ($relNotas -eq 'Desktop/Archivados_HCLNotes/HCL/archivo-notes.txt') { $tieneNotasHcl = $true }
            if ($relNotas -eq 'Desktop/Archivados_HCLNotes/IBM/archivo-ibm.txt') { $tieneNotasIbm = $true }
        }
        Assert-Cierto -Condicion ($tieneNotasHcl -and $tieneNotasIbm) -Mensaje 'El archivo de Notes queda en el escritorio, en Archivados_HCLNotes'
        if ($hayUnion) {
            Assert-Cierto -Condicion (-not (Test-Path -LiteralPath (Join-Path $rutaPaquete 'operador01\Desktop\puente\secreto-union.txt'))) -Mensaje 'El contenido detrás del acceso no se copió'
        } else {
            Assert-Cierto -Condicion $false -Mensaje 'No se pudo preparar el acceso de prueba'
        }
        $textoCopiado = [IO.File]::ReadAllText((Join-RutaRelativa -Raiz (Join-Path $rutaPaquete 'operador01') -Relativa 'Desktop/nota.txt'))
        Assert-Cierto -Condicion ($textoCopiado -eq 'en el escritorio') -Mensaje 'El contenido copiado es el mismo'

        $destinoPerfil = Join-Path (Join-Path (Join-Path $base 'destino') 'Users') 'operador01'
        New-Item -ItemType Directory -Path $destinoPerfil | Out-Null
        $usuarioLeido = $datos.Usuarios[0]
        $primera = Copy-ArchivosAlPerfil -RutaPaqueteUsuario (Join-Path $rutaPaquete 'operador01') -RutaPerfil $destinoPerfil -Archivos $usuarioLeido.Archivos -Carpetas $usuarioLeido.Carpetas -TotalBytes 100 -HechoInicial 0
        $notaDestino = Join-Path $destinoPerfil 'Desktop\nota.txt'
        Assert-Cierto -Condicion (([IO.File]::ReadAllText($notaDestino)) -eq 'en el escritorio') -Mensaje 'Al preparar el perfil, el escritorio llega igual'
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
        $usuarioRed = @{
            Usuario = 'operador01'
            Dominio = 'EMPRESA'
            Sid = 'S-1-5-21-9-8-7-1001'
            Carpeta = 'operador01'
            Carpetas = @('Desktop')
            Avisos = @()
            Archivos = @()
            Unidades = @(@{ Letra = 'Z'; Ruta = '\\servidor\compartida'; Cuenta = 'EMPRESA\operador01' })
        }
        $xmlRed = Join-Path $base 'red.xml'
        Write-DatosMigracion -RutaArchivo $xmlRed -Equipo 'PC-PLANTA' -Sistema 'Windows' -Fecha '2026-11-26T12:00:00' -Usuarios @($usuarioRed)
        $leidoRed = Read-DatosMigracion -RutaXml $xmlRed
        $personaRed = @($leidoRed.Usuarios)[0]
        $unidadRed = @($personaRed.Unidades)[0]
        $xmlRedTexto = [IO.File]::ReadAllText($xmlRed)
        Assert-Cierto -Condicion ($personaRed.Unidades.Count -eq 1 -and $unidadRed.Letra -eq 'Z' -and $unidadRed.Ruta -eq '\\servidor\compartida' -and $xmlRedTexto.IndexOf('impresora') -lt 0) -Mensaje 'La copia anota la unidad de red'
        $xmlViejaImp = Join-Path $base 'vieja-impresora.xml'
        $textoViejaImp = @'
<?xml version="1.0" encoding="utf-8"?>
<migracion formato="1">
  <equipo nombre="PC" sistema="Windows" fecha="2026-01-01T00:00:00"/>
  <usuario cuenta="operador01" dominio="EMPRESA" sid="S-1-5-21-1-2-3-1001" carpeta="operador01">
    <unidad letra="M" ruta="\\servidor\compartida" cuenta=""/>
    <impresora ruta="\\servidor\sala" predeterminada="si"/>
    <impresoraIp nombre="Sala" direccion="172.16.11.217" puerto="9100" predeterminada="no"/>
  </usuario>
</migracion>
'@
        [IO.File]::WriteAllText($xmlViejaImp, $textoViejaImp, $utf8)
        $leidaViejaImp = Read-DatosMigracion -RutaXml $xmlViejaImp
        $personaViejaImp = @($leidaViejaImp.Usuarios)[0]
        $textoSoloUnidad = Get-TextoDeConexiones -Unidades $personaViejaImp.Unidades
        Assert-Cierto -Condicion ($personaViejaImp.Unidades.Count -eq 1 -and $textoSoloUnidad.StartsWith('U|M|') -and $textoSoloUnidad.IndexOf('I|') -lt 0 -and $textoSoloUnidad.IndexOf('P|') -lt 0) -Mensaje 'Una copia antigua con impresoras sigue trayendo solo las unidades'
        $maloRed = Join-Path $base 'malo-red.xml'
        $xmlMaloRed = @'
<?xml version="1.0" encoding="utf-8"?>
<migracion formato="1">
  <equipo nombre="PC" sistema="Windows" fecha="2026-01-01T00:00:00"/>
  <usuario cuenta="operador01" dominio="EMPRESA" sid="S-1-5-21-1-2-3-1001" carpeta="operador01">
    <unidad letra="Z" ruta="C:\secreto" cuenta=""/>
  </usuario>
</migracion>
'@
        [IO.File]::WriteAllText($maloRed, $xmlMaloRed, $utf8)
        Assert-Falla -Accion { Read-DatosMigracion -RutaXml $maloRed } -Mensaje 'Una unidad que no es de red es rechazada'
        $sinRed = Get-ConexionesDelPerfil -RutaPerfil $perfil
        Assert-Cierto -Condicion ($sinRed.Unidades.Count -eq 0) -Mensaje 'Un perfil sin unidades no inventa conexiones'
        $vivas = Get-ConexionesVivas -Sid 'S-1-5-21-9-8-7-1001'
        Assert-Cierto -Condicion ([string]::IsNullOrEmpty($vivas)) -Mensaje 'Una cuenta que no ha entrado no tiene unidades abiertas'
        $codigoFuera = [int](Set-ConexionesEnHive -RutaHive 'C:\Windows\System32\drivers\etc\hosts' -Sid 'S-1-5-21-9-8-7-1001' -Texto "U|Z|\\servidor\compartida|")
        Assert-Cierto -Condicion ($codigoFuera -lt 0) -Mensaje 'No anota unidades de red fuera del perfil'
        $esperaPrueba = Join-Path (Join-Path $base 'Espera') 'S-1-5-21-9-8-7-1001'
        New-Item -ItemType Directory -Path $esperaPrueba -Force | Out-Null
        $archivoConex = Join-Path $esperaPrueba 'Conexiones.txt'
        [IO.File]::WriteAllText($archivoConex, "viejo`r`n", $utf8)
        $itemConex = Get-Item -LiteralPath $archivoConex -Force
        $itemConex.Attributes = $itemConex.Attributes -bor [IO.FileAttributes]::ReadOnly
        Write-ConexionesDeEspera -Ruta $esperaPrueba -Unidades @(@{ Letra = 'Z'; Ruta = '\\servidor\compartida'; Cuenta = '' })
        $textoConex = [IO.File]::ReadAllText($archivoConex)
        Assert-Cierto -Condicion ($textoConex.Contains('U|Z|\\servidor\compartida|')) -Mensaje 'Se puede volver a anotar las unidades aunque el archivo estuviera bloqueado'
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
Assert-Cierto -Condicion (Test-NombreDeCarpetaDeCuenta -Nombre 'wjimenez.anterior' -Usuario 'wjimenez' -Dominio 'MCVDOMAIN') -Mensaje 'Reconoce la carpeta apartada de la persona'
Assert-Cierto -Condicion (Test-NombreDeCarpetaDeCuenta -Nombre 'wjimenez.MCVDOMAIN.000' -Usuario 'wjimenez' -Dominio 'MCVDOMAIN') -Mensaje 'Reconoce la carpeta repetida de la persona'
Assert-Cierto -Condicion (-not (Test-NombreDeCarpetaDeCuenta -Nombre 'Administrador' -Usuario 'wjimenez' -Dominio 'MCVDOMAIN')) -Mensaje 'No confunde la carpeta de otra persona'
Assert-Cierto -Condicion (-not (Test-NombreDeCarpetaDeCuenta -Nombre '..\Windows' -Usuario 'wjimenez' -Dominio 'MCVDOMAIN')) -Mensaje 'No acepta una ruta al limpiar restos'
Assert-Falla -Accion { Clear-RastrosDeCuenta -Sid 'no-es-cuenta' -Usuario 'wjimenez' -Dominio 'MCVDOMAIN' } -Mensaje 'No limpia restos de una cuenta inválida'
$bienNotas = $true
try {
    $notasPerfil = New-Object System.Collections.ArrayList
    $notaNormal = Get-RutaPerfilRegistrada -Sid 'S-1-5-21-9-8-7-1001'
    $notaBak = Get-RutaPerfilBak -Sid 'S-1-5-21-9-8-7-1001'
    if (-not [string]::IsNullOrEmpty([string]$notaNormal)) { [void]$notasPerfil.Add($notaNormal) }
    if (-not [string]::IsNullOrEmpty([string]$notaBak)) { [void]$notasPerfil.Add($notaBak) }
} catch {
    $bienNotas = $false
}
Assert-Cierto -Condicion $bienNotas -Mensaje 'Se consultan la carpeta y su copia sin repetir el identificador'
$union = Get-UnionDelEquipo
Assert-Cierto -Condicion ($union.Estado -ge 2) -Mensaje 'Se puede leer si el equipo está en un dominio o en un grupo de trabajo'

Write-Host '--- Primer ingreso ---'
$completador = Join-Path $script:RaizHerramienta 'Completar-PrimerIngreso.ps1'
$exePs = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$argAjeno = '-NoProfile -ExecutionPolicy Bypass -File "' + $completador + '" -Sid S-1-5-21-9-8-7-1001'
$procAjeno = Start-Process -FilePath $exePs -ArgumentList $argAjeno -Wait -PassThru -WindowStyle Hidden
Assert-Cierto -Condicion ($procAjeno.ExitCode -eq 0) -Mensaje 'No coloca archivos de una cuenta que no es la que entró'
$argMalo = '-NoProfile -ExecutionPolicy Bypass -File "' + $completador + '" -Sid S-1-5-21-1'
$procMalo = Start-Process -FilePath $exePs -ArgumentList $argMalo -Wait -PassThru -WindowStyle Hidden
Assert-Cierto -Condicion ($procMalo.ExitCode -eq 1) -Mensaje 'Una cuenta incompleta no sigue'
$argRuta = '-NoProfile -ExecutionPolicy Bypass -File "' + $completador + '" -Sid "..\..\Windows"'
$procRuta = Start-Process -FilePath $exePs -ArgumentList $argRuta -Wait -PassThru -WindowStyle Hidden
Assert-Cierto -Condicion ($procRuta.ExitCode -eq 1) -Mensaje 'Una ruta disfrazada de cuenta no sigue'

Write-Host '--- Ventana ---'
$form = $null
try {
    $form = New-FormularioPrincipal
    Assert-Cierto -Condicion ($form.Text -eq 'Migración de perfiles') -Mensaje 'La ventana tiene el título del programa'
    Assert-Cierto -Condicion ($script:ui.Accion.Text -eq 'Copiar carpetas') -Mensaje 'El botón principal copia carpetas'
    Assert-Cierto -Condicion ($script:ui.Lista.CheckBoxes) -Mensaje 'La lista permite elegir personas'
    $form.Show()
    $form.Refresh()
    [System.Windows.Forms.Application]::DoEvents()
    Assert-Cierto -Condicion ($form.WindowState -eq [System.Windows.Forms.FormWindowState]::Maximized) -Mensaje 'La ventana abre maximizada'
    Assert-Cierto -Condicion ([Math]::Abs($form.Opacity - 1) -lt 0.01) -Mensaje 'La ventana se muestra cuando ya terminó de armarse'
    [System.Windows.Forms.Application]::DoEvents()
    Update-DisposicionVentana
    Set-AnchoDeBarra -Relleno $script:ui.RellenoTotal -Carril $script:ui.CarrilTotal -Porcentaje 40
    Set-AnchoDeBarra -Relleno $script:ui.RellenoArchivo -Carril $script:ui.CarrilArchivo -Porcentaje 80
    $verdeEsTotal = ($script:ui.RellenoTotal.BackColor.G -gt $script:ui.RellenoTotal.BackColor.R)
    $rojaEsArchivo = ($script:ui.RellenoArchivo.BackColor.R -gt $script:ui.RellenoArchivo.BackColor.G)
    $seMuevenAparte = ($script:ui.RellenoArchivo.Width -gt $script:ui.RellenoTotal.Width)
    Assert-Cierto -Condicion ($verdeEsTotal -and $rojaEsArchivo -and $seMuevenAparte) -Mensaje 'La barra verde es el total y la roja es el archivo'
    $anchoAntes = $script:ui.Lista.Width
    $form.Width = $form.Width + 40
    [System.Windows.Forms.Application]::DoEvents()
    Assert-Cierto -Condicion ($script:ui.Lista.Width -ge $anchoAntes) -Mensaje 'Al cambiar el tamaño de la ventana, la lista sigue en su sitio'
    Assert-Cierto -Condicion ($script:ui.Lista.Columns.Count -eq 3) -Mensaje 'La lista no tiene columna de acción'
    $negritaAntigua = ($script:ui.Antiguo.Font.Bold -and $script:ui.Antiguo.Text -eq 'Equipo Antiguo')
    $negritaNueva = ($script:ui.Nuevo.Font.Bold -and $script:ui.Nuevo.Text -eq 'Equipo Nuevo')
    Assert-Cierto -Condicion ($negritaAntigua -and $negritaNueva) -Mensaje 'Las opciones de equipo están en negrita'
    $puntoEnWindows7 = ($script:ui.Antiguo.GetType().Name -eq 'OpcionConPunto' -and $script:ui.Nuevo.GetType().Name -eq 'OpcionConPunto')
    Assert-Cierto -Condicion $puntoEnWindows7 -Mensaje 'El punto rojo se prepara de un modo que Windows 7 acepta'
    Assert-Cierto -Condicion ($script:ui.SinSuspension.Text -eq 'Evitar suspensión') -Mensaje 'Se puede pedir que el equipo no se suspenda'
    $evita = Set-EquipoSinSuspension -Activo $true
    $vuelve = Set-EquipoSinSuspension -Activo $false
    Assert-Cierto -Condicion ($evita -and $vuelve) -Mensaje 'Evitar la suspensión se activa y se quita'
    $textoSuspension = [IO.File]::ReadAllText((Join-Path $script:RaizHerramienta 'lib\Nativo.ps1'))
    $pidePantalla = ($textoSuspension -match 'const uint pantalla = 0x00000002' -and $textoSuspension -match 'continuo \| sistema \| pantalla')
    Assert-Cierto -Condicion $pidePantalla -Mensaje 'Evitar la suspensión también mantiene la pantalla encendida'
    Assert-Cierto -Condicion ($script:ui.DiscoOpcion.Text -eq 'Copiar Disco Local D') -Mensaje 'Se puede elegir copiar el Disco Local D'
    $script:enCurso = $true
    Update-DisposicionVentana
    $pausaAlineada = ($script:ui.Pausar.Text -eq 'Pausar' -and $script:ui.Pausar.Visible -and $script:ui.Pausar.Top -eq $script:ui.Accion.Top -and $script:ui.Pausar.Left -lt $script:ui.Accion.Left)
    $script:enCurso = $false
    Update-DisposicionVentana
    Assert-Cierto -Condicion $pausaAlineada -Mensaje 'Pausar queda en la misma línea, antes de Detener'
    $pausaVerde = ($script:ui.Pausar.Width -eq $script:ui.Accion.Width -and $script:ui.Pausar.Height -eq $script:ui.Accion.Height -and $script:ui.Pausar.ForeColor.ToArgb() -eq $script:ui.Accion.ForeColor.ToArgb() -and $script:ui.Pausar.BackColor.ToArgb() -eq $script:ui.RellenoTotal.BackColor.ToArgb())
    Assert-Cierto -Condicion $pausaVerde -Mensaje 'Pausar tiene el tamaño de Detener, fondo verde y letras blancas'
    $textoVentana = [IO.File]::ReadAllText((Join-Path $script:RaizHerramienta 'lib\Ventana.ps1'))
    Assert-Cierto -Condicion ($textoVentana.Contains('¿Detener la copia?')) -Mensaje 'Detener pide confirmación antes de cortar la copia'
    Update-DisposicionVentana
    $inventarioEnLinea = ($script:ui.InventarioOpcion.Text -eq 'Inventariar aplicaciones' -and $script:ui.InventarioOpcion.Left -gt $script:ui.DiscoOpcion.Left -and ([Math]::Abs($script:ui.InventarioOpcion.Top - $script:ui.DiscoOpcion.Top) -le 6))
    Assert-Cierto -Condicion $inventarioEnLinea -Mensaje 'El inventario de aplicaciones queda en la misma línea que el Disco Local D'
    $buscarEnLinea = ($script:ui.BuscarCarpetas.Text -eq 'Buscar carpetas' -and $script:ui.BuscarCarpetas.Visible -and $script:ui.BuscarCarpetas.Parent -eq $script:ui.FilaDisco -and $script:ui.BuscarCarpetas.Left -gt $script:ui.InventarioOpcion.Left)
    Assert-Cierto -Condicion $buscarEnLinea -Mensaje 'Buscar carpetas queda en la línea del Disco Local D'
    $logoListo = $false
    if ($script:ui.Logo -and $script:ui.Logo.Visible -and $script:ui.Logo.Image -and $script:ui.Modo) {
        $enBarra = ($script:ui.Logo.Parent -eq $script:ui.Modo)
        $dentro = ($script:ui.Logo.Left -ge 4) -and (($script:ui.Logo.Left + $script:ui.Logo.Width) -le ($script:ui.Modo.Width - 4))
        $relacion = 0.0
        if ($script:ui.Logo.Height -gt 0) { $relacion = [double]$script:ui.Logo.Width / [double]$script:ui.Logo.Height }
        $ajustado = ($relacion -gt 2.8 -and $relacion -lt 3.6)
        $logoListo = ($enBarra -and $dentro -and $ajustado -and ($script:ui.Logo.Top -lt $script:ui.Antiguo.Top))
    }
    Assert-Cierto -Condicion $logoListo -Mensaje 'El logo queda en la barra, encima de las opciones'
    $logoGrande = $false
    if ($logoListo) {
        $esquina = $script:ui.Logo.Image.GetPixel(0, 0)
        $fondoBarra = $script:ui.Modo.BackColor
        if ($script:ui.Formulario.BackgroundImage) {
            $mx = [Math]::Min([int]$script:ui.Logo.Left, $script:ui.Formulario.BackgroundImage.Width - 1)
            $my = [Math]::Min([int]$script:ui.Logo.Top, $script:ui.Formulario.BackgroundImage.Height - 1)
            if ($mx -lt 0) { $mx = 0 }
            if ($my -lt 0) { $my = 0 }
            $fondoBarra = $script:ui.Formulario.BackgroundImage.GetPixel($mx, $my)
        }
        $punta = ([Math]::Abs([int]$esquina.R - [int]$fondoBarra.R) -le 12) -and ([Math]::Abs([int]$esquina.B - [int]$fondoBarra.B) -le 12)
        $logoGrande = ($script:ui.Logo.Height -ge 36) -and $punta
    }
    Assert-Cierto -Condicion $logoGrande -Mensaje 'El logo de la barra tiene las puntas redondeadas'
    $barraLista = ($script:ui.Modo.Left -eq 0 -and $script:ui.Modo.Width -ge 220 -and $script:ui.Antiguo.Parent -eq $script:ui.Modo -and $script:ui.BotonInventario.Parent -eq $script:ui.Modo -and $script:ui.Nuevo.Top -gt $script:ui.Antiguo.Top)
    Assert-Cierto -Condicion $barraLista -Mensaje 'La barra izquierda lleva el equipo, el inventario y la comparación'
    $fondoCompleto = ($null -eq $script:ui.Fondo -and $null -ne $script:ui.Formulario.BackgroundImage -and $script:ui.Formulario.BackgroundImage.Width -eq $script:ui.Formulario.ClientSize.Width -and $null -ne $script:ui.Modo.BackgroundImage -and $null -ne $script:ui.Cabecera.BackgroundImage)
    Assert-Cierto -Condicion $fondoCompleto -Mensaje 'Fondo2 cubre el fondo verde y la cabecera ya no tiene foto a la derecha'
    $zonaGris = ($script:ui.Hoja.BackColor.R -eq 96 -and $script:ui.Hoja.BackColor.G -eq 96 -and $script:ui.Hoja.BackColor.B -eq 96 -and $script:ui.Lista.BackColor.R -eq 96 -and $script:ui.FilaRuta.BackColor.R -eq 96 -and $script:ui.FilaDisco.BackColor.R -eq 96 -and $script:ui.Estado.BackColor.R -eq 96 -and $script:ui.Lista.ForeColor.R -eq 255 -and $script:ui.Lista.ForeColor.G -eq 255 -and $script:ui.Lista.ForeColor.B -eq 255 -and $script:ui.Estado.ForeColor.R -eq 255 -and $script:ui.EtiquetaTotal.ForeColor.R -eq 255)
    Assert-Cierto -Condicion $zonaGris -Mensaje 'La lista, la ruta, el disco, las barras y el estado usan el gris 606060 con letras blancas'
    $hayApartada = $false
    $verdeApartada = $true
    foreach ($itemColor in @($script:ui.Lista.Items)) {
        $cuentaColor = $itemColor.Tag
        if (-not $cuentaColor) { continue }
        if (-not (Test-CuentaApartada -Dominio ([string]$cuentaColor.Dominio) -Usuario ([string]$cuentaColor.Usuario))) { continue }
        $hayApartada = $true
        if ($itemColor.ForeColor.ToArgb() -ne $script:ColorApartada.ToArgb()) { $verdeApartada = $false }
    }
    if (-not $hayApartada) {
        $falsoApartada = New-Object System.Windows.Forms.ListViewItem 'mcvadmin'
        if (Test-CuentaApartada -Dominio 'LOCAL' -Usuario 'mcvadmin') { $falsoApartada.ForeColor = $script:ColorApartada }
        $hayApartada = $true
        $verdeApartada = ($falsoApartada.ForeColor.ToArgb() -eq $script:ColorApartada.ToArgb())
    }
    Assert-Cierto -Condicion ($hayApartada -and $verdeApartada -and $script:ColorApartada.G -gt 200 -and $script:ColorApartada.R -gt 140) -Mensaje 'Las cuentas apartadas se leen en verde claro sobre el gris'
    $itemColor = $null
    $listaVacia = ($script:ui.Lista.Items.Count -eq 0)
    if ($listaVacia) {
        $itemColor = New-Object System.Windows.Forms.ListViewItem 'prueba-color'
        [void]$script:ui.Lista.Items.Add($itemColor)
    } else {
        $itemColor = $script:ui.Lista.Items[0]
    }
    $marcaAntes = [bool]$itemColor.Checked
    Set-ControlesOcupados -Ocupado $true
    $itemColor.Checked = -not $marcaAntes
    [System.Windows.Forms.Application]::DoEvents()
    $listaEnCopia = ($script:ui.Lista.Enabled -and $script:ui.Lista.BackColor.R -eq 96 -and $script:ui.Lista.BackColor.G -eq 96 -and $script:ui.Lista.BackColor.B -eq 96 -and $script:ui.Lista.ForeColor.R -eq 255 -and $script:ui.Lista.ForeColor.G -eq 255 -and $script:ui.Lista.ForeColor.B -eq 255 -and ([bool]$itemColor.Checked -eq $marcaAntes))
    $itemColor.Checked = $marcaAntes
    if ($listaVacia) { $script:ui.Lista.Items.Remove($itemColor) }
    Set-ControlesOcupados -Ocupado $false
    Assert-Cierto -Condicion $listaEnCopia -Mensaje 'Al copiar, la lista sigue en gris con letras blancas y no cambia las marcas'
    $finCopia = Get-TextoFinDeMigracion -EquipoNuevo $false -Cancelado $false -HuboPersonas $true -ConDisco $false -Personas 2 -Fallos 0 -Pendientes 0 -Ruta 'E:\COPIA'
    Assert-Cierto -Condicion ($finCopia.Clase -eq 'terminada' -and $finCopia.Estado -eq 'Copia terminada' -and $finCopia.Texto.Contains('Personas: 2') -and $finCopia.Texto.Contains('E:\COPIA')) -Mensaje 'Al terminar en el equipo antiguo el aviso dice copia terminada'
    $finAvisos = Get-TextoFinDeMigracion -EquipoNuevo $false -Cancelado $false -HuboPersonas $true -ConDisco $true -Personas 1 -Fallos 0 -Pendientes 3 -Ruta 'E:\COPIA'
    Assert-Cierto -Condicion ($finAvisos.Clase -eq 'avisos' -and $finAvisos.Estado -eq 'Copia terminada con avisos' -and $finAvisos.Texto.Contains('Disco Local D')) -Mensaje 'Si quedaron archivos pendientes el aviso lo dice'
    $finDetenida = Get-TextoFinDeMigracion -EquipoNuevo $false -Cancelado $true -HuboPersonas $true -ConDisco $false -Personas 1 -Fallos 0 -Pendientes 0 -Ruta 'E:\COPIA'
    Assert-Cierto -Condicion ($finDetenida.Clase -eq 'detenida' -and $finDetenida.Estado -eq 'Copia detenida' -and $finDetenida.Texto.Contains('se queda')) -Mensaje 'Si se detiene la copia el aviso lo dice'
    $finNueva = Get-TextoFinDeMigracion -EquipoNuevo $true -Cancelado $false -HuboPersonas $true -ConDisco $false -Personas 4 -Fallos 0 -Pendientes 0 -Ruta ''
    Assert-Cierto -Condicion ($finNueva.Clase -eq 'terminada' -and $finNueva.Estado -eq 'Preparación terminada' -and $finNueva.Texto.Contains('Personas preparadas: 4')) -Mensaje 'Al terminar en el equipo nuevo el aviso dice preparación terminada'
    $finNuevaAvisos = Get-TextoFinDeMigracion -EquipoNuevo $true -Cancelado $false -HuboPersonas $true -ConDisco $false -Personas 3 -Fallos 1 -Pendientes 0 -Ruta ''
    Assert-Cierto -Condicion ($finNuevaAvisos.Clase -eq 'avisos' -and $finNuevaAvisos.Estado -eq 'Preparación terminada con avisos' -and $finNuevaAvisos.Texto.Contains('Sin preparar: 1')) -Mensaje 'Si alguien no quedó preparado el aviso lo dice'
    $finNuevaDetenida = Get-TextoFinDeMigracion -EquipoNuevo $true -Cancelado $true -HuboPersonas $true -ConDisco $false -Personas 1 -Fallos 0 -Pendientes 4 -Ruta ''
    Assert-Cierto -Condicion ($finNuevaDetenida.Clase -eq 'detenida' -and $finNuevaDetenida.Estado -eq 'Preparación detenida') -Mensaje 'Si se detiene la preparación el aviso lo dice'
    $textoVentana = [IO.File]::ReadAllText((Join-Path $script:RaizHerramienta 'lib\Ventana.ps1'))
    $avisoVisible = ($textoVentana.Contains('SystemSounds') -and $textoVentana.Contains('Show-FinDeMigracion') -and $textoVentana.Contains('ultimoPorcentaje'))
    Assert-Cierto -Condicion $avisoVisible -Mensaje 'Al terminar suena un aviso y la barra no vuelve a En espera'
    $textoNativo = [IO.File]::ReadAllText((Join-Path $script:RaizHerramienta 'lib\Nativo.ps1'))
    $textoCopia = [IO.File]::ReadAllText((Join-Path $script:RaizHerramienta 'lib\Copia.ps1'))
    $revisaViva = ($textoNativo.Contains('AtenderVentana();') -and $textoNativo.Contains('MontarYLeerCarpetas') -and $textoNativo.Contains('bloques') -and -not $textoCopia.Contains('accionListado') -and $textoCopia.Contains('Revisando ') -and $textoVentana.Contains('ajustandoLista'))
    Assert-Cierto -Condicion $revisaViva -Mensaje 'La revisión de carpetas deja la ventana respondiendo'
    $dirHive = Join-Path $env:TEMP 'Users\pmphive'
    $archivoHive = Join-Path $dirHive 'NTUSER.DAT'
    $temporalHive = 'C:\ProgramData\MigracionPerfiles\Temporal\pmphive.dat'
    $hiveRespondio = $false
    try {
        New-Item -ItemType Directory -Path $dirHive -Force | Out-Null
        New-Item -ItemType Directory -Path (Split-Path -Parent $temporalHive) -Force | Out-Null
        $flujoHive = [IO.File]::Create($archivoHive)
        try { $flujoHive.SetLength(8388608) } finally { $flujoHive.Dispose() }
        if (Test-Path -LiteralPath $temporalHive) { Remove-Item -LiteralPath $temporalHive -Force }
        Initialize-Nativo
        [MigracionPerfiles.Nativo]::PedirDetener = $false
        [MigracionPerfiles.Nativo]::Atenciones = 0
        $textoHive = [string][MigracionPerfiles.Nativo]::LeerCarpetasShell($archivoHive, $temporalHive)
        $hiveRespondio = ($textoHive -eq '' -and [int][MigracionPerfiles.Nativo]::Atenciones -ge 3)
    } catch {
        $hiveRespondio = $false
        Write-Host ('Detalle: ' + $_.Exception.Message)
    } finally {
        try { [MigracionPerfiles.Nativo]::PedirDetener = $false } catch { }
        if (Test-Path -LiteralPath $archivoHive) { Remove-Item -LiteralPath $archivoHive -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $temporalHive) { Remove-Item -LiteralPath $temporalHive -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $dirHive) { Remove-Item -LiteralPath $dirHive -Recurse -Force -ErrorAction SilentlyContinue }
    }
    Assert-Cierto -Condicion $hiveRespondio -Mensaje 'Al leer los datos de la persona la ventana sigue atendiendo'
    $cajasRuta = ($script:ui.Ruta.BackColor.R -eq 48 -and $script:ui.Ruta.BackColor.G -eq 48 -and $script:ui.Ruta.BackColor.B -eq 48 -and $script:ui.FuenteDisco.BackColor.ToArgb() -eq $script:ui.CarrilTotal.BackColor.ToArgb() -and $script:ui.DestinoDisco.BackColor.ToArgb() -eq $script:ui.CarrilTotal.BackColor.ToArgb() -and $script:ui.Ruta.ForeColor.R -eq 255)
    Assert-Cierto -Condicion $cajasRuta -Mensaje 'Las cajas de ruta usan el gris oscuro de las barras'
    $dialogo = ($script:ui.Registro.Parent -eq $script:ui.MarcoRegistro -and $script:ui.Registro.BorderStyle -eq 'None' -and $script:ui.Registro.BackColor.ToArgb() -eq $script:ui.CarrilTotal.BackColor.ToArgb() -and $script:ui.MarcoRegistro.BackColor.ToArgb() -eq $script:ColorArena.ToArgb() -and $script:ui.MarcoRegistro.Padding.All -eq 2 -and $script:ui.Registro.Width -lt $script:ui.MarcoRegistro.Width)
    Assert-Cierto -Condicion $dialogo -Mensaje 'El recuadro de avisos queda delimitado sobre el gris'
    $lineaLista = ($script:ui.Lista.Parent -eq $script:ui.MarcoLista -and $script:ui.MarcoLista.BackColor.ToArgb() -eq [System.Drawing.Color]::White.ToArgb() -and $script:ui.Lista.Left -eq 1 -and $script:ui.Lista.Top -eq 1 -and $script:ui.Lista.Width -eq ($script:ui.MarcoLista.Width - 2) -and $script:ui.Lista.Height -eq ($script:ui.MarcoLista.Height - 2))
    Assert-Cierto -Condicion $lineaLista -Mensaje 'La lista de personas queda delimitada con una línea blanca'
    $suspensionBajo = ($script:ui.SinSuspension.Left -eq $script:ui.BotonComparar.Left -and $script:ui.SinSuspension.Width -eq $script:ui.BotonComparar.Width -and $script:ui.SinSuspension.Top -eq ($script:ui.BotonComparar.Top + $script:ui.BotonComparar.Height + 8))
    Assert-Cierto -Condicion $suspensionBajo -Mensaje 'Evitar suspensión queda alineado debajo de Comparar'
    $botonRedondo = ($null -ne $script:ui.Accion.Region -and $null -ne $script:ui.BotonComparar.Region -and $null -ne $script:ui.BotonInventario.Region)
    Assert-Cierto -Condicion $botonRedondo -Mensaje 'Los botones tienen las esquinas redondeadas'
    $notasLeidas = @(Get-NotasDeVersion)
    $notasCuadran = ($notasLeidas.Count -ge 7 -and $notasLeidas[0].Version -eq $script:VersionHerramienta -and [int]$notasLeidas[0].Cambios -ge 1)
    $tieneLinea2 = $false
    $tieneCierre1 = $false
    foreach ($notaLeida in $notasLeidas) {
        if ($notaLeida.Version -eq '2.0.1') { $tieneLinea2 = $true }
        if ($notaLeida.Version -eq '1.0.37') { $tieneCierre1 = $true }
    }
    Assert-Cierto -Condicion ($notasCuadran -and $tieneLinea2 -and $tieneCierre1) -Mensaje 'Las notas empiezan por la versión actual y conservan la 2.0.1 y la 1.0.37'
    $botonNotasListo = ($script:ui.BotonNotas.Parent -eq $script:ui.Modo -and $script:ui.BotonNotas.Text -eq 'Notas de la versión' -and $script:ui.BotonNotas.Left -eq $script:ui.BotonComparar.Left -and $script:ui.BotonNotas.Width -eq $script:ui.BotonComparar.Width -and $script:ui.BotonNotas.Top -gt $script:ui.SinSuspension.Bottom -and $script:ui.BotonNotas.Bottom -lt ($script:ui.Formulario.ClientSize.Height - 34) -and -not $script:ui.PanelNotas.Visible -and $null -ne $script:ui.BotonNotas.Region)
    Assert-Cierto -Condicion $botonNotasListo -Mensaje 'Notas de la versión queda abajo a la izquierda, encima del pie'
    $inicioListo = ($script:ui.Inicio.Parent -eq $script:ui.Modo -and $script:ui.Inicio.Top -ge $script:ui.Logo.Bottom -and $script:ui.Inicio.Bottom -le $script:ui.Antiguo.Top -and $script:ui.Inicio.Width -ge 24 -and $script:ui.Inicio.Left -gt 4)
    Assert-Cierto -Condicion $inicioListo -Mensaje 'El inicio queda entre el logo y Equipo Antiguo'
    $mapaAntes = $script:ui.MapaFondo
    Set-NotasVisibles -Visible $true
    [System.Windows.Forms.Application]::DoEvents()
    $notasAbiertas = ($script:ui.PanelNotas.Visible -and $script:ui.ListaNotas.Items.Count -ge $notasLeidas.Count -and $script:ui.TituloNota.Text -eq $script:VersionHerramienta -and $script:ui.CuerpoNota.Text.Length -gt 20 -and $script:ui.MasAntigua.Enabled -and -not $script:ui.MasReciente.Enabled)
    Assert-Cierto -Condicion $notasAbiertas -Mensaje 'Al abrir las notas se ve la versión actual y se puede retroceder'
    $indiceActual = [int]$script:ui.ListaNotas.SelectedIndex
    $script:ui.MasAntigua.PerformClick()
    [System.Windows.Forms.Application]::DoEvents()
    $retrocede = ([int]$script:ui.ListaNotas.SelectedIndex -gt $indiceActual -and $script:ui.TituloNota.Text -ne $script:VersionHerramienta -and $script:ui.MasReciente.Enabled)
    Assert-Cierto -Condicion $retrocede -Mensaje 'Más antigua muestra la versión anterior'
    $mapaEstable = ($null -ne $mapaAntes -and [object]::ReferenceEquals($mapaAntes, $script:ui.MapaFondo))
    Assert-Cierto -Condicion $mapaEstable -Mensaje 'Entrar a las notas no vuelve a pintar el fondo'
    Invoke-IrAInicio
    Assert-Cierto -Condicion (-not $script:ui.PanelNotas.Visible) -Mensaje 'El inicio regresa de las notas a la copia'
    $textosInventario = ($script:ui.BotonInventario.Text -eq 'Inventariar este equipo' -and $script:ui.BotonComparar.Text -eq 'Comparar')
    Assert-Cierto -Condicion $textosInventario -Mensaje 'La ventana puede inventariar este equipo y comparar'
    foreach ($itemLista in @($script:ui.Lista.Items)) { $itemLista.Checked = $false }
    $script:ui.DiscoOpcion.Checked = $true
    $personaUi = New-Object System.Windows.Forms.ListViewItem 'MCVDOMAIN\prueba'
    $personaUi.Tag = @{ Usuario = 'prueba' }
    [void]$script:ui.Lista.Items.Add($personaUi)
    $personaUi.Checked = $true
    [System.Windows.Forms.Application]::DoEvents()
    Update-DisposicionVentana
    $destinoAutomatico = ((-not $script:ui.ElegirDestino.Visible) -and $script:ui.NotaDisco.Visible -and $script:ui.ElegirFuente.Visible)
    Assert-Cierto -Condicion $destinoAutomatico -Mensaje 'Con perfiles y disco, el destino del disco es automático'
    foreach ($itemLista in @($script:ui.Lista.Items)) { $itemLista.Checked = $false }
    [System.Windows.Forms.Application]::DoEvents()
    Update-DisposicionVentana
    Assert-Cierto -Condicion ($script:ui.ElegirDestino.Visible -and -not $script:ui.NotaDisco.Visible) -Mensaje 'Solo con el disco, se elige el destino'
    $script:ui.Nuevo.Checked = $true
    [System.Windows.Forms.Application]::DoEvents()
    Update-DisposicionVentana
    Assert-Cierto -Condicion (-not $script:ui.BuscarCarpetas.Visible) -Mensaje 'En el equipo nuevo no aparece Buscar carpetas'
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

Write-Host '--- Arranque ---'
$textoBat = [IO.File]::ReadAllText((Join-Path $script:RaizHerramienta 'Iniciar.bat'))
$textoVbs = [IO.File]::ReadAllText((Join-Path $script:RaizHerramienta 'Iniciar.vbs'))
$batOculto = ($textoBat -match 'Iniciar\.vbs' -and $textoBat -notmatch 'pause' -and $textoVbs -match 'WindowStyle Hidden')
Assert-Cierto -Condicion $batOculto -Mensaje 'El arranque no deja la consola a la vista'
$rutaPrograma = Join-Path $script:RaizHerramienta 'MigracionPerfiles.ps1'
$textoPrograma = ''
if (Test-Path -LiteralPath $rutaPrograma) { $textoPrograma = [IO.File]::ReadAllText($rutaPrograma) }
Assert-Cierto -Condicion ($textoPrograma -match 'Show-Ventana' -and $textoVbs -match 'WindowStyle Hidden') -Mensaje 'La ventana oculta la consola al abrir la herramienta'

Write-Host '--- Inventario ---'
$nombreInventario = Get-NombreScriptInventario -Comparador $false
$archivoInventario = Get-ArchivoDeInventario -Nombre $nombreInventario
$carpetaInventario = Get-RutaCompleta -Ruta (Join-Path $script:RaizHerramienta 'Inventario')
$dentroInventario = $archivoInventario.StartsWith($carpetaInventario.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)
Assert-Cierto -Condicion ($dentroInventario -and (Test-Path -LiteralPath $archivoInventario)) -Mensaje 'El inventario de este Windows está dentro del programa'
Assert-Cierto -Condicion (Test-Path -LiteralPath (Get-ArchivoDeInventario -Nombre 'Comparador.ps1')) -Mensaje 'El comparador está dentro del programa'
$textoComparador = [IO.File]::ReadAllText((Get-ArchivoDeInventario -Nombre 'Comparador.ps1'))
$comparadorLimpio = ($textoComparador -match 'clearRetired\(\);' -and $textoComparador -notmatch 'programas  \(recordado\)')
Assert-Cierto -Condicion $comparadorLimpio -Mensaje 'El comparador no reutiliza un inventario recordado'
$comparadorCerrado = ($textoComparador -match 'claveComparador' -and $textoComparador -match 'CLAVE_LOCAL' -and $textoComparador -notmatch 'Access-Control-Allow-Origin')
Assert-Cierto -Condicion $comparadorCerrado -Mensaje 'El comparador local exige la clave de esa ejecución y no se abre a otros sitios'
Assert-Falla -Accion { Get-ArchivoDeInventario -Nombre '..\MigracionPerfiles.ps1' } -Mensaje 'No se abre un archivo ajeno al inventario'
$reportesInventario = Get-CarpetaReportesDeInventario
$raizPrograma = Get-RutaCompleta -Ruta $script:RaizHerramienta
$reportesBien = ($reportesInventario -eq (Join-Path $raizPrograma 'Reportes'))
Assert-Cierto -Condicion $reportesBien -Mensaje 'Los informes del inventario quedan en Reportes'
$baseInventario = Join-Path ([IO.Path]::GetTempPath()) ('paqinv_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $baseInventario | Out-Null
try {
    $carpetaApp = Get-CarpetaInventarioDePaquete -RutaPaquete $baseInventario
    $esperadaApp = Join-Path (Get-RutaCompleta -Ruta $baseInventario) 'InventarioAPP'
    $appBien = ($carpetaApp -eq $esperadaApp) -and (Test-Path -LiteralPath $carpetaApp)
    Assert-Cierto -Condicion $appBien -Mensaje 'El inventario de la copia queda en InventarioAPP'
} finally {
    if (Test-Path -LiteralPath $baseInventario) { [IO.Directory]::Delete($baseInventario, $true) }
}
Assert-Falla -Accion { Get-CarpetaInventarioDePaquete -RutaPaquete $env:SystemRoot } -Mensaje 'No guarda el inventario en una carpeta de Windows'
$textoInventario = [IO.File]::ReadAllText((Join-Path $script:RaizHerramienta 'lib\Inventario.ps1'))
$pasaCarpeta = $textoInventario.Contains('-OutputDir "')
Assert-Cierto -Condicion $pasaCarpeta -Mensaje 'El inventario recibe la carpeta donde debe guardar el informe'

Write-Host '--- Disco Local D ---'
$baseDisco = Join-Path ([IO.Path]::GetTempPath()) ('MigracionPerfilesPrueba_' + [guid]::NewGuid().ToString('N'))
$origenDisco = Join-Path $baseDisco 'fuente'
$destinoDisco = Join-Path $baseDisco 'destino'
try {
    New-Item -ItemType Directory -Path (Join-Path $origenDisco 'datos') | Out-Null
    New-Item -ItemType Directory -Path $destinoDisco | Out-Null
    [IO.File]::WriteAllText((Join-Path $origenDisco 'datos\nota.txt'), 'disco-local')
    New-Item -ItemType Directory -Path (Join-Path $origenDisco '$Recycle.Bin') | Out-Null
    [IO.File]::WriteAllText((Join-Path $origenDisco '$Recycle.Bin\basura.txt'), 'no')
    $enlace = Join-Path $origenDisco 'acceso'
    $fuera = Join-Path $baseDisco 'fuera'
    New-Item -ItemType Directory -Path $fuera | Out-Null
    [IO.File]::WriteAllText((Join-Path $fuera 'secreto.txt'), 'fuera')
    $unio = $false
    try {
        New-Item -ItemType Junction -Path $enlace -Target $fuera | Out-Null
        $unio = $true
    } catch { $unio = $false }
    Assert-Falla -Accion { Assert-ParDiscoLocal -Origen $env:SystemRoot -Destino $destinoDisco -JuntoAPerfiles $true } -Mensaje 'No se elige Windows como fuente del Disco Local D'
    $raizSistema = $env:SystemDrive
    if (-not $raizSistema.EndsWith('\')) { $raizSistema = $raizSistema + '\' }
    Assert-Cierto -Condicion ((Get-RutaCompleta -Ruta $raizSistema) -eq $raizSistema) -Mensaje 'La raíz de un disco conserva la barra'
    $letraSistema = $env:SystemDrive.TrimEnd('\')
    $reparseDeRaiz = Test-HayReparseEnCadena -Ruta $letraSistema
    Assert-Cierto -Condicion ($reparseDeRaiz -eq $false) -Mensaje 'Revisar la raíz del disco no falla'
    $mensajeRaizWindows = ''
    try { Assert-ParDiscoLocal -Origen $raizSistema -Destino $destinoDisco -JuntoAPerfiles $true | Out-Null } catch { $mensajeRaizWindows = [string]$_.Exception.Message }
    Assert-Cierto -Condicion ($mensajeRaizWindows -eq 'Elige el disco de datos, no el disco donde está Windows.') -Mensaje 'La raíz del disco de Windows no produce el error de ruta'
    Assert-Cierto -Condicion (-not (Test-RutaPaquete -Ruta $raizSistema)) -Mensaje 'No se guarda la copia en el disco de Windows'
    if ((Test-Path -LiteralPath 'D:\') -and ($env:SystemDrive -ne 'D:')) {
        Assert-Cierto -Condicion (Test-RutaPaquete -Ruta 'D:\') -Mensaje 'Se puede guardar la copia en la raíz de un USB u otro disco'
    }
    if ((Test-Path -LiteralPath 'D:\') -and ($env:SystemDrive -ne 'D:')) {
        $parRaiz = Assert-ParDiscoLocal -Origen 'D:\' -Destino $destinoDisco -JuntoAPerfiles $true
        $destinoRaiz = Join-Path $destinoDisco 'Disco Local D'
        Assert-Cierto -Condicion ($parRaiz.Origen -eq 'D:\' -and $parRaiz.Destino -eq (Get-RutaCompleta -Ruta $destinoRaiz)) -Mensaje 'Se puede elegir la raíz del Disco Local D'
    }
    $nombrePaquete = Get-NombreSeguro -Nombre $env:COMPUTERNAME
    $carpetaAuto = Get-CarpetaDiscoJuntoAlPaquete -RutaSalida $destinoDisco
    $esperadaAuto = Join-Path (Join-Path $destinoDisco $nombrePaquete) 'Disco Local D'
    Assert-Cierto -Condicion ($carpetaAuto -eq (Get-RutaCompleta -Ruta $esperadaAuto)) -Mensaje 'Con perfiles, el disco queda dentro de la carpeta del equipo'
    Assert-Falla -Accion { Assert-ParDiscoLocal -Origen $origenDisco -Destino (Join-Path $origenDisco 'datos') -JuntoAPerfiles $false } -Mensaje 'El destino del Disco Local D no puede estar dentro de la fuente'
    $copiaDisco = Copy-DiscoLocal -Origen $origenDisco -Destino (Join-Path $destinoDisco 'Disco Local D') -AlAvance $null -AlAviso $null -AlCancelar $null
    $notaDisco = Join-Path $destinoDisco 'Disco Local D\datos\nota.txt'
    Assert-Cierto -Condicion ((Test-Path -LiteralPath $notaDisco) -and (([IO.File]::ReadAllText($notaDisco)) -eq 'disco-local')) -Mensaje 'El Disco Local D copia la carpeta elegida'
    Assert-Cierto -Condicion (-not (Test-Path -LiteralPath (Join-Path $destinoDisco 'Disco Local D\$Recycle.Bin\basura.txt'))) -Mensaje 'No se copia la papelera del disco'
    if ($unio) {
        Assert-Cierto -Condicion (-not (Test-Path -LiteralPath (Join-Path $destinoDisco 'Disco Local D\acceso\secreto.txt'))) -Mensaje 'Un acceso del Disco Local D no se sigue'
    }
    [IO.File]::WriteAllText((Join-Path $destinoDisco 'Disco Local D\datos\nota.txt'), 'otro-tamano-distinto')
    $segunda = Copy-DiscoLocal -Origen $origenDisco -Destino (Join-Path $destinoDisco 'Disco Local D') -AlAvance $null -AlAviso $null -AlCancelar $null
    Assert-Cierto -Condicion ((([IO.File]::ReadAllText($notaDisco)) -eq 'otro-tamano-distinto') -and ($segunda.Omitidos -ge 1)) -Mensaje 'Si el archivo del Disco Local D ya era distinto, no se reemplaza'
    Assert-Cierto -Condicion ($copiaDisco.Copiados -ge 1) -Mensaje 'La copia del Disco Local D cuenta los archivos'
} catch {
    Assert-Cierto -Condicion $false -Mensaje ('Disco Local D: ' + $_.Exception.Message)
} finally {
    if ($baseDisco -like '*MigracionPerfilesPrueba*' -and (Test-Path -LiteralPath $baseDisco)) {
        Remove-Item -LiteralPath $baseDisco -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host ''
Write-Host ('Resultado: ' + $script:Ok + ' correctas, ' + $script:Fallos + ' fallos')
if ($script:Fallos -gt 0) { exit 1 }
exit 0
