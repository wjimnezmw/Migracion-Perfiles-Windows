# Llama al inventario que viaja dentro de esta misma carpeta.
# Los informes quedan en Reportes, junto al programa.

function Test-EsWindows7 {
    try {
        $clave = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
        $mayor = $clave.CurrentMajorVersionNumber
        if ($null -ne $mayor -and [int]$mayor -ge 10) { return $false }
        $nombre = [string]$clave.ProductName
        if ($nombre -match 'Windows 7') { return $true }
        if ([string]$clave.CurrentVersion -eq '6.1') { return $true }
    } catch { }
    $version = [Environment]::OSVersion.Version
    return ($version.Major -eq 6 -and $version.Minor -eq 1)
}

function Get-NombreScriptInventario {
    param([bool]$Comparador)
    if ($Comparador) { return 'Comparador.ps1' }
    if (Test-EsWindows7) { return 'Inventario_Win7.ps1' }
    return 'Inventario_Win10_11.ps1'
}

function Get-ArchivoDeInventario {
    param([string]$Nombre)
    $permitido = ($Nombre -eq 'Inventario_Win7.ps1' -or $Nombre -eq 'Inventario_Win10_11.ps1' -or $Nombre -eq 'Comparador.ps1')
    if (-not $permitido) { throw 'Ese inventario no forma parte del programa.' }
    if ([string]::IsNullOrEmpty($script:RaizHerramienta)) { throw 'No está la carpeta del programa.' }
    $carpeta = Join-Path $script:RaizHerramienta 'Inventario'
    $ruta = Join-Path $carpeta $Nombre
    if (-not (Test-Path -LiteralPath $ruta)) { throw 'No está el inventario dentro de la carpeta del programa.' }
    $completa = Get-RutaCompleta -Ruta $ruta
    $raiz = Get-RutaCompleta -Ruta $carpeta
    $prefijo = $raiz.TrimEnd('\') + '\'
    if (-not $completa.StartsWith($prefijo, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Ese inventario no forma parte del programa.'
    }
    return $completa
}

function Get-CarpetaReportesDeInventario {
    if ([string]::IsNullOrEmpty($script:RaizHerramienta)) { throw 'No está la carpeta del programa.' }
    $destino = Join-Path $script:RaizHerramienta 'Reportes'
    if (-not (Test-Path -LiteralPath $destino)) {
        New-Item -ItemType Directory -Path $destino | Out-Null
    }
    $completa = Get-RutaCompleta -Ruta $destino
    if (Test-HayReparseEnCadena -Ruta $completa) { throw 'La carpeta de informes no puede ser un acceso a otro lugar.' }
    $raiz = Get-RutaCompleta -Ruta $script:RaizHerramienta
    $prefijo = $raiz.TrimEnd('\') + '\'
    if (-not $completa.StartsWith($prefijo, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'La carpeta de informes quedó fuera del programa.'
    }
    return $completa
}

function Get-CarpetaInventarioDePaquete {
    param([string]$RutaPaquete)
    if ([string]::IsNullOrEmpty($RutaPaquete)) { throw 'No está la carpeta de la copia.' }
    $paquete = ''
    try { $paquete = Get-RutaCompleta -Ruta $RutaPaquete } catch { throw 'No se pudo abrir la carpeta de la copia.' }
    if (Test-RutaDeSistema -RutaCompleta $paquete) { throw 'No se puede guardar el inventario en una carpeta de Windows.' }
    if (Test-HayReparseEnCadena -Ruta $paquete) { throw 'La carpeta de la copia es un acceso a otro lugar.' }
    if (-not (Test-DirectorioReal -Ruta $paquete)) { throw 'No está la carpeta de la copia.' }
    $destino = Join-Path $paquete 'InventarioAPP'
    if (-not (Test-RutaExiste -Ruta $destino)) {
        New-DirectorioDeCopia -Ruta $destino
    }
    $completa = Get-RutaCompleta -Ruta $destino
    $prefijo = $paquete.TrimEnd('\') + '\'
    if (-not $completa.StartsWith($prefijo, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'La carpeta del inventario quedó fuera de la copia.'
    }
    if ((Split-Path -Leaf $completa) -ne 'InventarioAPP') { throw 'La carpeta del inventario no tiene el nombre esperado.' }
    if (Test-HayReparseEnCadena -Ruta $completa) { throw 'La carpeta del inventario no puede ser un acceso a otro lugar.' }
    return $completa
}

function Start-InventarioDesdeVentana {
    param(
        [bool]$Comparador,
        [string]$RutaPaquete = ''
    )
    $nombre = Get-NombreScriptInventario -Comparador $Comparador
    $scriptInv = Get-ArchivoDeInventario -Nombre $nombre
    $reportes = ''
    if ((-not $Comparador) -and -not [string]::IsNullOrEmpty($RutaPaquete)) {
        $reportes = Get-CarpetaInventarioDePaquete -RutaPaquete $RutaPaquete
    } else {
        $reportes = Get-CarpetaReportesDeInventario
    }
    if ($reportes.IndexOf('"') -ge 0) { throw 'La carpeta del inventario tiene un nombre que no se puede usar.' }
    $trabajo = Join-Path $env:TEMP ('MigracionInventario_' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $trabajo | Out-Null
    $copia = Join-Path $trabajo $nombre
    [IO.File]::Copy($scriptInv, $copia, $true)
    $exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $argumentos = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $copia + '" -OutputDir "' + $reportes + '"'
    Start-Process -FilePath $exe -ArgumentList $argumentos -WindowStyle Hidden | Out-Null
    if ($Comparador) {
        Add-LineaPantalla ('Comparador en marcha. Se abre en el navegador y deja una ventana propia: ciérrala cuando termines. Los informes quedan en ' + $reportes)
    } else {
        Add-LineaPantalla ('Inventario en marcha. No abre consola. El informe se abre al terminar y queda en ' + $reportes)
    }
}
