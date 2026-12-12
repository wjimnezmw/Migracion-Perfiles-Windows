# Migración de perfiles de Windows.
# Copia Escritorio, Documentos, Descargas, Imágenes, Música y Vídeos.
# No usa internet, no borra el equipo antiguo y no copia contraseñas ni programas.
param(
    [string]$Accion = '',
    [string]$Salida = '',
    [string]$Paquete = '',
    [string]$Usuarios = '',
    [switch]$Confirmo,
    [switch]$ConfirmoMismoEquipo
)

$ErrorActionPreference = 'Stop'
# Al cambiar este número, anota la versión al final de Notas_de_version.md.
$script:VersionHerramienta = '2.0.8'
$script:RaizHerramienta = Split-Path -Parent $MyInvocation.MyCommand.Path

function Hide-ConsolaDeArranque {
    try {
        if (-not ('ConsolaNativa' -as [type])) {
            Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public static class ConsolaNativa { [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow(); [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow); }'
        }
        $ventana = [ConsolaNativa]::GetConsoleWindow()
        if ($ventana -ne [IntPtr]::Zero) { [void][ConsolaNativa]::ShowWindow($ventana, 0) }
    } catch { }
}

if ([string]::IsNullOrEmpty($Accion.Trim())) {
    Hide-ConsolaDeArranque
}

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

function Write-Uso {
    Write-Host 'Uso:'
    Write-Host '  Inventario de este equipo:'
    Write-Host '    MigracionPerfiles.ps1 -Accion Inventario'
    Write-Host '  Copiar las cuentas del dominio (primero muestra el plan, no copia):'
    Write-Host '    MigracionPerfiles.ps1 -Accion Exportar -Salida E:\CopiaPerfiles -Usuarios *'
    Write-Host '  Hacer la copia de verdad:'
    Write-Host '    MigracionPerfiles.ps1 -Accion Exportar -Salida E:\CopiaPerfiles -Usuarios * -Confirmo'
    Write-Host '  Preparar el equipo nuevo:'
    Write-Host '    MigracionPerfiles.ps1 -Accion Importar -Paquete E:\CopiaPerfiles -Usuarios * -Confirmo'
    Write-Host 'Sin parámetros se abre la ventana.'
}

function Get-PerfilesPorTexto {
    param([string]$Texto)
    $inv = Get-PerfilesEquipo
    $elegidos = New-Object System.Collections.ArrayList
    if ($Texto.Trim() -eq '*') {
        foreach ($perfil in @($inv.Usuarios)) {
            if ($perfil.EsDominio) { [void]$elegidos.Add($perfil) }
        }
        return ,$elegidos
    }
    foreach ($parte in $Texto.Split(',')) {
        $buscado = $parte.Trim()
        if ($buscado -eq '') { continue }
        $hallado = $null
        foreach ($perfil in @($inv.Usuarios)) {
            if ($perfil.Usuario.ToLowerInvariant() -eq $buscado.ToLowerInvariant()) { $hallado = $perfil; break }
        }
        if (-not $hallado) { throw ('No está el perfil de ' + $buscado + ' en este equipo.') }
        [void]$elegidos.Add($hallado)
    }
    return ,$elegidos
}

$accionNormalizada = $Accion.Trim().ToLowerInvariant()
if ($accionNormalizada -eq '') {
    if ([Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') {
        $exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $lista = @('-NoProfile', '-STA', '-WindowStyle', 'Hidden', '-ExecutionPolicy', 'Bypass', '-File', $MyInvocation.MyCommand.Path)
        $proceso = Start-Process -FilePath $exe -ArgumentList $lista -Wait -PassThru -WindowStyle Hidden
        exit $proceso.ExitCode
    }
    Show-Ventana
    exit 0
}

try {
    if ($accionNormalizada -eq 'inventario') {
        $union = Get-UnionDelEquipo
        $inv = Get-PerfilesEquipo
        Write-Host ('Equipo: ' + $env:COMPUTERNAME)
        if ($union.EsDominio) { Write-Host ('Dominio: ' + $union.Nombre) } else { Write-Host 'Dominio: no unido' }
        if (Test-EsAdministrador) { Write-Host 'Administrador: sí' } else { Write-Host 'Administrador: no' }
        foreach ($perfil in @($inv.Usuarios)) {
            $tipo = 'local'
            if ($perfil.EsDominio) { $tipo = 'dominio' }
            $marca = ''
            if (-not $perfil.Confirmada) { $marca = ' (cuenta no confirmada)' }
            Write-Host ($perfil.Dominio + '\' + $perfil.Usuario + '  ' + $tipo + '  ' + $perfil.Ruta + $marca)
        }
        Write-Host ('Total: ' + $inv.Usuarios.Count)
        exit 0
    }

    if ($accionNormalizada -eq 'exportar') {
        if ([string]::IsNullOrEmpty($Salida) -or [string]::IsNullOrEmpty($Usuarios)) {
            Write-Uso
            exit 2
        }
        $elegidos = @(Get-PerfilesPorTexto -Texto $Usuarios)
        if ($elegidos.Count -eq 0) { throw 'No hay cuentas de dominio para copiar.' }
        foreach ($perfil in $elegidos) {
            Write-Host ('Incluida: ' + $perfil.Dominio + '\' + $perfil.Usuario)
        }
        if (-not $Confirmo) {
            Write-Host 'No se copió nada. Agrega -Confirmo para hacer la copia.'
            exit 2
        }
        $resultado = Export-Paquete -RutaSalida $Salida -Perfiles $elegidos -AlAviso { param($linea) Write-Host $linea } -AlAvance { param($p, $m) Write-Host ($p.ToString() + '% ' + $m) }
        if ($resultado.Cancelado) { exit 1 }
        Write-Host ('Copia guardada en ' + $resultado.Ruta)
        exit 0
    }

    if ($accionNormalizada -eq 'importar') {
        if ([string]::IsNullOrEmpty($Paquete) -or [string]::IsNullOrEmpty($Usuarios)) {
            Write-Uso
            exit 2
        }
        $carpeta = Resolve-CarpetaPaquete -RutaElegida $Paquete
        $datos = Read-DatosMigracion -RutaXml (Join-Path $carpeta 'DatosMigracion.xml')
        $sids = New-Object System.Collections.ArrayList
        foreach ($usuario in @($datos.Usuarios)) {
            $incluye = $false
            if ($Usuarios.Trim() -eq '*') { $incluye = $true }
            else {
                foreach ($parte in $Usuarios.Split(',')) {
                    if ($parte.Trim().ToLowerInvariant() -eq $usuario.Usuario.ToLowerInvariant()) { $incluye = $true }
                }
            }
            if ($incluye) {
                Write-Host ('Incluida: ' + $usuario.Dominio + '\' + $usuario.Usuario)
                [void]$sids.Add([string]$usuario.Sid)
            }
        }
        if ($sids.Count -eq 0) { throw 'Ninguna persona de la copia coincide con lo pedido.' }
        if (-not $Confirmo) {
            Write-Host 'No se preparó ningún perfil. Agrega -Confirmo para hacerlo.'
            exit 2
        }
        if ($datos.Equipo -eq $env:COMPUTERNAME -and -not $ConfirmoMismoEquipo) {
            Write-Host 'Esta copia salió de este mismo equipo. Si de verdad quieres prepararla aquí, agrega -ConfirmoMismoEquipo.'
            exit 2
        }
        $resultado = Import-Paquete -RutaPaquete $carpeta -Sids $sids -AlAviso { param($linea) Write-Host $linea } -AlAvance { param($p, $m) Write-Host ($p.ToString() + '% ' + $m) }
        if ($resultado.Cancelado) { exit 1 }
        Write-Host 'Perfiles preparados.'
        exit 0
    }

    Write-Uso
    exit 2
} catch {
    Write-Host $_.Exception.Message
    exit 1
}
