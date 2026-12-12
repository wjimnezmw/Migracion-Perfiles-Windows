# Registro de versiones. La ventana lee Notas_de_version.md.
# Cada versión nueva se anota al final de ese archivo, con el título
# ## número — fecha y una viñeta por cambio. No hace falta modificar este archivo.

function Format-TextoNota {
    param([string]$Texto)
    if ([string]::IsNullOrEmpty($Texto)) { return '' }
    return ($Texto -replace '\*\*', '').Trim()
}

function Get-NotasDeVersion {
    $vacias = @()
    if ([string]::IsNullOrEmpty($script:RaizHerramienta)) { return $vacias }
    $ruta = Join-Path $script:RaizHerramienta 'Notas_de_version.md'
    if (-not (Test-Path -LiteralPath $ruta)) { return $vacias }
    $texto = ''
    try {
        $texto = [System.IO.File]::ReadAllText($ruta)
    } catch {
        return $vacias
    }
    $encontradas = New-Object System.Collections.ArrayList
    $actual = $null
    foreach ($linea in ($texto -split "`r`n|`n|`r")) {
        if ($linea -match '^##\s+(\d+\.\d+\.\d+)\b(.*)$') {
            if ($actual) { [void]$encontradas.Add($actual) }
            $resto = [string]$Matches[2]
            $resto = ($resto -replace '^[\s\-–—]+', '').Trim()
            $actual = [pscustomobject]@{
                EsGrupo = $false
                Version = [string]$Matches[1]
                Encabezado = (Format-TextoNota -Texto $resto)
                Cambios = 0
                Lineas = (New-Object System.Collections.ArrayList)
            }
            continue
        }
        if ($linea -match '^##\s+') {
            if ($actual) {
                [void]$encontradas.Add($actual)
                $actual = $null
            }
            continue
        }
        if (-not $actual) { continue }
        $limpio = (Format-TextoNota -Texto $linea)
        if ($limpio -eq '') { continue }
        if ($limpio.StartsWith('- ')) {
            $cambio = $limpio.Substring(2).Trim()
            if ($cambio -eq '') { continue }
            [void]$actual.Lineas.Add([pscustomobject]@{ Tipo = 'cambio'; Texto = $cambio })
            $actual.Cambios = [int]$actual.Cambios + 1
        } else {
            [void]$actual.Lineas.Add([pscustomobject]@{ Tipo = 'texto'; Texto = $limpio })
        }
    }
    if ($actual) { [void]$encontradas.Add($actual) }
    if ($encontradas.Count -eq 0) { return $vacias }
    $vector = @($encontradas.ToArray())
    [void][array]::Reverse($vector)
    return $vector
}
