# Archivo de control del paquete. Solo lee los datos previstos.
$ErrorActionPreference = 'Stop'

function Write-DatosMigracion {
    param(
        [string]$RutaArchivo,
        [string]$Equipo,
        [string]$Sistema,
        [string]$Fecha,
        $Usuarios
    )
    $ajustes = New-Object System.Xml.XmlWriterSettings
    $ajustes.Indent = $true
    $ajustes.Encoding = New-Object System.Text.UTF8Encoding $true
    $ajustes.CloseOutput = $true
    $escritor = $null
    try {
        $escritor = [System.Xml.XmlWriter]::Create($RutaArchivo, $ajustes)
        $escritor.WriteStartDocument()
        $escritor.WriteStartElement('migracion')
        $escritor.WriteAttributeString('formato', '1')
        $escritor.WriteAttributeString('herramienta', [string]$script:VersionHerramienta)
        $escritor.WriteStartElement('equipo')
        $escritor.WriteAttributeString('nombre', $Equipo)
        $escritor.WriteAttributeString('sistema', $Sistema)
        $escritor.WriteAttributeString('fecha', $Fecha)
        $escritor.WriteEndElement()
        foreach ($usuario in @($Usuarios)) {
            $escritor.WriteStartElement('usuario')
            $escritor.WriteAttributeString('cuenta', [string]$usuario.Usuario)
            $escritor.WriteAttributeString('dominio', [string]$usuario.Dominio)
            $escritor.WriteAttributeString('sid', [string]$usuario.Sid)
            $escritor.WriteAttributeString('carpeta', [string]$usuario.Carpeta)
            foreach ($carpeta in @($usuario.Carpetas)) {
                if ([string]::IsNullOrEmpty([string]$carpeta)) { continue }
                $escritor.WriteStartElement('carpeta')
                $escritor.WriteAttributeString('nombre', [string]$carpeta)
                $escritor.WriteEndElement()
            }
            foreach ($aviso in @($usuario.Avisos)) {
                if ([string]::IsNullOrEmpty([string]$aviso)) { continue }
                $escritor.WriteStartElement('aviso')
                $escritor.WriteAttributeString('texto', [string]$aviso)
                $escritor.WriteEndElement()
            }
            if ($usuario.Unidades) {
                foreach ($unidad in @($usuario.Unidades)) {
                    if (-not $unidad) { continue }
                    $escritor.WriteStartElement('unidad')
                    $escritor.WriteAttributeString('letra', [string]$unidad.Letra)
                    $escritor.WriteAttributeString('ruta', [string]$unidad.Ruta)
                    $escritor.WriteAttributeString('cuenta', [string]$unidad.Cuenta)
                    $escritor.WriteEndElement()
                }
            }
            foreach ($archivo in @($usuario.Archivos)) {
                $escritor.WriteStartElement('archivo')
                $escritor.WriteAttributeString('ruta', [string]$archivo.Ruta)
                $escritor.WriteAttributeString('sha256', [string]$archivo.Sha256)
                $escritor.WriteAttributeString('bytes', [string]$archivo.Bytes)
                $escritor.WriteEndElement()
            }
            $escritor.WriteEndElement()
        }
        $escritor.WriteEndElement()
        $escritor.WriteEndDocument()
    } finally {
        if ($escritor) { $escritor.Close() }
    }
}

function Add-AvisoLimitado {
    param($Lista, [string]$Texto, [ref]$Extra)
    if ($Lista.Count -lt 200) {
        [void]$Lista.Add($Texto)
    } else {
        $Extra.Value = [int]$Extra.Value + 1
    }
}

function Read-DatosMigracion {
    param([string]$RutaXml)
    if (-not (Test-Path -LiteralPath $RutaXml)) {
        throw 'No se encontró el archivo de control de la copia.'
    }
    $crudo = [IO.File]::ReadAllText($RutaXml)
    if ($crudo.IndexOf('<!DOCTYPE', [StringComparison]::OrdinalIgnoreCase) -ge 0) {
        throw 'El archivo de control no es válido.'
    }
    if ($crudo.IndexOf('<!ENTITY', [StringComparison]::OrdinalIgnoreCase) -ge 0) {
        throw 'El archivo de control no es válido.'
    }
    $ajustes = New-Object System.Xml.XmlReaderSettings
    $ajustes.IgnoreComments = $true
    $ajustes.IgnoreProcessingInstructions = $true
    $ajustes.XmlResolver = $null
    $ajustes.MaxCharactersInDocument = 536870912
    try { $ajustes.MaxCharactersFromEntities = 0 } catch { }
    try { $ajustes.ProhibitDtd = $true } catch { }
    $lector = $null
    $formatoVisto = $false
    $equipo = ''
    $sistema = ''
    $fecha = ''
    $usuarios = New-Object System.Collections.ArrayList
    $actual = $null
    $sids = New-Object System.Collections.Hashtable
    try {
        $lector = [System.Xml.XmlReader]::Create($RutaXml, $ajustes)
        while ($lector.Read()) {
            if ($lector.NodeType -ne [System.Xml.XmlNodeType]::Element) { continue }
            $nombre = $lector.Name
            if ($nombre -eq 'migracion') {
                if ($lector.GetAttribute('formato') -ne '1') {
                    throw 'Esta copia se hizo con otra versión del programa.'
                }
                $formatoVisto = $true
            } elseif ($nombre -eq 'equipo') {
                $equipo = [string]$lector.GetAttribute('nombre')
                $sistema = [string]$lector.GetAttribute('sistema')
                $fecha = [string]$lector.GetAttribute('fecha')
                if ([string]::IsNullOrEmpty($equipo) -or $equipo.Length -gt 64) {
                    throw 'El archivo de control no indica el equipo de origen.'
                }
                if ($sistema.Length -gt 160) { throw 'El archivo de control no es válido.' }
                if ($fecha.Length -gt 40) { throw 'El archivo de control no es válido.' }
            } elseif ($nombre -eq 'usuario') {
                $cuenta = [string]$lector.GetAttribute('cuenta')
                $dominio = [string]$lector.GetAttribute('dominio')
                $sid = [string]$lector.GetAttribute('sid')
                $carpeta = [string]$lector.GetAttribute('carpeta')
                if (-not (Test-NombreCuenta -Nombre $cuenta)) { throw 'Hay una cuenta con un nombre no válido.' }
                if (-not (Test-NombreDominio -Nombre $dominio)) { throw 'Hay un dominio con un nombre no válido.' }
                if (-not (Test-SidDeUsuario -Sid $sid)) { throw 'Hay un identificador de cuenta no válido.' }
                if (-not (Test-SegmentoSimple -Nombre $carpeta)) { throw 'Hay una carpeta de persona no válida.' }
                if ($sids.ContainsKey($sid)) { throw 'El archivo de control repite una cuenta.' }
                $sids[$sid] = $true
                $actual = @{
                    Usuario = $cuenta
                    Dominio = $dominio
                    Sid     = $sid
                    Carpeta = $carpeta
                    Carpetas = New-Object System.Collections.ArrayList
                    Archivos = New-Object System.Collections.ArrayList
                    Avisos  = New-Object System.Collections.ArrayList
                    Unidades = New-Object System.Collections.ArrayList
                    Rutas   = New-Object System.Collections.Hashtable
                }
                [void]$usuarios.Add($actual)
            } elseif ($nombre -eq 'carpeta') {
                if (-not $actual) { throw 'El archivo de control no es válido.' }
                $cn = [string]$lector.GetAttribute('nombre')
                $permitida = $false
                foreach ($item in (Get-CarpetasPermitidas)) {
                    if ($item -eq $cn) { $permitida = $true; break }
                }
                if (-not $permitida) { throw 'El archivo de control incluye una carpeta que este programa no copia.' }
                [void]$actual.Carpetas.Add($cn)
            } elseif ($nombre -eq 'unidad') {
                if (-not $actual) { throw 'El archivo de control no es válido.' }
                if ($actual.Unidades.Count -ge 32) { throw 'El archivo de control trae demasiadas unidades de red.' }
                $letra = [string]$lector.GetAttribute('letra')
                $rutaUnc = [string]$lector.GetAttribute('ruta')
                $cuentaUnc = [string]$lector.GetAttribute('cuenta')
                if (-not (Test-LetraDeUnidad -Letra $letra)) { throw 'El archivo de control trae una unidad de red no válida.' }
                if (-not (Test-RutaUnc -Ruta $rutaUnc)) { throw 'El archivo de control trae una unidad de red no válida.' }
                if (-not (Test-CuentaDeConexion -Cuenta $cuentaUnc)) { throw 'El archivo de control trae una unidad de red no válida.' }
                [void]$actual.Unidades.Add(@{ Letra = $letra.ToUpperInvariant(); Ruta = $rutaUnc; Cuenta = $cuentaUnc })
            } elseif ($nombre -eq 'archivo') {
                if (-not $actual) { throw 'El archivo de control no es válido.' }
                $rel = [string]$lector.GetAttribute('ruta')
                $hash = [string]$lector.GetAttribute('sha256')
                $bytesTexto = [string]$lector.GetAttribute('bytes')
                if (-not (Test-RutaRelativaPermitida -Ruta $rel)) {
                    throw 'El archivo de control pide copiar algo fuera de las carpetas permitidas.'
                }
                if ($hash -notmatch '^[a-f0-9]{64}$') { throw 'El archivo de control trae una comprobación dañada.' }
                if ($bytesTexto -notmatch '^\d{1,18}$') {
                    throw 'El archivo de control trae un tamaño no válido.'
                }
                $bytes = [int64]$bytesTexto
                if ($actual.Rutas.ContainsKey($rel)) { throw 'El archivo de control repite un archivo.' }
                $actual.Rutas[$rel] = $true
                [void]$actual.Archivos.Add(@{ Ruta = $rel; Sha256 = $hash; Bytes = $bytes })
            } elseif ($nombre -eq 'aviso') {
                if (-not $actual) { continue }
                $texto = [string]$lector.GetAttribute('texto')
                if ($texto.Length -gt 500) { $texto = $texto.Substring(0, 500) }
                [void]$actual.Avisos.Add($texto)
            }
        }
    } finally {
        if ($lector) { $lector.Close() }
    }
    if (-not $formatoVisto) { throw 'El archivo de control no es válido.' }
    if ([string]::IsNullOrEmpty($equipo)) { throw 'El archivo de control no indica el equipo de origen.' }
    return @{
        Equipo   = $equipo
        Sistema  = $sistema
        Fecha    = $fecha
        Usuarios = $usuarios
    }
}

function Resolve-CarpetaPaquete {
    param([string]$RutaElegida)
    $completa = Get-RutaCompleta -Ruta $RutaElegida
    $directo = Join-Path $completa 'DatosMigracion.xml'
    if (Test-Path -LiteralPath $directo) { return $completa }
    if (-not (Test-Path -LiteralPath $completa)) {
        throw 'No existe la carpeta de la copia.'
    }
    $encontradas = New-Object System.Collections.ArrayList
    foreach ($hijo in @(Get-ChildItem -LiteralPath $completa)) {
        if (-not $hijo.PSIsContainer) { continue }
        $candidato = Join-Path $hijo.FullName 'DatosMigracion.xml'
        if (Test-Path -LiteralPath $candidato) { [void]$encontradas.Add($hijo.FullName) }
    }
    if ($encontradas.Count -eq 1) { return [string]$encontradas[0] }
    if ($encontradas.Count -gt 1) {
        throw 'Hay varias copias en esa carpeta. Elige la carpeta del equipo.'
    }
    throw 'En esa carpeta no está el archivo de control de la copia.'
}
