# Copia de las seis carpetas. No borra el origen y no sigue accesos a otras carpetas.
$ErrorActionPreference = 'Stop'

function Update-Avance {
    param($AlAvance, [int]$Porcentaje, [string]$Mensaje, [int]$PorcentajeArchivo = -1)
    if (-not $AlAvance) { return }
    if ($Porcentaje -lt 0) { $Porcentaje = 0 }
    if ($Porcentaje -gt 100) { $Porcentaje = 100 }
    if ($PorcentajeArchivo -lt -1) { $PorcentajeArchivo = -1 }
    if ($PorcentajeArchivo -gt 100) { $PorcentajeArchivo = 100 }
    & $AlAvance $Porcentaje $Mensaje $PorcentajeArchivo
}

function Get-PorcentajeCopia {
    param([int64]$Parte, [int64]$Total)
    if ($Total -le 0) { return 0 }
    if ($Parte -le 0) { return 0 }
    if ($Parte -ge $Total) { return 100 }
    return [int](($Parte * 100) / $Total)
}

function Get-PorcentajeTotalDePerfiles {
    param(
        [int]$Indice,
        [int]$Cantidad,
        [int64]$HechoEnPerfil,
        [int64]$TotalPerfil
    )
    if ($Cantidad -le 0) { return 0 }
    if ($Indice -lt 0) { $Indice = 0 }
    if ($Indice -ge $Cantidad) { $Indice = $Cantidad - 1 }
    $dentro = 0
    if ($TotalPerfil -gt 0) {
        $dentro = Get-PorcentajeCopia -Parte $HechoEnPerfil -Total $TotalPerfil
    }
    $pct = [int]((($Indice * 100) + $dentro) / $Cantidad)
    if ($pct -lt 0) { $pct = 0 }
    if ($pct -gt 100) { $pct = 100 }
    return $pct
}

function Get-PorcentajeTotalAvance {
    param([int64]$HechoGlobal)
    $ctx = $script:ContextoAvance
    if (-not $ctx) { return $null }
    $cantidad = 0
    try { $cantidad = [int]$ctx.Cantidad } catch { $cantidad = 0 }
    if ($cantidad -le 0) { return $null }
    $base = [int64]0
    $totalPerfil = [int64]0
    $indice = 0
    try { $base = [int64]$ctx.Base } catch { $base = [int64]0 }
    try { $totalPerfil = [int64]$ctx.TotalPerfil } catch { $totalPerfil = [int64]0 }
    try { $indice = [int]$ctx.Indice } catch { $indice = 0 }
    $enPerfil = $HechoGlobal - $base
    if ($enPerfil -lt 0) { $enPerfil = [int64]0 }
    return Get-PorcentajeTotalDePerfiles -Indice $indice -Cantidad $cantidad -HechoEnPerfil $enPerfil -TotalPerfil $totalPerfil
}

function Update-AvanceCopia {
    param(
        $AlAvance,
        [int64]$Hecho,
        [int64]$Total,
        [int64]$Leidos,
        [int64]$Tamano,
        [string]$Nombre,
        [switch]$Comprobando
    )
    if (-not $AlAvance) { return }
    $delArchivo = Get-PorcentajeCopia -Parte $Leidos -Total $Tamano
    $suma = $Hecho + $Leidos
    if ($Comprobando) {
        $suma = $Hecho
        if ($Tamano -gt 0) { $suma = $Hecho + $Tamano }
    }
    $totalPct = Get-PorcentajeTotalAvance -HechoGlobal $suma
    if ($null -eq $totalPct) { $totalPct = Get-PorcentajeCopia -Parte $suma -Total $Total }
    $medio = 'archivo ' + $delArchivo.ToString() + '%'
    if ($Comprobando) { $medio = 'comprobando ' + $delArchivo.ToString() + '%' }
    $texto = 'Total ' + $totalPct.ToString() + '% · ' + $medio + ' · ' + $Nombre
    Update-Avance -AlAvance $AlAvance -Porcentaje $totalPct -PorcentajeArchivo $delArchivo -Mensaje $texto
}

function Update-AvanceArchivoListo {
    param($AlAvance, [int64]$Hecho, [int64]$Total, [string]$Nombre)
    $pct = Get-PorcentajeTotalAvance -HechoGlobal $Hecho
    if ($null -eq $pct) { $pct = Get-PorcentajeCopia -Parte $Hecho -Total $Total }
    Update-Avance -AlAvance $AlAvance -Porcentaje $pct -PorcentajeArchivo 100 -Mensaje ('Total ' + $pct.ToString() + '% · archivo 100% · ' + $Nombre)
}

function Add-AvisoCopia {
    param($Lista, [string]$Texto, [string]$RutaRegistro, $AlAviso)
    if ($Lista -and $Lista.Count -lt 200) { [void]$Lista.Add($Texto) }
    $linea = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '  ' + $Texto
    if ($RutaRegistro) { Add-TextoArchivo -Ruta $RutaRegistro -Linea $linea }
    if ($AlAviso) { & $AlAviso $linea }
}

function Get-AliasDeCarpeta {
    param([string]$Nombre)
    switch ($Nombre) {
        'Desktop'   { return @('Desktop', 'Escritorio') }
        'Documents' { return @('Documents', 'Documentos', 'Mis documentos') }
        'Downloads' { return @('Downloads', 'Descargas') }
        'Pictures'  { return @('Pictures', 'Imágenes', 'Imagenes', 'Mis imágenes', 'Mis imagenes') }
        'Music'     { return @('Music', 'Música', 'Musica', 'Mi música', 'Mi musica') }
        'Videos'    { return @('Videos', 'Vídeos', 'Mis vídeos', 'Mis videos') }
        default     { return @() }
    }
}

function Get-NombreLogicoDeCarpeta {
    param([string]$Nombre)
    if ([string]::IsNullOrEmpty($Nombre)) { return '' }
    foreach ($logico in @(Get-CarpetasPermitidas)) {
        foreach ($alias in @(Get-AliasDeCarpeta -Nombre $logico)) {
            $aliasTexto = [string]$alias
            if ($aliasTexto.Equals($Nombre, [StringComparison]::OrdinalIgnoreCase)) { return $logico }
        }
    }
    return ''
}

function Test-RutaBajoUsuariosDeWindows {
    param([string]$RutaCompleta)
    if ([string]::IsNullOrEmpty($RutaCompleta)) { return $false }
    $raizSistema = ''
    try { $raizSistema = [IO.Path]::GetPathRoot((Get-RutaCompleta -Ruta $env:SystemRoot)) } catch { return $false }
    if ([string]::IsNullOrEmpty($raizSistema)) { return $false }
    $unidad = $raizSistema.TrimEnd('\')
    $marcas = @(
        ($unidad + '\Users'),
        ($unidad + '\Documents and Settings')
    )
    $limpia = $RutaCompleta.TrimEnd('\')
    foreach ($marca in $marcas) {
        if ($limpia.Equals($marca, [StringComparison]::OrdinalIgnoreCase)) { return $true }
        if ($RutaCompleta.StartsWith($marca + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

function Get-MotivoRutaExterna {
    param([string]$RutaCompleta)
    if ([string]::IsNullOrEmpty($RutaCompleta) -or $RutaCompleta.StartsWith('\\')) {
        return 'Elige una carpeta de un disco de este equipo.'
    }
    if (Test-RutaDeSistema -RutaCompleta $RutaCompleta) {
        return 'Esa carpeta es de Windows y no se puede usar.'
    }
    $raiz = ''
    try { $raiz = [IO.Path]::GetPathRoot($RutaCompleta) } catch { $raiz = '' }
    if ([string]::IsNullOrEmpty($raiz) -or $RutaCompleta.TrimEnd('\') -eq $raiz.TrimEnd('\')) {
        return 'Elige la carpeta de la persona, no el disco completo.'
    }
    if (Test-RutaBajoUsuariosDeWindows -RutaCompleta $RutaCompleta) {
        return 'Esa carpeta está en Usuarios. Elige la carpeta del otro disco, donde están Escritorio y Documentos.'
    }
    if (Test-HayReparseEnCadena -Ruta $RutaCompleta) {
        return 'Esa carpeta es un acceso a otro lugar. Elige la carpeta real.'
    }
    if (-not (Test-DirectorioReal -Ruta $RutaCompleta)) {
        return 'Esa ruta no es una carpeta.'
    }
    return ''
}

function Get-CarpetasEnRutaElegida {
    param([string]$Ruta)
    if ([string]::IsNullOrEmpty($Ruta) -or $Ruta.StartsWith('\\')) {
        throw 'Elige una carpeta de un disco de este equipo.'
    }
    $completa = ''
    try { $completa = Get-RutaCompleta -Ruta $Ruta } catch { throw 'No se pudo abrir esa carpeta.' }
    $motivo = Get-MotivoRutaExterna -RutaCompleta $completa
    if (-not [string]::IsNullOrEmpty($motivo)) { throw $motivo }
    $base = $completa
    $hoja = Split-Path -Leaf $completa
    $logicaHoja = Get-NombreLogicoDeCarpeta -Nombre $hoja
    $padre = Split-Path -Parent $completa
    $sube = $false
    if (-not [string]::IsNullOrEmpty($logicaHoja) -and -not [string]::IsNullOrEmpty($padre)) {
        $motivoPadre = Get-MotivoRutaExterna -RutaCompleta $padre
        if ([string]::IsNullOrEmpty($motivoPadre)) {
            $base = $padre
            $sube = $true
        }
    }
    $halladas = New-Object System.Collections.ArrayList
    $vistas = New-Object System.Collections.Hashtable
    if (-not [string]::IsNullOrEmpty($logicaHoja) -and -not $sube) {
        $vistas[$logicaHoja] = $completa
        [void]$halladas.Add($logicaHoja)
    } else {
        foreach ($logico in @(Get-CarpetasPermitidas)) {
            foreach ($alias in @(Get-AliasDeCarpeta -Nombre $logico)) {
                if ($vistas.ContainsKey($logico)) { break }
                $candidato = Join-Path $base $alias
                if (-not (Test-DirectorioReal -Ruta $candidato)) { continue }
                $real = ''
                try { $real = Get-RutaCompleta -Ruta $candidato } catch { continue }
                $prefijo = $base.TrimEnd('\') + '\'
                if (-not $real.StartsWith($prefijo, [StringComparison]::OrdinalIgnoreCase)) { continue }
                $vistas[$logico] = $real
                [void]$halladas.Add($logico)
            }
        }
    }
    if ($halladas.Count -eq 0) {
        throw 'En esa carpeta no están Escritorio, Documentos, Descargas, Imágenes, Música ni Vídeos.'
    }
    return @{ Ruta = $base; Carpetas = $halladas; Rutas = $vistas }
}

function New-DirectorioDeCopia {
    param([string]$Ruta)
    if ([string]::IsNullOrEmpty($Ruta)) { return }
    $larga = Add-PrefijoLargo -Ruta $Ruta
    if ([IO.Directory]::Exists($larga)) { return }
    [IO.Directory]::CreateDirectory($larga) | Out-Null
}

function Test-DirectorioReal {
    param([string]$Ruta)
    if ([string]::IsNullOrEmpty($Ruta)) { return $false }
    if (-not (Test-RutaExiste -Ruta $Ruta)) { return $false }
    try {
        $atributos = [IO.File]::GetAttributes((Add-PrefijoLargo -Ruta $Ruta))
    } catch {
        return $false
    }
    $esDir = ($atributos -band [IO.FileAttributes]::Directory) -ne 0
    $esUnion = ($atributos -band [IO.FileAttributes]::ReparsePoint) -ne 0
    return ($esDir -and -not $esUnion)
}

function Resolve-CarpetaReal {
    param([string]$Ruta)
    if ([string]::IsNullOrEmpty($Ruta) -or -not (Test-RutaExiste -Ruta $Ruta)) { return '' }
    try {
        $atributos = [IO.File]::GetAttributes((Add-PrefijoLargo -Ruta $Ruta))
    } catch {
        return ''
    }
    $esDir = ($atributos -band [IO.FileAttributes]::Directory) -ne 0
    if (-not $esDir) { return '' }
    $esUnion = ($atributos -band [IO.FileAttributes]::ReparsePoint) -ne 0
    if (-not $esUnion) { return (Get-RutaCompleta -Ruta $Ruta) }
    $destino = Get-DestinoDeUnion -Ruta $Ruta
    if ([string]::IsNullOrEmpty($destino)) { return '' }
    if ($destino.StartsWith('\\')) { return '' }
    try { $destino = Get-RutaCompleta -Ruta $destino } catch { return '' }
    if (-not (Test-DirectorioReal -Ruta $destino)) { return '' }
    return $destino
}

function Test-RutaDeDatosUsuario {
    param(
        [string]$RutaPerfil,
        [string]$Ruta
    )
    if ([string]::IsNullOrEmpty($Ruta) -or $Ruta.StartsWith('\\')) { return $false }
    $completa = ''
    try { $completa = Get-RutaCompleta -Ruta $Ruta } catch { return $false }
    if (Test-RutaDeSistema -RutaCompleta $completa) { return $false }
    $raiz = [IO.Path]::GetPathRoot($completa)
    if ([string]::IsNullOrEmpty($raiz) -or $completa.TrimEnd('\') -eq $raiz.TrimEnd('\')) { return $false }
    $carpeta = $completa
    if (-not (Test-DirectorioReal -Ruta $completa)) {
        if (-not (Test-RutaExiste -Ruta $completa)) { return $false }
        try { $atributosArchivo = [IO.File]::GetAttributes((Add-PrefijoLargo -Ruta $completa)) } catch { return $false }
        if (($atributosArchivo -band [IO.FileAttributes]::Directory) -or ($atributosArchivo -band [IO.FileAttributes]::ReparsePoint)) { return $false }
        $carpeta = Split-Path -Parent $completa
        if (-not (Test-DirectorioReal -Ruta $carpeta)) { return $false }
    }
    $perfil = Get-RutaCompleta -Ruta $RutaPerfil
    $prefijo = $perfil + '\'
    if ($carpeta.StartsWith($prefijo, [StringComparison]::OrdinalIgnoreCase)) {
        $resto = $carpeta.Substring($prefijo.Length)
        $primera = $resto.Split('\')[0]
        $baja = $primera.ToLowerInvariant()
        $privadas = @('appdata', 'application data', 'local settings', 'cookies', 'nethood', 'printhood', 'recent', 'sendto', 'start menu', 'templates', 'ntuser.dat')
        foreach ($item in $privadas) {
            if ($baja -eq $item) { return $false }
        }
        return $true
    }
    if ($completa.IndexOf('\Users\', [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $false }
    return $true
}

function Get-CarpetaDeArchivoNotes {
    param(
        [string]$RutaPerfil,
        [string[]]$Segmentos
    )
    if (-not $Segmentos -or $Segmentos.Count -eq 0) { return '' }
    $perfil = ''
    try { $perfil = Get-RutaCompleta -Ruta $RutaPerfil } catch { return '' }
    $actual = $perfil
    foreach ($segmento in @($Segmentos)) {
        if (-not (Test-SegmentoSimple -Nombre ([string]$segmento))) { return '' }
        $actual = Join-Path $actual ([string]$segmento)
        $completa = ''
        try { $completa = Get-RutaCompleta -Ruta $actual } catch { return '' }
        $prefijo = $perfil + '\'
        if (-not $completa.StartsWith($prefijo, [StringComparison]::OrdinalIgnoreCase)) { return '' }
        $atributos = [IO.FileAttributes]::Normal
        try { $atributos = [IO.File]::GetAttributes((Add-PrefijoLargo -Ruta $completa)) } catch { return '' }
        if ($atributos -band [IO.FileAttributes]::ReparsePoint) { return '' }
        if (-not ($atributos -band [IO.FileAttributes]::Directory)) { return '' }
        $actual = $completa
    }
    $esperada = $perfil + '\' + ([string]::Join('\', @($Segmentos)))
    if (-not $actual.Equals($esperada, [StringComparison]::OrdinalIgnoreCase)) { return '' }
    return $actual
}

function Test-OrigenDeArchivoNotes {
    param(
        [string]$RutaPerfil,
        [string]$Ruta
    )
    if ([string]::IsNullOrEmpty($Ruta)) { return $false }
    $completa = ''
    try { $completa = Get-RutaCompleta -Ruta $Ruta } catch { return $false }
    $raices = @(
        @('AppData', 'Local', 'HCL', 'Notes', 'Data', 'archive'),
        @('AppData', 'Local', 'IBM', 'Notes', 'Data', 'archive')
    )
    foreach ($segmentos in $raices) {
        $raiz = Get-CarpetaDeArchivoNotes -RutaPerfil $RutaPerfil -Segmentos $segmentos
        if ([string]::IsNullOrEmpty($raiz)) { continue }
        if ($completa.StartsWith($raiz + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

function Get-RaicesDeCarpeta {
    param(
        [string]$RutaPerfil,
        [string]$Nombre,
        $RutasRegistro
    )
    $raices = New-Object System.Collections.ArrayList
    $vistas = New-Object System.Collections.Hashtable
    $candidatos = New-Object System.Collections.ArrayList
    foreach ($alias in @(Get-AliasDeCarpeta -Nombre $Nombre)) {
        [void]$candidatos.Add((Join-Path $RutaPerfil $alias))
    }
    $listado = Get-ListadoDirectorio -Ruta $RutaPerfil
    if ($listado.StartsWith('OK')) {
        $lineasPerfil = $listado.Split([char[]]@(10), [StringSplitOptions]::RemoveEmptyEntries)
        foreach ($lineaPerfil in @($lineasPerfil)) {
            if ($lineaPerfil -eq 'OK') { continue }
            $trozos = $lineaPerfil.Split([char[]]@(9), 3)
            if ($trozos.Length -lt 3) { continue }
            $atributosPerfil = [uint32]$trozos[0]
            $esDirPerfil = ($atributosPerfil -band 16) -ne 0
            if (-not $esDirPerfil) { continue }
            $nombrePerfil = $trozos[2].TrimEnd([char]13)
            if ($nombrePerfil -notmatch '^OneDrive( - .+)?$') { continue }
            foreach ($alias in @(Get-AliasDeCarpeta -Nombre $Nombre)) {
                [void]$candidatos.Add((Join-Path (Join-Path $RutaPerfil $nombrePerfil) $alias))
            }
        }
    }
    if ($RutasRegistro -and $RutasRegistro.ContainsKey($Nombre)) {
        [void]$candidatos.Add([string]$RutasRegistro[$Nombre])
    }
    $perfilCompleto = Get-RutaCompleta -Ruta $RutaPerfil
    $prefijoPerfil = $perfilCompleto + '\'
    foreach ($candidato in @($candidatos)) {
        $real = ''
        if ([string]::IsNullOrEmpty($candidato) -or $candidato.StartsWith('\\')) { continue }
        $candidatoCompleto = ''
        try { $candidatoCompleto = Get-RutaCompleta -Ruta $candidato } catch { continue }
        $dentro = $candidatoCompleto.StartsWith($prefijoPerfil, [StringComparison]::OrdinalIgnoreCase)
        if ($dentro) {
            $real = Resolve-CarpetaReal -Ruta $candidatoCompleto
            if ([string]::IsNullOrEmpty($real) -or -not $real.StartsWith($prefijoPerfil, [StringComparison]::OrdinalIgnoreCase)) { continue }
            if (-not (Test-RutaDeDatosUsuario -RutaPerfil $RutaPerfil -Ruta $real)) { continue }
        } elseif (Test-RutaDeDatosUsuario -RutaPerfil $RutaPerfil -Ruta $candidatoCompleto) {
            $real = $candidatoCompleto
        }
        if ([string]::IsNullOrEmpty($real)) { continue }
        $clave = $real.ToLowerInvariant()
        if ($vistas.ContainsKey($clave)) { continue }
        $vistas[$clave] = $true
        [void]$raices.Add($real)
    }
    return $raices
}

function Get-TextoHiveDelPerfil {
    param([string]$RutaPerfil)
    $hive = Join-Path $RutaPerfil 'NTUSER.DAT'
    if (-not (Test-Path -LiteralPath $hive)) { return '' }
    $directorio = 'C:\ProgramData\MigracionPerfiles\Temporal'
    if (Test-Path -LiteralPath $directorio) {
        try {
            $atributos = [IO.File]::GetAttributes($directorio)
            if ($atributos -band [IO.FileAttributes]::ReparsePoint) { return '' }
        } catch { return '' }
    } else {
        try { New-Item -ItemType Directory -Path $directorio | Out-Null } catch { return '' }
    }
    $temporal = Join-Path $directorio ([guid]::NewGuid().ToString('N') + '.dat')
    $texto = ''
    try {
        $texto = Get-CarpetasShellDeHive -RutaHive $hive -RutaTemporal $temporal
    } finally {
        if (Test-Path -LiteralPath $temporal) {
            try { [IO.File]::Delete($temporal) } catch { }
        }
        foreach ($extra in @('.LOG', '.LOG1', '.LOG2')) {
            $lado = $temporal + $extra
            if (Test-Path -LiteralPath $lado) {
                try { [IO.File]::Delete($lado) } catch { }
            }
        }
    }
    return $texto
}

function Get-RutasShellDelPerfil {
    param([string]$RutaPerfil)
    $mapa = New-Object System.Collections.Hashtable
    $texto = Get-TextoHiveDelPerfil -RutaPerfil $RutaPerfil
    if ([string]::IsNullOrEmpty($texto)) { return $mapa }
    $perfil = ''
    try { $perfil = Get-RutaCompleta -Ruta $RutaPerfil } catch { return $mapa }
    foreach ($linea in @($texto.Split([char[]]@(10), [StringSplitOptions]::RemoveEmptyEntries))) {
        $limpia = $linea.TrimEnd([char]13)
        $corte = $limpia.IndexOf('|')
        if ($corte -lt 1) { continue }
        $logica = $limpia.Substring(0, $corte)
        $ruta = $limpia.Substring($corte + 1).Trim()
        if ($ruta.IndexOf('%USERPROFILE%', [StringComparison]::OrdinalIgnoreCase) -ge 0) {
            $ruta = $ruta.Replace('%USERPROFILE%', $perfil)
        }
        $conocida = $false
        foreach ($item in (Get-CarpetasPermitidas)) {
            if ($item -eq $logica) { $conocida = $true; break }
        }
        if (-not $conocida) { continue }
        if (-not $mapa.ContainsKey($logica)) { $mapa[$logica] = $ruta }
    }
    return $mapa
}

function Get-ConexionesDelPerfil {
    param(
        [string]$RutaPerfil,
        [string]$Sid
    )
    $unidades = New-Object System.Collections.ArrayList
    $vistas = New-Object System.Collections.Hashtable
    $texto = ''
    $viva = $false
    if (-not [string]::IsNullOrEmpty($Sid) -and (Test-SidDeUsuario -Sid $Sid)) {
        $texto = Get-ConexionesVivas -Sid $Sid
        if ($texto.StartsWith('V|')) { $viva = $true }
    }
    if (-not $viva) {
        $texto = Get-TextoHiveDelPerfil -RutaPerfil $RutaPerfil
    }
    if ([string]::IsNullOrEmpty($texto)) {
        return @{ Unidades = $unidades }
    }
    foreach ($linea in @($texto.Split([char[]]@(10), [StringSplitOptions]::RemoveEmptyEntries))) {
        $limpia = $linea.TrimEnd([char]13)
        if ($limpia.StartsWith('U|')) {
            $trozos = $limpia.Split([char[]]@('|'), 4)
            if ($trozos.Length -lt 4) { continue }
            $letra = $trozos[1].ToUpperInvariant()
            $rutaUnc = $trozos[2]
            $cuentaUnc = $trozos[3]
            if (-not (Test-LetraDeUnidad -Letra $letra)) { continue }
            if (-not (Test-RutaUnc -Ruta $rutaUnc)) { continue }
            if (-not (Test-CuentaDeConexion -Cuenta $cuentaUnc)) { $cuentaUnc = '' }
            $clave = 'U' + $letra
            if ($vistas.ContainsKey($clave)) { continue }
            $vistas[$clave] = $true
            [void]$unidades.Add(@{ Letra = $letra; Ruta = $rutaUnc; Cuenta = $cuentaUnc })
        }
    }
    return @{ Unidades = $unidades }
}

function Get-ListadoAtendiendoVentana {
    param(
        [string]$Ruta,
        $AlTick,
        $AlCancelar
    )
    return Get-ListadoDirectorio -Ruta $Ruta
}

function Add-ArchivosDeRaiz {
    param(
        [string]$NombreLogico,
        [string]$RaizReal,
        $Archivos,
        $VistosRutas,
        $Avisos,
        [ref]$Extra,
        [ref]$Vistos,
        $AlCancelar,
        $AlTick,
        [string]$PrefijoRelativo = '',
        [string]$SidDueno = ''
    )
    if (-not [string]::IsNullOrEmpty($PrefijoRelativo)) {
        foreach ($partePrefijo in @($PrefijoRelativo.Split('/'))) {
            if (-not (Test-SegmentoSimple -Nombre $partePrefijo)) { return }
        }
    }
    $raiz = Get-RutaCompleta -Ruta $RaizReal
    $prefijo = $raiz + '\'
    $pila = New-Object System.Collections.Stack
    $pila.Push('0|' + $PrefijoRelativo + '|' + $raiz)
    while ($pila.Count -gt 0) {
        if (Test-Cancelado $AlCancelar) { break }
        $marca = [string]$pila.Pop()
        $partesMarca = $marca.Split([char[]]@(124), 3)
        if ($partesMarca.Length -lt 3) { continue }
        $nivel = [int]$partesMarca[0]
        $relativa = $partesMarca[1]
        $actual = $partesMarca[2]
        if ($nivel -gt 80) {
            Add-AvisoLimitado -Lista $Avisos -Texto 'Hay carpetas demasiado anidadas y no se siguieron.' -Extra $Extra
            continue
        }
        $listado = Get-ListadoAtendiendoVentana -Ruta $actual -AlTick $AlTick -AlCancelar $AlCancelar
        if (([string]::IsNullOrEmpty($listado) -or $listado.StartsWith('ERR')) -and (Test-SidDeUsuario -Sid $SidDueno)) {
            try { [void](Grant-LecturaConservandoDueno -Ruta $actual -Sid $SidDueno) } catch { }
            $listado = Get-ListadoAtendiendoVentana -Ruta $actual -AlTick $AlTick -AlCancelar $AlCancelar
        }
        if ([string]::IsNullOrEmpty($listado) -or $listado.StartsWith('ERR')) {
            Add-AvisoLimitado -Lista $Avisos -Texto ('No se pudo revisar una carpeta de ' + (Get-NombreCarpetaVisible -Nombre $NombreLogico) + '.') -Extra $Extra
            continue
        }
        $lineas = $listado.Split([char[]]@(10), [StringSplitOptions]::RemoveEmptyEntries)
        foreach ($linea in @($lineas)) {
            if ($linea -eq 'OK') { continue }
            if ($Vistos.Value -gt 2000000) {
                Add-AvisoLimitado -Lista $Avisos -Texto 'Hay demasiados archivos y se detuvo la revisión.' -Extra $Extra
                break
            }
            $Vistos.Value++
            if ($Vistos.Value % 40 -eq 0) {
                if ($AlTick) { & $AlTick }
                if (Test-Cancelado $AlCancelar) { break }
            }
            $trozos = $linea.Split([char[]]@(9), 3)
            if ($trozos.Length -lt 3) { continue }
            $atributos = [uint32]0
            $tamano = [int64]0
            try {
                $atributos = [uint32]$trozos[0]
                $tamano = [int64]$trozos[1]
            } catch { continue }
            $nombre = $trozos[2].TrimEnd([char]13)
            if (-not (Test-SegmentoSimple -Nombre $nombre)) {
                Add-AvisoLimitado -Lista $Avisos -Texto ('Se omitió un archivo con un nombre no admitido: ' + $nombre) -Extra $Extra
                continue
            }
            $fisica = Join-Path $actual $nombre
            $completa = ''
            try { $completa = Get-RutaCompleta -Ruta $fisica } catch {
                Add-AvisoLimitado -Lista $Avisos -Texto ('No se pudo revisar ' + $nombre + '.') -Extra $Extra
                continue
            }
            if (-not $completa.StartsWith($prefijo, [StringComparison]::OrdinalIgnoreCase) -and -not $completa.Equals($raiz, [StringComparison]::OrdinalIgnoreCase)) {
                Add-AvisoLimitado -Lista $Avisos -Texto 'Se omitió un elemento que salía de la carpeta de la persona.' -Extra $Extra
                continue
            }
            $esDir = ($atributos -band 16) -ne 0
            $esUnion = ($atributos -band 1024) -ne 0
            if ($esDir) {
                if ($esUnion) {
                    Add-AvisoLimitado -Lista $Avisos -Texto 'Se omitió un acceso a otra carpeta.' -Extra $Extra
                    continue
                }
                $siguiente = $nombre
                if (-not [string]::IsNullOrEmpty($relativa)) { $siguiente = $relativa + '/' + $nombre }
                $pila.Push((([string]($nivel + 1)) + '|' + $siguiente + '|' + $completa))
                continue
            }
            if ($esUnion) {
                $etiqueta = [int64](Get-EtiquetaReparse -Ruta $completa)
                if ($etiqueta -lt 0) { $etiqueta += 4294967296 }
                if ($etiqueta -eq 2684354563 -or $etiqueta -eq 2684354572 -or $etiqueta -eq 2147483675) {
                    Add-AvisoLimitado -Lista $Avisos -Texto ('Se omitió un acceso a otra carpeta: ' + $nombre) -Extra $Extra
                    continue
                }
            }
            if (Test-ArchivoOmitido -Nombre $nombre) { continue }
            $rel = $NombreLogico + '/' + $nombre
            if (-not [string]::IsNullOrEmpty($relativa)) { $rel = $NombreLogico + '/' + $relativa + '/' + $nombre }
            if (-not (Test-RutaRelativaPermitida -Ruta $rel)) {
                Add-AvisoLimitado -Lista $Avisos -Texto ('Se omitió un archivo con un nombre no admitido: ' + $nombre) -Extra $Extra
                continue
            }
            if ((Test-IconoDeEscritorio -RutaRelativa $rel) -and ($rel -notlike 'Desktop/Archivados_HCLNotes/*')) { continue }
            if ($VistosRutas.ContainsKey($rel.ToLowerInvariant())) { continue }
            $VistosRutas[$rel.ToLowerInvariant()] = $true
            [void]$Archivos.Add(@{
                Ruta   = $rel
                Origen = $completa
                Bytes  = $tamano
            })
        }
    }
}

function Get-ArchivosDePerfil {
    param(
        [string]$RutaPerfil,
        $AlCancelar,
        $AlTick,
        [string]$SidDueno = '',
        [string]$RutaCarpetasExterna = ''
    )
    $archivos = New-Object System.Collections.ArrayList
    $carpetas = New-Object System.Collections.ArrayList
    $avisos = New-Object System.Collections.ArrayList
    $extra = 0
    $vistos = 0
    $rutasVistas = New-Object System.Collections.Hashtable
    $rutasRegistro = Get-RutasShellDelPerfil -RutaPerfil $RutaPerfil
    foreach ($nombreCarpeta in (Get-CarpetasPermitidas)) {
        if (Test-Cancelado $AlCancelar) { break }
        $raices = @(Get-RaicesDeCarpeta -RutaPerfil $RutaPerfil -Nombre $nombreCarpeta -RutasRegistro $rutasRegistro)
        if ($raices.Count -eq 0) { continue }
        [void]$carpetas.Add($nombreCarpeta)
        foreach ($raizCarpeta in @($raices)) {
            Add-ArchivosDeRaiz -NombreLogico $nombreCarpeta -RaizReal $raizCarpeta -Archivos $archivos -VistosRutas $rutasVistas -Avisos $avisos -Extra ([ref]$extra) -Vistos ([ref]$vistos) -AlCancelar $AlCancelar -AlTick $AlTick -SidDueno $SidDueno
        }
    }
    if (-not [string]::IsNullOrEmpty($RutaCarpetasExterna)) {
        $elegida = Get-CarpetasEnRutaElegida -Ruta $RutaCarpetasExterna
        foreach ($nombreExterno in @($elegida.Carpetas)) {
            if (Test-Cancelado $AlCancelar) { break }
            $yaEsta = $false
            foreach ($nombreYa in @($carpetas)) {
                if ([string]$nombreYa -eq [string]$nombreExterno) { $yaEsta = $true; break }
            }
            if ($yaEsta) { continue }
            $mapaRutas = $elegida.Rutas
            $raizExterna = [string]($mapaRutas[$nombreExterno])
            if ([string]::IsNullOrEmpty($raizExterna)) { continue }
            [void]$carpetas.Add([string]$nombreExterno)
            Add-ArchivosDeRaiz -NombreLogico ([string]$nombreExterno) -RaizReal $raizExterna -Archivos $archivos -VistosRutas $rutasVistas -Avisos $avisos -Extra ([ref]$extra) -Vistos ([ref]$vistos) -AlCancelar $AlCancelar -AlTick $AlTick -SidDueno $SidDueno
        }
        if (@($elegida.Carpetas).Count -gt 0) {
            $rutaTomada = [string]($elegida.Ruta)
            [void]$avisos.Add(('Las carpetas se tomaron de ' + $rutaTomada + '. En el equipo nuevo quedarán dentro del perfil.'))
        }
    }
    $notas = @(
        @{ Segmentos = @('AppData', 'Local', 'HCL', 'Notes', 'Data', 'archive'); Sub = 'HCL' },
        @{ Segmentos = @('AppData', 'Local', 'IBM', 'Notes', 'Data', 'archive'); Sub = 'IBM' }
    )
    $halladas = New-Object System.Collections.ArrayList
    foreach ($nota in @($notas)) {
        if (Test-Cancelado $AlCancelar) { break }
        $raizNotas = Get-CarpetaDeArchivoNotes -RutaPerfil $RutaPerfil -Segmentos $nota.Segmentos
        if ([string]::IsNullOrEmpty($raizNotas)) { continue }
        [void]$halladas.Add(@{ Raiz = $raizNotas; Sub = [string]$nota.Sub })
    }
    if ($halladas.Count -gt 0) {
        $antes = $archivos.Count
        $usaSubcarpeta = $halladas.Count -gt 1
        $yaDesktop = $false
        foreach ($nombreYa in @($carpetas)) {
            if ([string]$nombreYa -eq 'Desktop') { $yaDesktop = $true }
        }
        if (-not $yaDesktop) { [void]$carpetas.Add('Desktop') }
        foreach ($hallada in @($halladas)) {
            $prefijoNotas = 'Archivados_HCLNotes'
            if ($usaSubcarpeta) { $prefijoNotas = $prefijoNotas + '/' + [string]$hallada.Sub }
            Add-ArchivosDeRaiz -NombreLogico 'Desktop' -RaizReal ([string]$hallada.Raiz) -Archivos $archivos -VistosRutas $rutasVistas -Avisos $avisos -Extra ([ref]$extra) -Vistos ([ref]$vistos) -AlCancelar $AlCancelar -AlTick $AlTick -PrefijoRelativo $prefijoNotas -SidDueno $SidDueno
        }
        $llevados = $archivos.Count - $antes
        if ($llevados -gt 0) {
            [void]$avisos.Add(('Se llevarán ' + $llevados + ' archivos de Notes al escritorio, en la carpeta Archivados_HCLNotes.'))
        }
    }
    if ($extra -gt 0) {
        [void]$avisos.Add(('Hay ' + $extra + ' avisos más de elementos omitidos.'))
    }
    return @{ Archivos = $archivos; Carpetas = $carpetas; Avisos = $avisos }
}

function Grant-CadenaDeLectura {
    param(
        [string]$Ruta,
        [string]$Raiz,
        [string]$Sid
    )
    if (-not (Test-SidDeUsuario -Sid $Sid)) { return }
    $completa = ''
    $raizCompleta = ''
    try {
        $completa = Get-RutaCompleta -Ruta $Ruta
        $raizCompleta = Get-RutaCompleta -Ruta $Raiz
    } catch { return }
    $dentro = $false
    try { $dentro = [bool](Test-UnaRutaDentroDeOtra -Interior $completa -Exterior $raizCompleta) } catch { $dentro = $false }
    if (-not $dentro -and -not $completa.Equals($raizCompleta, [StringComparison]::OrdinalIgnoreCase)) { return }
    $pasos = New-Object System.Collections.ArrayList
    $actual = $completa
    while ($true) {
        [void]$pasos.Insert(0, $actual)
        if ($actual.Equals($raizCompleta, [StringComparison]::OrdinalIgnoreCase)) { break }
        $padre = Split-Path -Parent $actual
        if ([string]::IsNullOrEmpty($padre) -or $padre.Equals($actual, [StringComparison]::OrdinalIgnoreCase)) { break }
        if (-not $padre.StartsWith($raizCompleta, [StringComparison]::OrdinalIgnoreCase)) { break }
        $actual = $padre
    }
    foreach ($paso in @($pasos)) {
        try { [void](Grant-LecturaConservandoDueno -Ruta $paso -Sid $Sid) } catch { }
    }
}

function Move-ParcialAFinal {
    param(
        [string]$Destino,
        [int64]$BytesEsperados = -1
    )
    if ([string]::IsNullOrEmpty($Destino)) { return $false }
    $parcial = Add-PrefijoLargo -Ruta ($Destino + '.migracion-parcial')
    $final = Add-PrefijoLargo -Ruta $Destino
    $hayParcial = $false
    $hayFinal = $false
    try { $hayParcial = [IO.File]::Exists($parcial) } catch { $hayParcial = $false }
    try { $hayFinal = [IO.File]::Exists($final) } catch { $hayFinal = $false }
    if ($hayParcial -and $BytesEsperados -ge 0) {
        try {
            $tam = (New-Object IO.FileInfo $parcial).Length
            if ($tam -ne $BytesEsperados) { return $hayFinal }
        } catch { return $hayFinal }
    }
    if ($hayFinal -and $hayParcial) {
        try { [IO.File]::Delete($parcial) } catch { }
        return $true
    }
    if ($hayFinal) { return $true }
    if (-not $hayParcial) { return $false }
    try {
        [IO.File]::Move($parcial, $final)
        return $true
    } catch {
        return $false
    }
}

function Repair-NombresParciales {
    param([string]$Raiz)
    if ([string]::IsNullOrEmpty($Raiz)) { return }
    $pila = New-Object System.Collections.Stack
    $pendientes = New-Object System.Collections.ArrayList
    $pila.Push($Raiz)
    while ($pila.Count -gt 0) {
        $actual = [string]$pila.Pop()
        $lista = $null
        try { $lista = [IO.Directory]::GetFileSystemEntries($actual) } catch { continue }
        foreach ($entrada in @($lista)) {
            $esDir = $false
            try { $esDir = [IO.Directory]::Exists($entrada) } catch { $esDir = $false }
            if ($esDir) {
                $pila.Push($entrada)
                continue
            }
            $nombre = [IO.Path]::GetFileName($entrada)
            if ($nombre.EndsWith('.migracion-parcial')) { [void]$pendientes.Add($entrada) }
        }
    }
    $sufijo = '.migracion-parcial'
    foreach ($ruta in @($pendientes)) {
        $textoRuta = [string]$ruta
        if ($textoRuta.Length -le $sufijo.Length) { continue }
        $destino = $textoRuta.Substring(0, $textoRuta.Length - $sufijo.Length)
        try { [void](Move-ParcialAFinal -Destino $destino -BytesEsperados ([int64]-1)) } catch { }
    }
}

function Test-ArchivoCompleto {
    param([string]$RutaLarga, [int64]$BytesEsperados)
    if ([string]::IsNullOrEmpty($RutaLarga) -or $BytesEsperados -lt 0) { return $false }
    try {
        if (-not [IO.File]::Exists($RutaLarga)) { return $false }
        $atributos = [IO.File]::GetAttributes($RutaLarga)
        if (($atributos -band [IO.FileAttributes]::Directory) -or ($atributos -band [IO.FileAttributes]::ReparsePoint)) { return $false }
        $tamano = (New-Object IO.FileInfo $RutaLarga).Length
        return ($tamano -eq $BytesEsperados)
    } catch {
        return $false
    }
}

function Get-ResultadoDeCopiaExistente {
    param(
        [string]$Destino,
        [string]$Origen,
        [int64]$BytesEsperados,
        [string]$HashEsperado,
        $AlCancelar,
        $AlTick,
        $AlAvance,
        [int64]$HechoAntes = 0,
        [int64]$TotalBytesAvance = 0,
        [string]$NombreAvance = ''
    )
    if ([string]::IsNullOrEmpty($Destino)) { return $null }
    $esperadoReal = $BytesEsperados
    if (-not [string]::IsNullOrEmpty($Origen)) {
        try {
            $tamOrigen = (New-Object IO.FileInfo (Add-PrefijoLargo -Ruta $Origen)).Length
            if ($tamOrigen -ge 0) { $esperadoReal = [int64]$tamOrigen }
        } catch { }
    }
    if ($esperadoReal -lt 0) { return $null }
    try {
        $final = Add-PrefijoLargo -Ruta $Destino
        $parcialRuta = $Destino + '.migracion-parcial'
        $parcial = Add-PrefijoLargo -Ruta $parcialRuta
        $rutaHash = ''
        $rutaLarga = ''
        $promover = $false
        if (Test-ArchivoCompleto -RutaLarga $final -BytesEsperados $esperadoReal) {
            $rutaHash = $Destino
            $rutaLarga = $final
        } elseif (Test-ArchivoCompleto -RutaLarga $parcial -BytesEsperados $esperadoReal) {
            $rutaHash = $parcialRuta
            $rutaLarga = $parcial
            $promover = $true
        } else {
            return $null
        }
        $h = Get-HashArchivo -Ruta $rutaHash -AlCancelar $AlCancelar -AlTick $AlTick -AlAvance $AlAvance -HechoAntes $HechoAntes -TotalBytesAvance $TotalBytesAvance -BytesArchivo $esperadoReal -NombreAvance $NombreAvance
        if ($h.Cancelado) { return @{ Estado = 'detenido'; Hash = ''; Bytes = [int64]0 } }
        if ([int64]$h.Bytes -ne $esperadoReal) { return $null }
        if (-not [string]::IsNullOrEmpty($HashEsperado) -and $h.Hash -ne $HashEsperado) { return $null }
        if ($promover) {
            if ([IO.File]::Exists($final)) { return $null }
            [IO.File]::Move($rutaLarga, $final)
        }
        return @{ Estado = 'copiado'; Hash = [string]$h.Hash; Bytes = [int64]$h.Bytes }
    } catch {
        try {
            $finalError = Add-PrefijoLargo -Ruta $Destino
            $parcialError = Add-PrefijoLargo -Ruta ($Destino + '.migracion-parcial')
            $largoError = ''
            if (Test-ArchivoCompleto -RutaLarga $finalError -BytesEsperados $esperadoReal) {
                $largoError = $finalError
            } elseif (Test-ArchivoCompleto -RutaLarga $parcialError -BytesEsperados $esperadoReal) {
                if ([IO.File]::Exists($finalError)) { return $null }
                [IO.File]::Move($parcialError, $finalError)
                $largoError = $finalError
            } else {
                return $null
            }
            if ([string]::IsNullOrEmpty($largoError)) { return $null }
            return @{ Estado = 'copiado'; Hash = ''; Bytes = $esperadoReal }
        } catch {
            return $null
        }
    }
}

function Copy-ConRespaldoDeLectura {
    param(
        [string]$Origen,
        [string]$Destino,
        [string]$SidDueno,
        [string]$RutaPerfil,
        $AlCancelar,
        $AlTick,
        $AlAvance,
        [int64]$HechoAntes = 0,
        [int64]$TotalBytesAvance = 0,
        [int64]$BytesArchivo = -1,
        [string]$NombreAvance = ''
    )
    try {
        return Copy-ArchivoVerificado -Origen $Origen -Destino $Destino -HashEsperado '' -BytesEsperados ([int64]-1) -AlCancelar $AlCancelar -AlTick $AlTick -AlAvance $AlAvance -HechoAntes $HechoAntes -TotalBytesAvance $TotalBytesAvance -BytesArchivo $BytesArchivo -NombreAvance $NombreAvance
    } catch {
        $motivo = ''
        try { $motivo = Get-MotivoDeError -Excepcion $_.Exception } catch { }
        $acceso = $false
        try { $acceso = Test-AccesoDenegado -Excepcion $_.Exception } catch { $acceso = $false }
        if (-not $acceso -and $motivo -ne 'no se pudo copiar') { throw }
        $dentro = $true
        if (-not [string]::IsNullOrEmpty($RutaPerfil)) {
            try { $dentro = Test-UnaRutaDentroDeOtra -Interior $Origen -Exterior $RutaPerfil } catch { $dentro = $false }
            if (-not $dentro) {
                try { $dentro = Test-RutaDeDatosUsuario -RutaPerfil $RutaPerfil -Ruta $Origen } catch { $dentro = $false }
            }
        }
        if (-not $dentro) { throw }
        if (Move-ParcialAFinal -Destino $Destino -BytesEsperados $BytesArchivo) {
            return @{ Estado = 'copiado'; Hash = ''; Bytes = $BytesArchivo }
        }
        Grant-CadenaDeLectura -Ruta $Origen -Raiz $RutaPerfil -Sid $SidDueno
        $padre = Split-Path -Parent $Destino
        if (-not (Test-RutaExiste -Ruta $padre)) {
            New-DirectorioDeCopia -Ruta $padre
        }
        $parcial = $Destino + '.migracion-parcial'
        $rutaParcial = Add-PrefijoLargo -Ruta $parcial
        if ([IO.File]::Exists($rutaParcial)) { [IO.File]::Delete($rutaParcial) }
        $script:AvanceMarca = @{
            AlAvance = $AlAvance
            AlCancelar = $AlCancelar
            Hecho = $HechoAntes
            Total = $TotalBytesAvance
            Tamano = $BytesArchivo
            Nombre = $NombreAvance
        }
        $accionMarca = {
            param([long]$cantidad)
            $marca = $script:AvanceMarca
            if (-not $marca) { return }
            if (Test-Cancelado $marca.AlCancelar) {
                try { [MigracionPerfiles.Nativo]::MarcarDetencion() } catch { }
            }
            Update-AvanceCopia -AlAvance $marca.AlAvance -Hecho $marca.Hecho -Total $marca.Total -Leidos $cantidad -Tamano $marca.Tamano -Nombre $marca.Nombre
        }
        if ($AlAvance) { Set-MarcaLecturaNativa -Accion $accionMarca -Esperado $BytesArchivo }
        try {
            $codigo = [int](Copy-ContenidoNativo -Origen $Origen -Destino $parcial -Sid $SidDueno)
        } finally {
            Set-MarcaLecturaNativa -Accion $null -Esperado 0
            $script:AvanceMarca = $null
        }
        if ($codigo -eq 1223) {
            if ([IO.File]::Exists($rutaParcial)) { try { [IO.File]::Delete($rutaParcial) } catch { } }
            return @{ Estado = 'detenido'; Hash = ''; Bytes = [int64]0 }
        }
        if ($codigo -ne 0) {
            if (Move-ParcialAFinal -Destino $Destino -BytesEsperados $BytesArchivo) {
                return @{ Estado = 'copiado'; Hash = ''; Bytes = $BytesArchivo }
            }
            if ([IO.File]::Exists($rutaParcial)) { try { [IO.File]::Delete($rutaParcial) } catch { } }
            throw (New-Object System.ComponentModel.Win32Exception $codigo)
        }
        if (-not (Move-ParcialAFinal -Destino $Destino -BytesEsperados $BytesArchivo)) {
            throw (New-Object System.ComponentModel.Win32Exception 5)
        }
        $hParcial = Get-HashArchivo -Ruta $Destino -AlCancelar $AlCancelar -AlTick $AlTick -AlAvance $AlAvance -HechoAntes $HechoAntes -TotalBytesAvance $TotalBytesAvance -BytesArchivo $BytesArchivo -NombreAvance $NombreAvance
        if ($hParcial.Cancelado) { return @{ Estado = 'detenido'; Hash = ''; Bytes = [int64]0 } }
        return @{ Estado = 'copiado'; Hash = [string]$hParcial.Hash; Bytes = [int64]$hParcial.Bytes }
    }
}

function Copy-ArchivoVerificado {
    param(
        [string]$Origen,
        [string]$Destino,
        [string]$HashEsperado,
        [int64]$BytesEsperados,
        $AlCancelar,
        $AlTick,
        $AlAvance,
        [int64]$HechoAntes = 0,
        [int64]$TotalBytesAvance = 0,
        [int64]$BytesArchivo = -1,
        [string]$NombreAvance = ''
    )
    $vacio = @{ Estado = 'problema'; Hash = ''; Bytes = [int64]0 }
    if (Test-Cancelado $AlCancelar) { return @{ Estado = 'detenido'; Hash = ''; Bytes = [int64]0 } }
    $origenPresente = Test-RutaExiste -Ruta $Origen
    if (-not $origenPresente) { return @{ Estado = 'no_encontrado'; Hash = ''; Bytes = [int64]0 } }
    $atributosOrigen = [IO.FileAttributes]::Normal
    try { $atributosOrigen = [IO.File]::GetAttributes((Add-PrefijoLargo -Ruta $Origen)) } catch { }
    if ($atributosOrigen -band [IO.FileAttributes]::Directory) { return @{ Estado = 'omitido'; Hash = ''; Bytes = [int64]0 } }
    if ($atributosOrigen -band [IO.FileAttributes]::ReparsePoint) {
        $etiquetaOrigen = [int64](Get-EtiquetaReparse -Ruta $Origen)
        if ($etiquetaOrigen -lt 0) { $etiquetaOrigen += 4294967296 }
        if ($etiquetaOrigen -eq 2684354563 -or $etiquetaOrigen -eq 2684354572 -or $etiquetaOrigen -eq 2147483675) {
            return @{ Estado = 'omitido'; Hash = ''; Bytes = [int64]0 }
        }
    }
    $hayEsperado = -not [string]::IsNullOrEmpty($HashEsperado)
    $tamanoOrigen = [int64]0
    try { $tamanoOrigen = (New-Object IO.FileInfo (Add-PrefijoLargo -Ruta $Origen)).Length } catch { $tamanoOrigen = [int64]-1 }
    $tamanoParaAvance = $BytesArchivo
    if ($tamanoParaAvance -lt 0) { $tamanoParaAvance = $tamanoOrigen }
    Update-AvanceCopia -AlAvance $AlAvance -Hecho $HechoAntes -Total $TotalBytesAvance -Leidos 0 -Tamano $tamanoParaAvance -Nombre $NombreAvance
    if ($hayEsperado -and $BytesEsperados -ge 0 -and $tamanoOrigen -ge 0 -and $tamanoOrigen -ne $BytesEsperados) {
        return @{ Estado = 'alterado'; Hash = ''; Bytes = $tamanoOrigen }
    }
    $destinoPresente = Test-RutaExiste -Ruta $Destino
    if ($destinoPresente) {
        $atributosDestino = [IO.FileAttributes]::Normal
        try { $atributosDestino = [IO.File]::GetAttributes((Add-PrefijoLargo -Ruta $Destino)) } catch { return $vacio }
        if (($atributosDestino -band [IO.FileAttributes]::Directory) -or ($atributosDestino -band [IO.FileAttributes]::ReparsePoint)) { return $vacio }
        $hO = Get-HashArchivo -Ruta $Origen -AlCancelar $AlCancelar -AlTick $AlTick -AlAvance $AlAvance -HechoAntes $HechoAntes -TotalBytesAvance $TotalBytesAvance -BytesArchivo $tamanoParaAvance -NombreAvance $NombreAvance
        if ($hO.Cancelado) { return @{ Estado = 'detenido'; Hash = ''; Bytes = [int64]0 } }
        if ($hayEsperado -and $hO.Hash -ne $HashEsperado) { return @{ Estado = 'alterado'; Hash = $hO.Hash; Bytes = $hO.Bytes } }
        $hD = Get-HashArchivo -Ruta $Destino -AlCancelar $AlCancelar -AlTick $AlTick -AlAvance $AlAvance -HechoAntes $HechoAntes -TotalBytesAvance $TotalBytesAvance -BytesArchivo $tamanoParaAvance -NombreAvance $NombreAvance
        if ($hD.Cancelado) { return @{ Estado = 'detenido'; Hash = ''; Bytes = [int64]0 } }
        if ($hD.Hash -eq $hO.Hash) { return @{ Estado = 'ya_estaba'; Hash = $hO.Hash; Bytes = $hO.Bytes } }
        return @{ Estado = 'ya_distinto'; Hash = $hO.Hash; Bytes = $hO.Bytes }
    }
    $padre = Split-Path -Parent $Destino
    if (-not (Test-RutaExiste -Ruta $padre)) {
        New-DirectorioDeCopia -Ruta $padre
    }
    $parcial = $Destino + '.migracion-parcial'
    $rutaParcial = Add-PrefijoLargo -Ruta $parcial
    if ([IO.File]::Exists($rutaParcial)) { [IO.File]::Delete($rutaParcial) }
    $sha = $null
    $entrada = $null
    $salida = $null
    $movido = $false
    try {
        $sha = New-Sha256
        $entrada = Open-LecturaArchivo -Ruta $Origen
        $salida = [IO.File]::Open($rutaParcial, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
        $buffer = New-Object byte[] 1048576
        $desde = 0
        $bytes = [int64]0
        $tamanoAvance = $tamanoParaAvance
        while ($true) {
            $leidos = 0
            try {
                $leidos = $entrada.Read($buffer, 0, $buffer.Length)
            } catch {
                $esperadoLectura = $tamanoOrigen
                if ($esperadoLectura -lt 0) { $esperadoLectura = $BytesArchivo }
                if ($esperadoLectura -ge 0 -and $bytes -eq $esperadoLectura) { break }
                throw
            }
            if ($leidos -le 0) { break }
            if (Test-Cancelado $AlCancelar) { return @{ Estado = 'detenido'; Hash = ''; Bytes = [int64]0 } }
            [void]$sha.TransformBlock($buffer, 0, $leidos, $buffer, 0)
            $salida.Write($buffer, 0, $leidos)
            $bytes += [int64]$leidos
            $desde += $leidos
            if ($desde -ge 8388608) {
                $desde = 0
                Update-AvanceCopia -AlAvance $AlAvance -Hecho $HechoAntes -Total $TotalBytesAvance -Leidos $bytes -Tamano $tamanoAvance -Nombre $NombreAvance
                if ($AlTick) { & $AlTick }
            }
        }
        Update-AvanceCopia -AlAvance $AlAvance -Hecho $HechoAntes -Total $TotalBytesAvance -Leidos $bytes -Tamano $(if ($tamanoAvance -gt 0) { $tamanoAvance } else { $bytes }) -Nombre $NombreAvance
        [void]$sha.TransformFinalBlock($buffer, 0, 0)
        $hash = ConvertTo-Hex -Bytes $sha.Hash
        $salida.Flush()
        $salida.Dispose(); $salida = $null
        $entrada.Dispose(); $entrada = $null
        $sha.Dispose(); $sha = $null
        if ($hayEsperado -and ($hash -ne $HashEsperado -or ($BytesEsperados -ge 0 -and $bytes -ne $BytesEsperados))) {
            return @{ Estado = 'alterado'; Hash = $hash; Bytes = $bytes }
        }
        if (Move-ParcialAFinal -Destino $Destino -BytesEsperados $bytes) { $movido = $true }
        $rutaComprobar = $Destino
        if (-not $movido) { $rutaComprobar = $parcial }
        $hParcial = Get-HashArchivo -Ruta $rutaComprobar -AlCancelar $AlCancelar -AlTick $AlTick -AlAvance $AlAvance -HechoAntes $HechoAntes -TotalBytesAvance $TotalBytesAvance -BytesArchivo $(if ($bytes -gt 0) { $bytes } else { $tamanoAvance }) -NombreAvance $NombreAvance
        if ($hParcial.Cancelado) { return @{ Estado = 'detenido'; Hash = ''; Bytes = [int64]0 } }
        if ($hParcial.Hash -ne $hash) { return @{ Estado = 'problema'; Hash = $hash; Bytes = $bytes } }
        if (-not $movido -and (Move-ParcialAFinal -Destino $Destino -BytesEsperados $bytes)) { $movido = $true }
        if (-not $movido) { return @{ Estado = 'problema'; Hash = $hash; Bytes = $bytes } }
        try {
            $copiado = New-Object IO.FileInfo (Add-PrefijoLargo -Ruta $Destino)
            $origenInfo = New-Object IO.FileInfo (Add-PrefijoLargo -Ruta $Origen)
            $copiado.LastWriteTime = $origenInfo.LastWriteTime
        } catch { }
        return @{ Estado = 'copiado'; Hash = $hash; Bytes = $bytes }
    } finally {
        try { if ($salida) { $salida.Dispose() } } catch { }
        try { if ($entrada) { $entrada.Dispose() } } catch { }
        try { if ($sha) { $sha.Dispose() } } catch { }
        if (-not $movido -and [IO.File]::Exists($rutaParcial)) {
            try { [IO.File]::Delete($rutaParcial) } catch { }
        }
    }
}

function Ensure-CarpetaDestino {
    param([string]$Ruta)
    $completa = Get-RutaCompleta -Ruta $Ruta
    if (Test-Path -LiteralPath $completa) {
        $item = Get-Item -LiteralPath $completa -Force
        if (-not $item.PSIsContainer) { throw 'El destino elegido no es una carpeta.' }
        return $completa
    }
    $padre = Split-Path -Parent $completa
    if ([string]::IsNullOrEmpty($padre) -or -not (Test-Path -LiteralPath $padre)) {
        throw 'La carpeta de destino no existe. Créala primero o elige otra.'
    }
    New-Item -ItemType Directory -Path $completa | Out-Null
    return $completa
}

function Export-Paquete {
    param(
        [string]$RutaSalida,
        $Perfiles,
        $AlAvance,
        $AlAviso,
        $AlCancelar,
        $AlTick
    )
    if (-not (Test-EsAdministrador)) {
        throw 'Hay que abrir el programa como administrador para copiar las carpetas de otras personas.'
    }
    $salida = Ensure-CarpetaDestino -Ruta $RutaSalida
    if (-not (Test-RutaPaquete -Ruta $salida)) {
        if (Test-EsDiscoDeWindows -RutaCompleta $salida) {
            throw 'Elige el USB u otra carpeta. No se puede guardar la copia en el disco donde está Windows.'
        }
        throw 'Esa carpeta no se puede usar como destino de la copia.'
    }
    $nombrePc = Get-NombreSeguro -Nombre $env:COMPUTERNAME
    $paquete = Join-Path $salida $nombrePc
    if (-not (Test-Path -LiteralPath $paquete)) {
        New-Item -ItemType Directory -Path $paquete | Out-Null
    }
    if (-not (Test-RutaPaquete -Ruta $paquete)) {
        throw 'No se pudo crear la carpeta de la copia en un lugar seguro.'
    }
    $registro = Join-Path $paquete 'Registro.txt'
    $usuariosXml = New-Object System.Collections.ArrayList
    $filas = New-Object System.Collections.ArrayList
    $nombresUsados = New-Object System.Collections.Hashtable
    $cancelado = $false
    $planes = New-Object System.Collections.ArrayList
    $totalBytes = [int64]0
    $listaPerfiles = @($Perfiles)
    $numeroRevision = 0
    foreach ($perfil in $listaPerfiles) {
        $numeroRevision++
        if (Test-Cancelado $AlCancelar) { $cancelado = $true; break }
        $rutaOrigen = [string]$perfil.Ruta
        $usuario = [string]$perfil.Usuario
        $dominio = [string]$perfil.Dominio
        $sid = [string]$perfil.Sid
        if (-not (Test-RutaPerfilOrigen -Ruta $rutaOrigen)) {
            Add-AvisoCopia -Lista $null -Texto ('Se omitió a ' + $usuario + ' porque su perfil no está en la carpeta normal.') -RutaRegistro $registro -AlAviso $AlAviso
            continue
        }
        if (-not (Test-SidDeUsuario -Sid $sid) -or -not (Test-NombreCuenta -Nombre $usuario) -or -not (Test-NombreDominio -Nombre $dominio)) {
            Add-AvisoCopia -Lista $null -Texto ('Se omitió una cuenta que no se pudo confirmar.') -RutaRegistro $registro -AlAviso $AlAviso
            continue
        }
        Update-Avance -AlAvance $AlAvance -Porcentaje 0 -PorcentajeArchivo 0 -Mensaje ('Revisando ' + $numeroRevision.ToString() + ' de ' + $listaPerfiles.Count.ToString() + ': ' + $usuario)
        if ($AlTick) { & $AlTick }
        $dueno = ''
        try {
            $aclOrigen = Get-Acl -LiteralPath $rutaOrigen
            $propietario = [string]$aclOrigen.Owner
            if ($propietario.StartsWith('S-1-')) {
                $dueno = $propietario
            } else {
                $esperado = $usuario
                if (-not [string]::IsNullOrEmpty($dominio)) { $esperado = $dominio + '\' + $usuario }
                if ($propietario.ToLowerInvariant() -eq $esperado.ToLowerInvariant()) {
                    $dueno = $sid
                } elseif (-not [string]::IsNullOrEmpty($propietario)) {
                    $dueno = 'otro'
                }
            }
        } catch { $dueno = '' }
        if ((-not [string]::IsNullOrEmpty($dueno)) -and $dueno -ne $sid) {
            Add-AvisoCopia -Lista $null -Texto ('La carpeta de ' + $usuario + ' no estaba a su nombre. En el equipo nuevo se le dará el acceso a su cuenta.') -RutaRegistro $registro -AlAviso $AlAviso
        }
        if ((Test-UnaRutaDentroDeOtra -Interior $paquete -Exterior $rutaOrigen) -or (Test-UnaRutaDentroDeOtra -Interior $rutaOrigen -Exterior $paquete)) {
            throw 'La carpeta de la copia no puede estar dentro del perfil, ni el perfil dentro de la copia.'
        }
        $rutaExterna = ''
        if ($perfil -is [System.Collections.IDictionary]) {
            if ($perfil.Contains('RutaCarpetasExterna')) {
                $rutaExterna = [string]($perfil['RutaCarpetasExterna'])
            }
        }
        if (-not [string]::IsNullOrEmpty($rutaExterna)) {
            $externaCompleta = Get-RutaCompleta -Ruta $rutaExterna
            $paqueteDentro = $false
            $externaDentro = $false
            try { $paqueteDentro = [bool](Test-UnaRutaDentroDeOtra -Interior $paquete -Exterior $externaCompleta) } catch { $paqueteDentro = $false }
            try { $externaDentro = [bool](Test-UnaRutaDentroDeOtra -Interior $externaCompleta -Exterior $paquete) } catch { $externaDentro = $false }
            if ($paqueteDentro -or $externaDentro) {
                throw 'La carpeta elegida no puede estar dentro de la copia, ni la copia dentro de esa carpeta.'
            }
        }
        $rev = Get-ArchivosDePerfil -RutaPerfil $rutaOrigen -AlCancelar $AlCancelar -AlTick $AlTick -SidDueno $sid -RutaCarpetasExterna $rutaExterna
        $carpetaPaquete = Get-NombreSeguro -Nombre $usuario
        $indice = 2
        while ($nombresUsados.ContainsKey($carpetaPaquete.ToLowerInvariant())) {
            $carpetaPaquete = (Get-NombreSeguro -Nombre $usuario) + '_' + $indice
            $indice++
        }
        $nombresUsados[$carpetaPaquete.ToLowerInvariant()] = $true
        $bytesUsuario = [int64]0
        foreach ($archivo in @($rev.Archivos)) { $bytesUsuario += [int64]$archivo.Bytes }
        $totalBytes += $bytesUsuario
        [void]$planes.Add(@{
            Perfil = $perfil
            Revision = $rev
            Carpeta = $carpetaPaquete
            Bytes = $bytesUsuario
        })
    }
    if (-not $cancelado) {
        $libres = Get-BytesLibres -Ruta $paquete
        $margen = [int64]209715200
        if ($libres -ge 0 -and ($totalBytes + $margen) -gt $libres) {
            throw ('No hay espacio suficiente. Hacen falta unos ' + (Format-Tamano -Bytes $totalBytes) + ' y quedan ' + (Format-Tamano -Bytes $libres) + '.')
        }
    }
    $hecho = [int64]0
    $indicePlan = 0
    $cantidadPlanes = @($planes).Count
    $sumaProblemas = 0
    $sumaDistintos = 0
    foreach ($plan in @($planes)) {
        $script:ContextoAvance = @{
            Indice = $indicePlan
            Cantidad = $cantidadPlanes
            Base = $hecho
            TotalPerfil = [int64]$plan.Bytes
        }
        if ($cancelado -or (Test-Cancelado $AlCancelar)) { $cancelado = $true; break }
        $perfil = $plan.Perfil
        $rev = $plan.Revision
        $usuario = [string]$perfil.Usuario
        $persona = $perfil.Dominio + '\' + $usuario
        Add-AvisoCopia -Lista $null -Texto ('Empieza ' + $persona) -RutaRegistro $registro -AlAviso $AlAviso
        if (-not (Test-PrivilegioDeCopia)) {
            Add-AvisoCopia -Lista $null -Texto 'Windows no activó el permiso de administrador para leer los archivos de otra persona. Ciérralo y ábrelo con Ejecutar como administrador.' -RutaRegistro $registro -AlAviso $AlAviso
        }
        $copiados = 0
        $distintos = 0
        $problemas = 0
        $avisosUsuario = New-Object System.Collections.ArrayList
        foreach ($aviso in @($rev.Avisos)) { [void]$avisosUsuario.Add([string]$aviso) }
        $archivosBuenos = New-Object System.Collections.ArrayList
        $carpetaUsuario = Join-Path $paquete ([string]$plan.Carpeta)
        if (-not (Test-Path -LiteralPath $carpetaUsuario)) {
            New-Item -ItemType Directory -Path $carpetaUsuario | Out-Null
        }
        foreach ($archivo in @($rev.Archivos)) {
            if (Test-Cancelado $AlCancelar) { $cancelado = $true; break }
            $rel = [string]$archivo.Ruta
            try {
                $origenSeguro = ''
                if (-not [string]::IsNullOrEmpty([string]$archivo.Origen)) {
                    $origenSeguro = Get-RutaCompleta -Ruta ([string]$archivo.Origen)
                    $origenPermitido = Test-RutaDeDatosUsuario -RutaPerfil ([string]$perfil.Ruta) -Ruta $origenSeguro
                    if (-not $origenPermitido) {
                        $origenPermitido = Test-OrigenDeArchivoNotes -RutaPerfil ([string]$perfil.Ruta) -Ruta $origenSeguro
                    }
                    if (-not $origenPermitido) {
                        throw 'La ruta se sale de las carpetas permitidas.'
                    }
                } else {
                    $origenSeguro = Join-RutaRelativa -Raiz ([string]$perfil.Ruta) -Relativa $rel
                }
                $destinoSeguro = Join-RutaRelativa -Raiz $carpetaUsuario -Relativa $rel
            } catch {
                $problemas++
                $avisoRuta = $rel + ': no se copió porque quedó fuera de las carpetas permitidas.'
                if ([string]::IsNullOrEmpty($rel)) { $avisoRuta = 'No se copió un archivo fuera de las carpetas permitidas.' }
                Add-AvisoCopia -Lista $avisosUsuario -Texto $avisoRuta -RutaRegistro $registro -AlAviso $AlAviso
                continue
            }
            $resultado = $null
            try {
                $nombreAvance = $persona + ' · ' + $rel
                $resultado = Copy-ConRespaldoDeLectura -Origen $origenSeguro -Destino $destinoSeguro -SidDueno ([string]$perfil.Sid) -RutaPerfil ([string]$perfil.Ruta) -AlCancelar $AlCancelar -AlTick $AlTick -AlAvance $AlAvance -HechoAntes $hecho -TotalBytesAvance $totalBytes -BytesArchivo ([int64]$archivo.Bytes) -NombreAvance $nombreAvance
            } catch {
                $excepcionCopia = $_.Exception
                $resultado = $null
                try {
                    $resultado = Get-ResultadoDeCopiaExistente -Destino $destinoSeguro -Origen $origenSeguro -BytesEsperados ([int64]$archivo.Bytes) -HashEsperado '' -AlCancelar $AlCancelar -AlTick $AlTick -AlAvance $AlAvance -HechoAntes $hecho -TotalBytesAvance $totalBytes -NombreAvance $nombreAvance
                } catch { $resultado = $null }
                if (-not $resultado) {
                    $problemas++
                    Add-AvisoCopia -Lista $avisosUsuario -Texto ($rel + ': ' + (Get-MotivoDeError -Excepcion $excepcionCopia)) -RutaRegistro $registro -AlAviso $AlAviso
                    $hecho += [int64]$archivo.Bytes
                    continue
                }
            }
            $estado = [string]$resultado.Estado
            if ($estado -eq 'detenido') { $cancelado = $true; break }
            if ($estado -eq 'copiado' -or $estado -eq 'ya_estaba') {
                $copiados++
                [void]$archivosBuenos.Add(@{ Ruta = $rel; Sha256 = [string]$resultado.Hash; Bytes = [int64]$resultado.Bytes })
            } elseif ($estado -eq 'ya_distinto') {
                $distintos++
                Add-AvisoCopia -Lista $avisosUsuario -Texto ($rel + ': ya había una copia distinta y no se reemplazó.') -RutaRegistro $registro -AlAviso $AlAviso
            } elseif ($estado -eq 'omitido') {
                Add-AvisoCopia -Lista $avisosUsuario -Texto ($rel + ': se omitió porque no es un archivo normal.') -RutaRegistro $registro -AlAviso $AlAviso
            } else {
                $problemas++
                $motivo = 'no se pudo copiar'
                if ($estado -eq 'no_encontrado') { $motivo = 'no se encontró' }
                Add-AvisoCopia -Lista $avisosUsuario -Texto ($rel + ': ' + $motivo) -RutaRegistro $registro -AlAviso $AlAviso
            }
            $hecho += [int64]$archivo.Bytes
            Update-AvanceArchivoListo -AlAvance $AlAvance -Hecho $hecho -Total $totalBytes -Nombre ($persona + ' · ' + $rel)
        }
        $indicePlan++
        $conexiones = Get-ConexionesDelPerfil -RutaPerfil ([string]$perfil.Ruta) -Sid ([string]$perfil.Sid)
        Add-AvisoCopia -Lista $null -Texto ($persona + ': unidades de red ' + $conexiones.Unidades.Count + '.') -RutaRegistro $registro -AlAviso $AlAviso
        if ($conexiones.Unidades.Count -eq 0) {
            Add-AvisoCopia -Lista $null -Texto ($persona + ': no se encontraron unidades de red para llevar.') -RutaRegistro $registro -AlAviso $AlAviso
        }
        [void]$usuariosXml.Add(@{
            Usuario  = $usuario
            Dominio  = [string]$perfil.Dominio
            Sid      = [string]$perfil.Sid
            Carpeta  = [string]$plan.Carpeta
            Carpetas = $rev.Carpetas
            Avisos   = $avisosUsuario
            Archivos = $archivosBuenos
            Unidades = $conexiones.Unidades
        })
        $detalle = 'Listo'
        if ($problemas -gt 0) { $detalle = 'Con archivos pendientes' }
        if ($cancelado) { $detalle = 'Detenido' }
        $sumaProblemas += $problemas
        $sumaDistintos += $distintos
        [void]$filas.Add(@{
            Persona = $persona
            Listos = [string]$copiados
            Distintos = [string]$distintos
            Problemas = [string]$problemas
            Detalle = $detalle
        })
        try { Repair-NombresParciales -Raiz $carpetaUsuario } catch { }
        Add-AvisoCopia -Lista $null -Texto ('Termina ' + $persona + '. Archivos listos: ' + $copiados + '. Pendientes: ' + $problemas) -RutaRegistro $registro -AlAviso $AlAviso
    }
    $fecha = Get-Date -Format 'yyyy-MM-ddTHH:mm:ss'
    $xmlParcial = Join-Path $paquete 'DatosMigracion.xml.parcial'
    $xmlFinal = Join-Path $paquete 'DatosMigracion.xml'
    Write-DatosMigracion -RutaArchivo $xmlParcial -Equipo $env:COMPUTERNAME -Sistema (Get-NombreSistema) -Fecha $fecha -Usuarios $usuariosXml
    if ([IO.File]::Exists($xmlFinal)) { [IO.File]::Delete($xmlFinal) }
    [IO.File]::Move($xmlParcial, $xmlFinal)
    $resumen = 'Copia hecha en el equipo ' + $env:COMPUTERNAME + '. No se borró nada del origen.'
    if ($cancelado) { $resumen = 'La copia se detuvo antes de terminar. Se puede volver a ejecutar para continuar.' }
    Write-InformeHtml -RutaHtml (Join-Path $paquete 'Resultado.html') -Titulo 'Copia de carpetas' -Resumen $resumen -Filas $filas
    Write-LeemePaquete -RutaArchivo (Join-Path $paquete 'LEEME.txt') -Equipo $env:COMPUTERNAME
    $script:ContextoAvance = $null
    Update-Avance -AlAvance $AlAvance -Porcentaje 100 -PorcentajeArchivo 100 -Mensaje 'Copia terminada'
    return @{
        Correcto = (-not $cancelado)
        Cancelado = $cancelado
        Ruta = $paquete
        Usuarios = $usuariosXml
        Problemas = $sumaProblemas
        Distintos = $sumaDistintos
    }
}

function Enable-LecturaDeAdministrador {
    param(
        [string]$Ruta,
        [string]$Raiz,
        $Vistos
    )
    if (-not (Test-UnaRutaDentroDeOtra -Interior $Ruta -Exterior $Raiz)) { return }
    $completa = Get-RutaCompleta -Ruta $Ruta
    $raizCompleta = Get-RutaCompleta -Ruta $Raiz
    $pasos = New-Object System.Collections.ArrayList
    $actual = $completa
    while ($true) {
        [void]$pasos.Insert(0, $actual)
        if ($actual.Equals($raizCompleta, [StringComparison]::OrdinalIgnoreCase)) { break }
        if (-not $actual.StartsWith($raizCompleta + '\', [StringComparison]::OrdinalIgnoreCase)) { return }
        $padre = Split-Path -Parent $actual
        if ([string]::IsNullOrEmpty($padre) -or $padre.Equals($actual, [StringComparison]::OrdinalIgnoreCase)) { return }
        $actual = $padre
    }
    foreach ($paso in @($pasos)) {
        $clave = $paso.ToLowerInvariant()
        if ($Vistos.ContainsKey($clave)) { continue }
        try {
            $attr = [IO.File]::GetAttributes((Add-PrefijoLargo -Ruta $paso))
            if ($attr -band [IO.FileAttributes]::ReparsePoint) { return }
        } catch { }
        $Vistos[$clave] = $true
        [void](Grant-AccesoAdministrador -Ruta $paso)
    }
}

function Copy-ArchivosAlPerfil {
    param(
        [string]$RutaPaqueteUsuario,
        [string]$RutaPerfil,
        $Archivos,
        $Carpetas,
        $AlAvance,
        $AlAviso,
        $AlCancelar,
        $AlTick,
        [string]$RutaRegistro,
        [int64]$TotalBytes,
        [int64]$HechoInicial,
        [string]$SidEspera = '',
        [string]$SidDueno = ''
    )
    $destinoEspera = $false
    if (-not [string]::IsNullOrEmpty($SidEspera)) {
        $destinoEspera = Test-RutaEsperaPermitida -Ruta $RutaPerfil -Sid $SidEspera
    }
    if (-not $destinoEspera -and -not (Test-RutaPerfilDestino -Ruta $RutaPerfil)) {
        throw 'El destino no es un perfil de usuario válido.'
    }
    if (-not (Test-Path -LiteralPath $RutaPaqueteUsuario)) {
        throw 'No está la carpeta de esa persona dentro de la copia.'
    }
    $vistosAcl = New-Object System.Collections.Hashtable
    if (-not $destinoEspera -and (Test-SidDeUsuario -Sid $SidDueno)) {
        Grant-EntradaAlPerfil -RutaPerfil $RutaPerfil -Sid $SidDueno
    }
    foreach ($nombreCarpeta in @($Carpetas)) {
        $permitida = $false
        foreach ($item in (Get-CarpetasPermitidas)) {
            if ($item -eq [string]$nombreCarpeta) { $permitida = $true; break }
        }
        if (-not $permitida) { continue }
        $destinoCarpeta = Join-Path $RutaPerfil ([string]$nombreCarpeta)
        if (-not (Test-Path -LiteralPath $destinoCarpeta)) {
            New-Item -ItemType Directory -Path $destinoCarpeta | Out-Null
        }
    }
    $copiados = 0
    $distintos = 0
    $problemas = 0
    $avisos = New-Object System.Collections.ArrayList
    $hecho = $HechoInicial
    $cancelado = $false
    foreach ($archivo in @($Archivos)) {
        if (Test-Cancelado $AlCancelar) { $cancelado = $true; break }
        $rel = [string]$archivo.Ruta
        $nombreArchivo = Split-Path -Leaf ($rel.Replace('/', '\'))
        if ((Test-ArchivoOmitido -Nombre $nombreArchivo) -or (Test-IconoDeEscritorio -RutaRelativa $rel)) {
            $hecho += [int64]$archivo.Bytes
            continue
        }
        $origen = $null
        $destino = $null
        try {
            $origen = Join-RutaRelativa -Raiz $RutaPaqueteUsuario -Relativa $rel
            $destino = Join-RutaRelativa -Raiz $RutaPerfil -Relativa $rel
        } catch {
            $problemas++
            Add-AvisoCopia -Lista $avisos -Texto ($rel + ': está fuera de las carpetas permitidas.') -RutaRegistro $RutaRegistro -AlAviso $AlAviso
            continue
        }
        $resultado = $null
        if (Test-EsAdministrador) {
            Enable-LecturaDeAdministrador -Ruta $origen -Raiz $RutaPaqueteUsuario -Vistos $vistosAcl
        }
        try {
            $resultado = Copy-ArchivoVerificado -Origen $origen -Destino $destino -HashEsperado ([string]$archivo.Sha256) -BytesEsperados ([int64]$archivo.Bytes) -AlCancelar $AlCancelar -AlTick $AlTick -AlAvance $AlAvance -HechoAntes $hecho -TotalBytesAvance $TotalBytes -BytesArchivo ([int64]$archivo.Bytes) -NombreAvance $rel
        } catch {
            $motivoIntento = 'no se pudo copiar'
            try { $motivoIntento = Get-MotivoDeError -Excepcion $_.Exception } catch { }
            $accesoIntento = $false
            try { $accesoIntento = Test-AccesoDenegado -Excepcion $_.Exception } catch { $accesoIntento = $false }
            if ($accesoIntento) {
                try {
                    [void](Grant-AccesoAdministrador -Ruta $origen)
                    $padreDestino = Split-Path -Parent $destino
                    if (-not [string]::IsNullOrEmpty($padreDestino)) {
                        [void](Grant-AccesoAdministrador -Ruta $padreDestino)
                    }
                    $destinoExiste = $false
                    try { $destinoExiste = [bool](Test-Path -LiteralPath $destino) } catch { $destinoExiste = $false }
                    if ($destinoExiste) {
                        [void](Grant-AccesoAdministrador -Ruta $destino)
                    }
                    $resultado = Copy-ArchivoVerificado -Origen $origen -Destino $destino -HashEsperado ([string]$archivo.Sha256) -BytesEsperados ([int64]$archivo.Bytes) -AlCancelar $AlCancelar -AlTick $AlTick -AlAvance $AlAvance -HechoAntes $hecho -TotalBytesAvance $TotalBytes -BytesArchivo ([int64]$archivo.Bytes) -NombreAvance $rel
                } catch {
                    $excepcionCopia = $_.Exception
                    $resultado = $null
                    try {
                        $resultado = Get-ResultadoDeCopiaExistente -Destino $destino -Origen $origen -BytesEsperados ([int64]$archivo.Bytes) -HashEsperado ([string]$archivo.Sha256) -AlCancelar $AlCancelar -AlTick $AlTick -AlAvance $AlAvance -HechoAntes $hecho -TotalBytesAvance $TotalBytes -NombreAvance $rel
                    } catch { $resultado = $null }
                    if (-not $resultado) {
                        $problemas++
                        $motivoFallo = 'no se pudo copiar'
                        try { $motivoFallo = Get-MotivoDeError -Excepcion $excepcionCopia } catch { }
                        Add-AvisoCopia -Lista $avisos -Texto ($rel + ': ' + $motivoFallo) -RutaRegistro $RutaRegistro -AlAviso $AlAviso
                        $hecho += [int64]$archivo.Bytes
                        continue
                    }
                }
            } else {
                $excepcionCopia = $_.Exception
                $resultado = $null
                try {
                    $resultado = Get-ResultadoDeCopiaExistente -Destino $destino -Origen $origen -BytesEsperados ([int64]$archivo.Bytes) -HashEsperado ([string]$archivo.Sha256) -AlCancelar $AlCancelar -AlTick $AlTick -AlAvance $AlAvance -HechoAntes $hecho -TotalBytesAvance $TotalBytes -NombreAvance $rel
                } catch { $resultado = $null }
                if (-not $resultado) {
                    $problemas++
                    Add-AvisoCopia -Lista $avisos -Texto ($rel + ': ' + (Get-MotivoDeError -Excepcion $excepcionCopia)) -RutaRegistro $RutaRegistro -AlAviso $AlAviso
                    $hecho += [int64]$archivo.Bytes
                    continue
                }
            }
        }
        $estado = [string]$resultado.Estado
        if ($estado -eq 'detenido') { $cancelado = $true; break }
        if ($estado -eq 'copiado' -or $estado -eq 'ya_estaba') { $copiados++ }
        elseif ($estado -eq 'ya_distinto') {
            $distintos++
            Add-AvisoCopia -Lista $avisos -Texto ($rel + ': ya existía otro archivo con el mismo nombre y no se reemplazó.') -RutaRegistro $RutaRegistro -AlAviso $AlAviso
        } elseif ($estado -eq 'alterado') {
            $problemas++
            Add-AvisoCopia -Lista $avisos -Texto ($rel + ': la copia no coincide y no se pasó al perfil.') -RutaRegistro $RutaRegistro -AlAviso $AlAviso
        } else {
            $problemas++
            Add-AvisoCopia -Lista $avisos -Texto ($rel + ': no se pudo pasar al perfil.') -RutaRegistro $RutaRegistro -AlAviso $AlAviso
        }
        $hecho += [int64]$archivo.Bytes
        Update-AvanceArchivoListo -AlAvance $AlAvance -Hecho $hecho -Total $TotalBytes -Nombre $rel
    }
    try { Repair-NombresParciales -Raiz $RutaPerfil } catch { }
    return @{
        Copiados = $copiados
        Distintos = $distintos
        Problemas = $problemas
        Avisos = $avisos
        Hecho = $hecho
        Cancelado = $cancelado
    }
}

function Import-Paquete {
    param(
        [string]$RutaPaquete,
        $Sids,
        $AlAvance,
        $AlAviso,
        $AlCancelar,
        $AlTick
    )
    if (-not (Test-EsAdministrador)) {
        throw 'Hay que abrir el programa como administrador para preparar los perfiles.'
    }
    $paquete = Resolve-CarpetaPaquete -RutaElegida $RutaPaquete
    if (-not (Test-RutaPaquete -Ruta $paquete)) {
        throw 'Esa carpeta de copia no se puede usar.'
    }
    $datos = Read-DatosMigracion -RutaXml (Join-Path $paquete 'DatosMigracion.xml')
    $filtro = $null
    if ($Sids) {
        $filtro = New-Object System.Collections.Hashtable
        foreach ($sid in @($Sids)) { $filtro[[string]$sid] = $true }
    }
    $elegidos = New-Object System.Collections.ArrayList
    $totalBytes = [int64]0
    foreach ($usuario in @($datos.Usuarios)) {
        if ($filtro -and -not $filtro.ContainsKey([string]$usuario.Sid)) { continue }
        [void]$elegidos.Add($usuario)
        foreach ($archivo in @($usuario.Archivos)) { $totalBytes += [int64]$archivo.Bytes }
    }
    if ($elegidos.Count -eq 0) { throw 'No hay personas seleccionadas en esta copia.' }
    $libres = Get-BytesLibres -Ruta 'C:\Users'
    $margen = [int64]209715200
    if ($libres -ge 0 -and ($totalBytes + $margen) -gt $libres) {
        throw ('No hay espacio suficiente en el equipo. Hacen falta unos ' + (Format-Tamano -Bytes $totalBytes) + '.')
    }
    $registro = Join-Path $paquete 'Registro.txt'
    $filas = New-Object System.Collections.ArrayList
    $hecho = [int64]0
    $cancelado = $false
    $preparados = 0
    $fallos = 0
    $permisosPendientes = 0
    $indicePersona = 0
    $cantidadPersonas = @($elegidos).Count
    foreach ($usuario in @($elegidos)) {
        $bytesPersona = [int64]0
        foreach ($archivoPersona in @($usuario.Archivos)) { $bytesPersona += [int64]$archivoPersona.Bytes }
        $script:ContextoAvance = @{
            Indice = $indicePersona
            Cantidad = $cantidadPersonas
            Base = $hecho
            TotalPerfil = $bytesPersona
        }
        if (Test-Cancelado $AlCancelar) { $cancelado = $true; break }
        $persona = $usuario.Dominio + '\' + $usuario.Usuario
        Add-AvisoCopia -Lista $null -Texto ('Preparando ' + $persona) -RutaRegistro $registro -AlAviso $AlAviso
        try {
            if ($env:PROCESSOR_ARCHITEW6432) { throw 'Abre el programa con Iniciar.bat.' }
            if (-not (Test-SidDeUsuario -Sid $usuario.Sid)) { throw 'La cuenta no es válida.' }
            $cuentaEquipo = Get-CuentaDesdeSid -Sid $usuario.Sid
            if (-not $cuentaEquipo) { throw ('Windows no reconoce la cuenta ' + $persona + ' en este equipo.') }
            if ($cuentaEquipo.Usuario.ToLowerInvariant() -ne ([string]$usuario.Usuario).ToLowerInvariant() -or $cuentaEquipo.Dominio.ToLowerInvariant() -ne ([string]$usuario.Dominio).ToLowerInvariant()) {
                throw ('La cuenta ' + $persona + ' no coincide con la de este equipo.')
            }
            $rutaPerfil = New-PerfilParaCuenta -Sid $usuario.Sid -Usuario ([string]$usuario.Usuario) -Dominio ([string]$usuario.Dominio) -RequerirCarpetaDeWindows
            Add-AvisoCopia -Lista $null -Texto ($persona + ': carpeta lista en Usuarios.') -RutaRegistro $registro -AlAviso $AlAviso
        } catch {
            $fallos++
            [void]$filas.Add(@{ Persona = $persona; Listos = '0'; Distintos = '0'; Problemas = '1'; Detalle = $_.Exception.Message })
            Add-AvisoCopia -Lista $null -Texto ($persona + ': ' + $_.Exception.Message) -RutaRegistro $registro -AlAviso $AlAviso
            $indicePersona++
            continue
        }
        $carpetaUsuario = Join-Path $paquete ([string]$usuario.Carpeta)
        $copia = $null
        try {
            $copia = Copy-ArchivosAlPerfil -RutaPaqueteUsuario $carpetaUsuario -RutaPerfil $rutaPerfil -SidDueno $usuario.Sid -Archivos $usuario.Archivos -Carpetas $usuario.Carpetas -AlAvance $AlAvance -AlAviso $AlAviso -AlCancelar $AlCancelar -AlTick $AlTick -RutaRegistro $registro -TotalBytes $totalBytes -HechoInicial $hecho
            try {
                Grant-PerfilAlUsuario -RutaPerfil $rutaPerfil -Sid $usuario.Sid
            } catch {
                Add-AvisoCopia -Lista $null -Texto ($persona + ': no se pudieron dejar los permisos de la persona en su carpeta.') -RutaRegistro $registro -AlAviso $AlAviso
            }
            if (-not $copia.Cancelado -and (@($usuario.Unidades).Count -gt 0)) {
                $anotadasPerfil = 0
                try {
                    $anotadasPerfil = [int](Set-ConexionesEnPerfil -RutaPerfil $rutaPerfil -Sid $usuario.Sid -Unidades $usuario.Unidades)
                } catch {
                    $anotadasPerfil = -1
                }
                if ($anotadasPerfil -gt 0) {
                    Add-AvisoCopia -Lista $null -Texto ($persona + ': las unidades de red quedaron en el perfil. Aparecen al entrar esa persona, con su propia cuenta.') -RutaRegistro $registro -AlAviso $AlAviso
                } else {
                    Add-AvisoCopia -Lista $null -Texto ($persona + ': no se pudieron dejar las unidades de red en el perfil. Al entrar se intentará de nuevo.') -RutaRegistro $registro -AlAviso $AlAviso
                }
            }
            if (-not $copia.Cancelado) {
                try {
                    Publish-EsperaPrimerIngreso -Sid $usuario.Sid -RutaPerfil $rutaPerfil -Dominio $usuario.Dominio -Usuario $usuario.Usuario -Unidades $usuario.Unidades
                } catch {
                    $detallePub = [string]$_.Exception.Message
                    if ($detallePub -notlike 'La carpeta quedó*') {
                        $detallePub = 'La carpeta quedó en Usuarios. No se pudo guardar la copia de respaldo: ' + $detallePub
                    }
                    Add-AvisoCopia -Lista $null -Texto ($persona + ': ' + $detallePub) -RutaRegistro $registro -AlAviso $AlAviso
                }
            }
        } catch {
            try { Grant-PerfilAlUsuario -RutaPerfil $rutaPerfil -Sid $usuario.Sid } catch { }
            $fallos++
            [void]$filas.Add(@{ Persona = $persona; Listos = '0'; Distintos = '0'; Problemas = '1'; Detalle = $_.Exception.Message })
            Add-AvisoCopia -Lista $null -Texto ($persona + ': ' + $_.Exception.Message) -RutaRegistro $registro -AlAviso $AlAviso
            $indicePersona++
            continue
        }
        $hecho = [int64]$copia.Hecho
        $indicePersona++
        if ($copia.Cancelado) { $cancelado = $true }
        $detalle = 'La carpeta quedó en Usuarios. El Explorador lo crea Windows. Si al entrar falta algo, vuelve a aparecer a los pocos segundos.'
        if ($copia.Problemas -gt 0) { $detalle = 'Copiado con pendientes. ' + $detalle }
        if ($copia.Cancelado) { $detalle = 'Detenido' }
        if (-not $copia.Cancelado) { $preparados++ }
        [void]$filas.Add(@{
            Persona = $persona
            Listos = [string]$copia.Copiados
            Distintos = [string]$copia.Distintos
            Problemas = [string]$copia.Problemas
            Detalle = $detalle
        })
    }
    $resumen = 'La carpeta quedó en Usuarios, con los archivos. El Explorador lo crea Windows y no se trae el del equipo antiguo. Si al entrar falta algo, vuelve a aparecer a los pocos segundos.'
    if ($fallos -gt 0) { $resumen = 'Algunas personas no quedaron preparadas. Revisa el detalle.' }
    if ($cancelado) { $resumen = 'La preparación se detuvo antes de terminar. Se puede volver a ejecutar para continuar.' }
    Write-InformeHtml -RutaHtml (Join-Path $paquete 'ResultadoEnEquipoNuevo.html') -Titulo 'Perfiles preparados' -Resumen $resumen -Filas $filas
    $script:ContextoAvance = $null
    Update-Avance -AlAvance $AlAvance -Porcentaje 100 -PorcentajeArchivo 100 -Mensaje 'Preparación terminada'
    return @{
        Correcto = ((-not $cancelado) -and $fallos -eq 0 -and $permisosPendientes -eq 0)
        Cancelado = $cancelado
        Preparados = $preparados
        Fallos = $fallos
        PermisosPendientes = $permisosPendientes
        EquipoOrigen = $datos.Equipo
        Ruta = $paquete
        Filas = $filas
    }
}

function Resolve-CarpetaDiscoLocal {
    param([string]$Ruta)
    if ([string]::IsNullOrEmpty($Ruta)) { throw 'Elige la fuente y el destino del Disco Local D.' }
    $completa = Get-RutaCompleta -Ruta $Ruta
    if (Test-HayReparseEnCadena -Ruta $completa) { throw 'Esa carpeta es un acceso a otro lugar. Elige el disco directamente.' }
    if (Test-RutaDeSistema -RutaCompleta $completa) { throw 'No se copia Windows ni Archivos de programa.' }
    $raizSistema = [IO.Path]::GetPathRoot((Get-RutaCompleta -Ruta $env:SystemRoot))
    if ($completa.TrimEnd('\') -eq $raizSistema.TrimEnd('\')) { throw 'Elige el disco de datos, no el disco donde está Windows.' }
    return $completa
}

function Test-RutaDentroDe {
    param([string]$Ruta, [string]$Contenedor)
    $rutaLimpia = $Ruta.TrimEnd('\')
    $base = $Contenedor.TrimEnd('\')
    if ($rutaLimpia.Equals($base, [StringComparison]::OrdinalIgnoreCase)) { return $true }
    return $rutaLimpia.StartsWith($base + '\', [StringComparison]::OrdinalIgnoreCase)
}

function Get-CarpetaDiscoJuntoAlPaquete {
    param([string]$RutaSalida)
    if ([string]::IsNullOrEmpty($RutaSalida)) { throw 'Elige una carpeta.' }
    $salida = Get-RutaCompleta -Ruta $RutaSalida
    $nombrePc = Get-NombreSeguro -Nombre $env:COMPUTERNAME
    $paquete = Join-Path $salida $nombrePc
    return (Get-RutaCompleta -Ruta (Join-Path $paquete 'Disco Local D'))
}

function Assert-ParDiscoLocal {
    param(
        [string]$Origen,
        [string]$Destino,
        [bool]$JuntoAPerfiles
    )
    $origenOk = Resolve-CarpetaDiscoLocal -Ruta $Origen
    if (-not (Test-Path -LiteralPath $origenOk)) { throw 'No está la fuente del Disco Local D.' }
    $info = Get-Item -LiteralPath $origenOk -Force
    if (-not $info.PSIsContainer) { throw 'La fuente del Disco Local D tiene que ser una carpeta.' }
    if ($info.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Esa carpeta es un acceso a otro lugar. Elige el disco directamente.' }
    $destinoBase = Resolve-CarpetaDiscoLocal -Ruta $Destino
    $destinoOk = $destinoBase
    if ($JuntoAPerfiles) {
        $hoja = Split-Path -Leaf $destinoBase
        if ($hoja -ne 'Disco Local D') { $destinoOk = Join-Path $destinoBase 'Disco Local D' }
        $destinoOk = Get-RutaCompleta -Ruta $destinoOk
    }
    if (Test-RutaDentroDe -Ruta $destinoOk -Contenedor $origenOk) { throw 'El destino del Disco Local D no puede estar dentro de la fuente.' }
    if (Test-RutaDentroDe -Ruta $origenOk -Contenedor $destinoOk) { throw 'La fuente del Disco Local D no puede estar dentro del destino.' }
    return @{ Origen = $origenOk; Destino = $destinoOk }
}

function Test-NombreOmitidoDeDisco {
    param([string]$Nombre)
    if ([string]::IsNullOrEmpty($Nombre)) { return $true }
    $n = $Nombre.ToLowerInvariant()
    if ($n -eq 'system volume information') { return $true }
    if ($n -eq '$recycle.bin') { return $true }
    if ($n -eq 'recovery') { return $true }
    if ($n -eq 'config.msi') { return $true }
    if ($n -eq 'pagefile.sys') { return $true }
    if ($n -eq 'hiberfil.sys') { return $true }
    if ($n -eq 'swapfile.sys') { return $true }
    return $false
}

function Copy-ArchivoDeDisco {
    param(
        [string]$Origen,
        [string]$Destino,
        $AlCancelar,
        $AlAvance,
        [int64]$Hecho,
        [int64]$Total,
        [string]$Nombre
    )
    $origenLargo = Add-PrefijoLargo -Ruta $Origen
    $destLargo = Add-PrefijoLargo -Ruta $Destino
    if ([IO.File]::Exists($destLargo)) {
        $ya = (New-Object IO.FileInfo $destLargo).Length
        $ori = (New-Object IO.FileInfo $origenLargo).Length
        if ($ya -eq $ori) { return 'ya' }
        return 'distinto'
    }
    $padre = Split-Path -Parent $Destino
    $padreLargo = Add-PrefijoLargo -Ruta $padre
    if (-not [IO.Directory]::Exists($padreLargo)) {
        [IO.Directory]::CreateDirectory($padreLargo) | Out-Null
    }
    $parcial = $Destino + '.migracion-parcial'
    $parcialLargo = Add-PrefijoLargo -Ruta $parcial
    if ([IO.File]::Exists($parcialLargo)) { [IO.File]::Delete($parcialLargo) }
    $entrada = $null
    $salida = $null
    $movido = $false
    try {
        $entrada = New-Object IO.FileStream ($origenLargo, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite, 1048576, [IO.FileOptions]::SequentialScan)
        $salida = New-Object IO.FileStream ($parcialLargo, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None, 1048576, [IO.FileOptions]::SequentialScan)
        $buffer = New-Object byte[] 1048576
        $copiados = [int64]0
        $desde = 0
        while ($true) {
            $leidos = $entrada.Read($buffer, 0, $buffer.Length)
            if ($leidos -le 0) { break }
            if (Test-Cancelado $AlCancelar) { return 'detenido' }
            $salida.Write($buffer, 0, $leidos)
            $copiados += [int64]$leidos
            $desde += $leidos
            if ($desde -ge 8388608) {
                $desde = 0
                $pct = Get-PorcentajeCopia -Parte ($Hecho + $copiados) -Total $Total
                $pa = 0
                if ($entrada.Length -gt 0) { $pa = Get-PorcentajeCopia -Parte $copiados -Total $entrada.Length }
                Update-Avance -AlAvance $AlAvance -Porcentaje $pct -PorcentajeArchivo $pa -Mensaje ('Disco Local D · ' + $pct.ToString() + '% · ' + $Nombre)
            }
        }
        $salida.Flush()
        $salida.Dispose(); $salida = $null
        $entrada.Dispose(); $entrada = $null
        if (Move-ParcialAFinal -Destino $Destino -BytesEsperados $copiados) { $movido = $true }
        if (-not $movido) { return 'problema' }
        return 'copiado'
    } finally {
        if ($salida) { $salida.Dispose() }
        if ($entrada) { $entrada.Dispose() }
        if (-not $movido -and [IO.File]::Exists($parcialLargo)) {
            try { [IO.File]::Delete($parcialLargo) } catch { }
        }
    }
}

function Copy-DiscoLocal {
    param(
        [string]$Origen,
        [string]$Destino,
        $AlAvance,
        $AlAviso,
        $AlCancelar,
        $AlTick
    )
    if (-not [IO.Directory]::Exists((Add-PrefijoLargo -Ruta $Destino))) {
        [IO.Directory]::CreateDirectory((Add-PrefijoLargo -Ruta $Destino)) | Out-Null
    }
    $prefijoOrigen = $Origen.TrimEnd('\') + '\'
    $prefijoDestino = $Destino.TrimEnd('\') + '\'
    $archivos = New-Object System.Collections.ArrayList
    $pila = New-Object System.Collections.Stack
    $pila.Push('|' + $Origen)
    $vistos = 0
    $cancelado = $false
    while ($pila.Count -gt 0) {
        if (Test-Cancelado $AlCancelar) { $cancelado = $true; break }
        $marca = [string]$pila.Pop()
        $corte = $marca.IndexOf('|')
        if ($corte -lt 0) { continue }
        $relativa = $marca.Substring(0, $corte)
        $actual = $marca.Substring($corte + 1)
        $listado = Get-ListadoAtendiendoVentana -Ruta $actual -AlTick $AlTick -AlCancelar $AlCancelar
        if ([string]::IsNullOrEmpty($listado) -or $listado.StartsWith('ERR')) { continue }
        $lineas = $listado.Split([char[]]@(10), [StringSplitOptions]::RemoveEmptyEntries)
        foreach ($linea in @($lineas)) {
            if ($linea -eq 'OK') { continue }
            $vistos++
            if ($vistos % 40 -eq 0) {
                if ($AlTick) { & $AlTick }
                if (Test-Cancelado $AlCancelar) { $cancelado = $true; break }
            }
            if ($vistos -gt 2000000) { break }
            $trozos = $linea.Split([char[]]@(9), 3)
            if ($trozos.Length -lt 3) { continue }
            $atributos = [uint32]0
            $tamano = [int64]0
            try {
                $atributos = [uint32]$trozos[0]
                $tamano = [int64]$trozos[1]
            } catch { continue }
            $nombre = $trozos[2].TrimEnd([char]13)
            if (Test-NombreOmitidoDeDisco -Nombre $nombre) { continue }
            if (-not (Test-SegmentoSimple -Nombre $nombre)) { continue }
            $fisica = Join-Path $actual $nombre
            $completa = ''
            try { $completa = Get-RutaCompleta -Ruta $fisica } catch { continue }
            if (-not $completa.StartsWith($prefijoOrigen, [StringComparison]::OrdinalIgnoreCase)) { continue }
            $esDir = ($atributos -band 16) -ne 0
            $esUnion = ($atributos -band 1024) -ne 0
            if ($esUnion) { continue }
            $siguiente = $nombre
            if (-not [string]::IsNullOrEmpty($relativa)) { $siguiente = $relativa + '\' + $nombre }
            if ($esDir) {
                $pila.Push($siguiente + '|' + $completa)
                continue
            }
            [void]$archivos.Add(@{ Relativa = $siguiente; Origen = $completa; Bytes = $tamano })
        }
    }
    $total = [int64]0
    foreach ($archivo in @($archivos)) { $total += [int64]$archivo.Bytes }
    $hecho = [int64]0
    $copiados = 0
    $omitidos = 0
    $problemas = 0
    Update-Avance -AlAvance $AlAvance -Porcentaje 0 -PorcentajeArchivo 0 -Mensaje 'Disco Local D'
    foreach ($archivo in @($archivos)) {
        if (Test-Cancelado $AlCancelar) { $cancelado = $true; break }
        $rel = [string]$archivo.Relativa
        $destinoArchivo = Join-Path $Destino $rel
        $destinoCompleto = ''
        try { $destinoCompleto = Get-RutaCompleta -Ruta $destinoArchivo } catch { $problemas++; continue }
        if (-not $destinoCompleto.StartsWith($prefijoDestino, [StringComparison]::OrdinalIgnoreCase)) { $problemas++; continue }
        $estado = 'problema'
        try {
            $estado = Copy-ArchivoDeDisco -Origen ([string]$archivo.Origen) -Destino $destinoCompleto -AlCancelar $AlCancelar -AlAvance $AlAvance -Hecho $hecho -Total $total -Nombre $rel
        } catch {
            $estado = 'problema'
        }
        if ($estado -eq 'detenido') { $cancelado = $true; break }
        if ($estado -eq 'copiado' -or $estado -eq 'ya') { $copiados++ }
        elseif ($estado -eq 'distinto') { $omitidos++ }
        else { $problemas++ }
        $hecho += [int64]$archivo.Bytes
        $pct = Get-PorcentajeCopia -Parte $hecho -Total $total
        Update-Avance -AlAvance $AlAvance -Porcentaje $pct -PorcentajeArchivo 100 -Mensaje ('Disco Local D · ' + $pct.ToString() + '% · ' + $rel)
    }
    try { Repair-NombresParciales -Raiz $Destino } catch { }
    $texto = 'Disco Local D listo. Archivos copiados: ' + $copiados + '. Sin reemplazar: ' + $omitidos + '. Pendientes: ' + $problemas
    if ($cancelado) { $texto = 'La copia del Disco Local D se detuvo.' }
    Add-AvisoCopia -Lista $null -Texto $texto -RutaRegistro '' -AlAviso $AlAviso
    return @{
        Cancelado = $cancelado
        Copiados = $copiados
        Omitidos = $omitidos
        Problemas = $problemas
        Destino = $Destino
    }
}
