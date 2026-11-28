# Informe legible de la copia. No carga nada desde internet.
$ErrorActionPreference = 'Stop'

function Write-InformeHtml {
    param(
        [string]$RutaHtml,
        [string]$Titulo,
        [string]$Resumen,
        $Filas
    )
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('<!DOCTYPE html>')
    [void]$sb.AppendLine('<html lang="es"><head><meta charset="utf-8">')
    [void]$sb.AppendLine('<title>Resultado de la copia</title>')
    [void]$sb.AppendLine('<style>')
    [void]$sb.AppendLine('body{font-family:Segoe UI,sans-serif;margin:32px;color:#1c2833;background:#f7f5f2;}')
    [void]$sb.AppendLine('h1{font-size:22px;} table{border-collapse:collapse;width:100%;background:#fff;}')
    [void]$sb.AppendLine('th,td{border:1px solid #d5d0c8;padding:8px 10px;text-align:left;vertical-align:top;}')
    [void]$sb.AppendLine('th{background:#1b3a4b;color:#fff;}')
    [void]$sb.AppendLine('</style></head><body>')
    [void]$sb.AppendLine('<h1>' + (ConvertTo-TextoHtml -Texto $Titulo) + '</h1>')
    [void]$sb.AppendLine('<p>' + (ConvertTo-TextoHtml -Texto $Resumen) + '</p>')
    [void]$sb.AppendLine('<table><tr><th>Persona</th><th>Archivos listos</th><th>No se reemplazaron</th><th>Con problema</th><th>Detalle</th></tr>')
    foreach ($fila in @($Filas)) {
        [void]$sb.AppendLine('<tr><td>' + (ConvertTo-TextoHtml -Texto ([string]$fila.Persona)) + '</td><td>' + (ConvertTo-TextoHtml -Texto ([string]$fila.Listos)) + '</td><td>' + (ConvertTo-TextoHtml -Texto ([string]$fila.Distintos)) + '</td><td>' + (ConvertTo-TextoHtml -Texto ([string]$fila.Problemas)) + '</td><td>' + (ConvertTo-TextoHtml -Texto ([string]$fila.Detalle)) + '</td></tr>')
    }
    [void]$sb.AppendLine('</table>')
    [void]$sb.AppendLine('<p>Este informe solo describe la copia de Escritorio, Documentos, Descargas, Imágenes, Música y Vídeos.</p>')
    [void]$sb.AppendLine('</body></html>')
    $utf8 = New-Object System.Text.UTF8Encoding $true
    [IO.File]::WriteAllText($RutaHtml, $sb.ToString(), $utf8)
}

function Write-LeemePaquete {
    param([string]$RutaArchivo, [string]$Equipo)
    $texto = @"
Copia de carpetas del equipo $Equipo

Aquí están Escritorio, Documentos, Descargas, Imágenes, Música y Vídeos de las personas elegidas.

Lleva esta carpeta al equipo nuevo, ábrela con el mismo programa y elige "Este es el equipo nuevo".

No borres esta carpeta hasta comprobar que cada persona vio sus archivos al entrar por primera vez.

El programa no copia programas ni contraseñas, y no borra nada del equipo antiguo.
"@
    $utf8 = New-Object System.Text.UTF8Encoding $true
    [IO.File]::WriteAllText($RutaArchivo, $texto.Trim() + "`r`n", $utf8)
}
