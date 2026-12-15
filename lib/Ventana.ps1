# Ventana del programa. No abre páginas ni conexiones.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

function Initialize-EstiloVentana {
    if ($script:estiloListo) { return }
    try {
        [System.Windows.Forms.Application]::SetUnhandledExceptionMode([System.Windows.Forms.UnhandledExceptionMode]::CatchException)
    } catch { }
    try { [System.Windows.Forms.Application]::EnableVisualStyles() } catch { }
    try { [System.Windows.Forms.Application]::SetCompatibleTextRenderingDefault($false) } catch { }
    try {
        [System.Windows.Forms.Application]::add_ThreadException({
            try {
                $texto = 'Aviso: ' + $_.Exception.Message
                if ($script:ui -and $script:ui.Registro) { Add-LineaPantalla -Texto $texto }
            } catch { }
        })
    } catch { }
    $script:ColorNoche = [System.Drawing.Color]::FromArgb(25, 52, 26)
    $script:ColorLima = [System.Drawing.Color]::FromArgb(128, 188, 0)
    $script:ColorGris = [System.Drawing.Color]::FromArgb(96, 96, 96)
    $script:ColorCarril = [System.Drawing.Color]::FromArgb(48, 48, 48)
    $script:ColorHoja = [System.Drawing.Color]::FromArgb(0, 125, 50)
    $script:ColorApartada = [System.Drawing.Color]::FromArgb(186, 236, 198)
    $script:ColorArena = [System.Drawing.Color]::FromArgb(214, 209, 202)
    $script:AnchoBarra = 248
    $script:estiloListo = $true
}

function Get-FuenteMarca {
    param(
        [single]$Tamano,
        [System.Drawing.FontStyle]$Estilo = 'Regular'
    )
    foreach ($nombre in @('Futura', 'Futura Bk BT', 'Futura Md BT', 'Calibri', 'Arial')) {
        $fuente = $null
        try { $fuente = New-Object System.Drawing.Font($nombre, $Tamano, $Estilo) } catch { $fuente = $null }
        if ($fuente -and $fuente.FontFamily.Name -eq $nombre) { return $fuente }
        if ($fuente) { $fuente.Dispose() }
    }
    return New-Object System.Drawing.Font('Microsoft Sans Serif', $Tamano, $Estilo)
}

function Set-RegionRedonda {
    param($Control, [int]$Radio)
    $ancho = [int]$Control.Width
    $alto = [int]$Control.Height
    if ($ancho -lt 8 -or $alto -lt 8) { return }
    $radio = $Radio
    $tope = [int]([Math]::Min($ancho, $alto) / 2) - 1
    if ($radio -gt $tope) { $radio = $tope }
    if ($radio -lt 2) { $radio = 2 }
    $ruta = New-TrazoRedondo -Ancho $ancho -Alto $alto -Radio $radio
    $region = New-Object System.Drawing.Region $ruta
    $ruta.Dispose()
    $anterior = $Control.Region
    $Control.Region = $region
    if ($anterior) { $anterior.Dispose() }
}

function Set-BotonPlano {
    param($Boton, [System.Drawing.Color]$Fondo, [System.Drawing.Color]$Texto, [single]$Tamano = 9)
    $Boton.FlatStyle = 'Flat'
    $Boton.FlatAppearance.BorderSize = 0
    $Boton.FlatAppearance.MouseOverBackColor = $Fondo
    $Boton.FlatAppearance.MouseDownBackColor = $Fondo
    $Boton.BackColor = $Fondo
    $Boton.ForeColor = $Texto
    $Boton.Cursor = [System.Windows.Forms.Cursors]::Hand
    $Boton.Font = Get-FuenteMarca -Tamano $Tamano -Estilo Bold
    $Boton.UseVisualStyleBackColor = $false
    if ($Boton.Tag -ne 'redondo') {
        $Boton.Tag = 'redondo'
        $Boton.Add_SizeChanged({
            $radio = [int]($this.Height / 2)
            Set-RegionRedonda -Control $this -Radio $radio
        })
    }
    $radioInicial = [int]($Boton.Height / 2)
    Set-RegionRedonda -Control $Boton -Radio $radioInicial
}

function Get-RutaFondoMarca {
    if ([string]::IsNullOrEmpty($script:RaizHerramienta)) { return '' }
    foreach ($nombre in @('Fondo2.jpeg', 'Fondo2.jpg')) {
        $ruta = Join-Path $script:RaizHerramienta (Join-Path '.mcv' $nombre)
        if (Test-Path -LiteralPath $ruta) { return $ruta }
    }
    return ''
}

function New-MapaFondo {
    param($Imagen, [int]$Ancho, [int]$Alto)
    if (-not $Imagen -or $Ancho -lt 2 -or $Alto -lt 2) { return $null }
    $mapa = $null
    $g = $null
    try {
        $mapa = New-Object System.Drawing.Bitmap $Ancho, $Alto
        $g = [System.Drawing.Graphics]::FromImage($mapa)
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $g.Clear($script:ColorNoche)
        $escala = [Math]::Max(($Ancho / [double]$Imagen.Width), ($Alto / [double]$Imagen.Height))
        $dw = [int][Math]::Ceiling($Imagen.Width * $escala)
        $dh = [int][Math]::Ceiling($Imagen.Height * $escala)
        if ($dw -lt 1) { $dw = 1 }
        if ($dh -lt 1) { $dh = 1 }
        $dx = [int](($Ancho - $dw) / 2)
        $dy = [int](($Alto - $dh) / 2)
        $g.DrawImage($Imagen, (New-Object System.Drawing.Rectangle $dx, $dy, $dw, $dh))
        return $mapa
    } catch {
        if ($mapa) { $mapa.Dispose() }
        return $null
    } finally {
        if ($g) { $g.Dispose() }
    }
}

function New-RecorteFondo {
    param($Mapa, [int]$X, [int]$Y, [int]$Ancho, [int]$Alto)
    if (-not $Mapa -or $Ancho -lt 1 -or $Alto -lt 1) { return $null }
    if ($X -lt 0) { $Ancho = $Ancho + $X; $X = 0 }
    if ($Y -lt 0) { $Alto = $Alto + $Y; $Y = 0 }
    if ($X -ge $Mapa.Width -or $Y -ge $Mapa.Height) { return $null }
    if (($X + $Ancho) -gt $Mapa.Width) { $Ancho = $Mapa.Width - $X }
    if (($Y + $Alto) -gt $Mapa.Height) { $Alto = $Mapa.Height - $Y }
    if ($Ancho -lt 1 -or $Alto -lt 1) { return $null }
    $recorte = $null
    $g = $null
    try {
        $recorte = New-Object System.Drawing.Bitmap $Ancho, $Alto
        $g = [System.Drawing.Graphics]::FromImage($recorte)
        $origen = New-Object System.Drawing.Rectangle $X, $Y, $Ancho, $Alto
        $destino = New-Object System.Drawing.Rectangle 0, 0, $Ancho, $Alto
        $g.DrawImage($Mapa, $destino, $origen, [System.Drawing.GraphicsUnit]::Pixel)
        return $recorte
    } catch {
        if ($recorte) { $recorte.Dispose() }
        return $null
    } finally {
        if ($g) { $g.Dispose() }
    }
}

function Set-ImagenDeFondo {
    param($Control, $Imagen)
    if (-not $Control) {
        if ($Imagen) { $Imagen.Dispose() }
        return
    }
    $vieja = $Control.BackgroundImage
    $Control.BackgroundImageLayout = [System.Windows.Forms.ImageLayout]::None
    $Control.BackgroundImage = $Imagen
    if ($vieja -and -not [object]::ReferenceEquals($vieja, $Imagen)) {
        $esOriginal = ($script:ui -and $script:ui.ImagenFondo -and [object]::ReferenceEquals($vieja, $script:ui.ImagenFondo))
        if (-not $esOriginal) {
            try { $vieja.Dispose() } catch { }
        }
    }
}

function Enable-DobleBuffer {
    param($Control)
    if (-not $Control) { return }
    try {
        $bandera = [Reflection.BindingFlags]::Instance -bor [Reflection.BindingFlags]::NonPublic
        $propiedad = [System.Windows.Forms.Control].GetProperty('DoubleBuffered', $bandera)
        if ($propiedad) { $propiedad.SetValue($Control, $true, $null) }
    } catch { }
}

function Update-FondoVentana {
    if (-not $script:ui -or -not $script:ui.Formulario -or -not $script:ui.ImagenFondo) { return }
    $w = [int]$script:ui.Formulario.ClientSize.Width
    $h = [int]$script:ui.Formulario.ClientSize.Height
    if ($w -lt 300 -or $h -lt 300) { return }
    $mapaYa = $script:ui.MapaFondo
    if ($mapaYa -and $mapaYa.Width -eq $w -and $mapaYa.Height -eq $h -and $script:ui.Formulario.BackgroundImage) { return }
    $mapa = New-MapaFondo -Imagen $script:ui.ImagenFondo -Ancho $w -Alto $h
    if (-not $mapa) { return }
    Set-ImagenDeFondo -Control $script:ui.Formulario -Imagen $mapa
    $script:ui.MapaFondo = $mapa
    if ($script:ui.Modo) {
        $barraImg = New-RecorteFondo -Mapa $mapa -X ([int]$script:ui.Modo.Left) -Y ([int]$script:ui.Modo.Top) -Ancho ([int]$script:ui.Modo.Width) -Alto ([int]$script:ui.Modo.Height)
        Set-ImagenDeFondo -Control $script:ui.Modo -Imagen $barraImg
    }
    if ($script:ui.Cabecera) {
        $cabeceraImg = New-RecorteFondo -Mapa $mapa -X ([int]$script:ui.Cabecera.Left) -Y ([int]$script:ui.Cabecera.Top) -Ancho ([int]$script:ui.Cabecera.Width) -Alto ([int]$script:ui.Cabecera.Height)
        Set-ImagenDeFondo -Control $script:ui.Cabecera -Imagen $cabeceraImg
    }
    foreach ($control in @($script:ui.Antiguo, $script:ui.Nuevo, $script:ui.SinSuspension, $script:ui.Titulo, $script:ui.Subtitulo, $script:ui.Pie, $script:ui.Modo, $script:ui.Cabecera)) {
        if ($control) { $control.Invalidate() }
    }
}

function Update-DisposicionVentana {
    if ($script:organizando) { return }
    if (-not $script:ui -or -not $script:ui.Formulario) { return }
    $script:organizando = $true
    try {
        $cliente = $script:ui.Formulario.ClientSize
        $w = [int]$cliente.Width
        $h = [int]$cliente.Height
        if ($w -lt 300 -or $h -lt 300) { return }
        $barra = 248
        if ($script:AnchoBarra) { $barra = [int]$script:AnchoBarra }
        $margen = 14
        $script:ui.Modo.SetBounds(0, 0, $barra, $h)
        if ($script:ui.Antiguo) { $script:ui.Antiguo.SetBounds(16, 112, ($barra - 32), 36) }
        if ($script:ui.Nuevo) { $script:ui.Nuevo.SetBounds(16, 154, ($barra - 32), 36) }
        if ($script:ui.BotonInventario) { $script:ui.BotonInventario.SetBounds(16, 220, ($barra - 32), 38) }
        if ($script:ui.BotonComparar) { $script:ui.BotonComparar.SetBounds(16, 266, ($barra - 32), 38) }
        if ($script:ui.SinSuspension -and $script:ui.BotonComparar) {
            $bajoComparar = [int]$script:ui.BotonComparar.Top + [int]$script:ui.BotonComparar.Height + 8
            $script:ui.SinSuspension.SetBounds(16, $bajoComparar, ($barra - 32), 28)
            $medida = [System.Windows.Forms.TextRenderer]::MeasureText([string]$script:ui.SinSuspension.Text, $script:ui.SinSuspension.Font)
            $margenCaja = [int](($barra - 32 - [int]$medida.Width - 22) / 2)
            if ($margenCaja -lt 8) { $margenCaja = 8 }
            $script:ui.SinSuspension.Padding = New-Object System.Windows.Forms.Padding($margenCaja, 3, 8, 0)
        }
        if ($script:ui.BotonNotas) {
            $script:ui.BotonNotas.SetBounds(16, ($h - 34 - 12 - 38), ($barra - 32), 38)
        }
        $izq = $barra + $margen
        $ancho = [Math]::Max(280, $w - $izq - $margen)
        $script:ui.Cabecera.SetBounds($izq, $margen, $ancho, 96)
        if ($script:ui.Titulo) { $script:ui.Titulo.Location = New-Object System.Drawing.Point 20, 16 }
        if ($script:ui.Subtitulo) {
            $script:ui.Subtitulo.Location = New-Object System.Drawing.Point 22, 54
            $script:ui.Subtitulo.MaximumSize = New-Object System.Drawing.Size ([Math]::Max(160, $ancho - 36), 36)
        }
        $yRuta = $margen + 104
        $script:ui.FilaRuta.SetBounds($izq, $yRuta, $ancho, 42)
        $script:ui.Ruta.Width = [Math]::Max(160, $ancho - 330)
        $script:ui.Examinar.Left = [Math]::Max(280, $ancho - 140)
        $extraDisco = 28
        if ($script:ui.DiscoOpcion -and $script:ui.DiscoOpcion.Checked) { $extraDisco = 68 }
        if ($script:ui.FilaDisco) {
            $script:ui.FilaDisco.SetBounds($izq, ($yRuta + 42), $ancho, $extraDisco)
            $muestraDisco = $script:ui.DiscoOpcion.Checked
            $script:ui.FuenteEtiqueta.Visible = $muestraDisco
            $script:ui.FuenteDisco.Visible = $muestraDisco
            $script:ui.ElegirFuente.Visible = $muestraDisco
            $discoConPerfiles = $false
            if ($muestraDisco -and $script:ui.Antiguo.Checked) {
                foreach ($itemDisco in @($script:ui.Lista.Items)) {
                    if ($itemDisco.Checked) { $discoConPerfiles = $true; break }
                }
            }
            $script:ui.DestinoEtiqueta.Visible = $muestraDisco -and -not $discoConPerfiles
            $script:ui.DestinoDisco.Visible = $muestraDisco -and -not $discoConPerfiles
            $script:ui.ElegirDestino.Visible = $muestraDisco -and -not $discoConPerfiles
            $script:ui.NotaDisco.Visible = $discoConPerfiles
            $anchoCaja = [Math]::Max(100, [int](($ancho - 540) / 2))
            $script:ui.FuenteDisco.SetBounds(78, 34, $anchoCaja, 24)
            $script:ui.ElegirFuente.SetBounds((86 + $anchoCaja), 32, 110, 26)
            $inicioDestino = 210 + $anchoCaja
            $script:ui.DestinoEtiqueta.SetBounds($inicioDestino, 36, 70, 22)
            $script:ui.DestinoDisco.SetBounds(($inicioDestino + 72), 34, $anchoCaja, 24)
            $script:ui.ElegirDestino.SetBounds(($inicioDestino + 80 + $anchoCaja), 32, 120, 26)
            if ($discoConPerfiles) {
                $script:ui.NotaDisco.SetBounds($inicioDestino, 32, [Math]::Max(160, $ancho - $inicioDestino - 16), 32)
            }
            if ($script:ui.InventarioOpcion) {
                $script:ui.InventarioOpcion.Top = 4
                $script:ui.InventarioOpcion.Left = $script:ui.DiscoOpcion.Right + 28
            }
            if ($script:ui.BuscarCarpetas) {
                $script:ui.BuscarCarpetas.Visible = ($script:ui.Antiguo.Checked -and -not $script:enCurso)
                $script:ui.BuscarCarpetas.SetBounds([Math]::Max(420, $ancho - 186), 2, 170, 24)
            }
        }
        $script:ui.Pie.SetBounds(0, ($h - 34), $w, 34)
        $script:ui.MarcoRegistro.SetBounds($izq, ($h - 150), $ancho, 104)
        $script:ui.Estado.SetBounds(($izq + 8), ($h - 176), ($ancho - 16), 22)
        $script:ui.EtiquetaArchivo.SetBounds(($izq + 8), ($h - 202), 90, 20)
        $script:ui.CarrilArchivo.SetBounds(($izq + 104), ($h - 200), [Math]::Max(80, $ancho - 120), 14)
        $script:ui.EtiquetaTotal.SetBounds(($izq + 8), ($h - 224), 90, 20)
        $script:ui.CarrilTotal.SetBounds(($izq + 104), ($h - 222), [Math]::Max(80, $ancho - 120), 14)
        Set-AnchoDeBarra -Relleno $script:ui.RellenoTotal -Carril $script:ui.CarrilTotal -Porcentaje ([int]$script:ui.CarrilTotal.Tag)
        Set-AnchoDeBarra -Relleno $script:ui.RellenoArchivo -Carril $script:ui.CarrilArchivo -Porcentaje ([int]$script:ui.CarrilArchivo.Tag)
        $script:ui.Botones.SetBounds($izq, ($h - 276), $ancho, 48)
        $script:ui.Accion.Left = [Math]::Max(300, $ancho - 236)
        $script:ui.Elevar.Left = [Math]::Max(120, $script:ui.Accion.Left - 420)
        if ($script:ui.Pausar) {
            $script:ui.Pausar.Width = $script:ui.Accion.Width
            $script:ui.Pausar.Height = $script:ui.Accion.Height
            $script:ui.Pausar.Top = $script:ui.Accion.Top
            $script:ui.Pausar.Left = $script:ui.Accion.Left - $script:ui.Accion.Width - 8
            $script:ui.Pausar.Visible = [bool]$script:enCurso
        }
        if ($script:ui.Limpiar) {
            if ($script:enCurso) { $script:ui.Limpiar.Visible = $false }
            $script:ui.Limpiar.Left = [Math]::Max(200, $script:ui.Accion.Left - 150)
        }
        $arribaLista = $yRuta + 42 + $extraDisco + 8
        $altoLista = ($h - 284) - $arribaLista
        if ($altoLista -lt 80) { $altoLista = 80 }
        $anchoLista = [Math]::Max(200, $ancho - 16)
        $script:ui.MarcoLista.SetBounds(($izq + 8), $arribaLista, $anchoLista, $altoLista)
        $script:ui.Lista.SetBounds(1, 1, [Math]::Max(40, $anchoLista - 2), [Math]::Max(40, $altoLista - 2))
        if ($script:ui.Hoja) {
            $script:ui.Hoja.SetBounds($izq, $yRuta, $ancho, (($h - 150) - $yRuta))
            $script:ui.Hoja.SendToBack()
        }
        Update-DisposicionNotas
        if ($script:ui.PanelNotas -and $script:ui.PanelNotas.Visible) {
            $script:ui.PanelNotas.BringToFront()
        } elseif ($script:ui.Cabecera) {
            $script:ui.Cabecera.BringToFront()
        }
        if ($script:ui.Modo) { $script:ui.Modo.BringToFront() }
        Update-FondoVentana
        Update-LogoCabecera
        if ($script:ui.Inicio -and $script:ui.Modo -and $script:ui.Antiguo) {
            $lado = 28
            $leftInicio = [int](([int]$script:ui.Modo.Width - $lado) / 2)
            $yInicio = 78
            if ($script:ui.Logo -and $script:ui.Logo.Visible) {
                $yInicio = [int]$script:ui.Logo.Bottom + 4
            }
            $techo = [int]$script:ui.Antiguo.Top - 4
            if (($yInicio + $lado) -gt $techo) { $yInicio = $techo - $lado }
            if ($script:ui.Logo -and $script:ui.Logo.Visible -and $yInicio -lt ([int]$script:ui.Logo.Bottom + 2)) {
                $yInicio = [int]$script:ui.Logo.Bottom + 2
            }
            if ($yInicio -lt 4) { $yInicio = 4 }
            $script:ui.Inicio.SetBounds($leftInicio, $yInicio, $lado, $lado)
        }
    } finally {
        $script:organizando = $false
    }
}

function New-TrazoRedondo {
    param([int]$Ancho, [int]$Alto, [int]$Radio)
    $radio = $Radio
    if ($radio -lt 2) { $radio = 2 }
    $maximo = [int]([Math]::Min($Ancho, $Alto) / 2)
    if ($radio -gt $maximo) { $radio = $maximo }
    $diametro = $radio * 2
    $ruta = New-Object System.Drawing.Drawing2D.GraphicsPath
    $ruta.AddArc(0, 0, $diametro, $diametro, 180, 90)
    $ruta.AddArc(($Ancho - $diametro - 1), 0, $diametro, $diametro, 270, 90)
    $ruta.AddArc(($Ancho - $diametro - 1), ($Alto - $diametro - 1), $diametro, $diametro, 0, 90)
    $ruta.AddArc(0, ($Alto - $diametro - 1), $diametro, $diametro, 90, 90)
    $ruta.CloseFigure()
    return $ruta
}

function New-ImagenConPuntasRedondas {
    param(
        $Imagen,
        [int]$Ancho,
        [int]$Alto,
        [int]$Radio,
        [System.Drawing.Color]$Fondo
    )
    $escala = New-Object System.Drawing.Bitmap $Ancho, $Alto
    $ge = [System.Drawing.Graphics]::FromImage($escala)
    $ge.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $ge.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $ge.Clear([System.Drawing.Color]::White)
    $destinoEscala = New-Object System.Drawing.Rectangle 0, 0, $Ancho, $Alto
    $ge.DrawImage($Imagen, $destinoEscala)
    $ge.Dispose()
    $salida = New-Object System.Drawing.Bitmap $Ancho, $Alto
    $g = [System.Drawing.Graphics]::FromImage($salida)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear($Fondo)
    $ruta = New-TrazoRedondo -Ancho $Ancho -Alto $Alto -Radio $Radio
    $pincel = New-Object System.Drawing.TextureBrush $escala
    $g.FillPath($pincel, $ruta)
    $pincel.Dispose()
    $ruta.Dispose()
    $g.Dispose()
    $escala.Dispose()
    return $salida
}

function Update-LogoCabecera {
    if (-not $script:ui -or -not $script:ui.Logo -or -not $script:ui.Modo) { return }
    $logo = $script:ui.Logo
    $imagen = $script:ui.ImagenLogo
    if (-not $imagen) {
        $logo.Visible = $false
        return
    }
    $relacionAncho = [int]$imagen.Width
    $relacionAlto = [int]$imagen.Height
    if ($relacionAncho -lt 1) { $relacionAncho = 1 }
    if ($relacionAlto -lt 1) { $relacionAlto = 1 }
    $disponible = [int]$script:ui.Modo.Width - 32
    if ($disponible -lt 48) {
        $logo.Visible = $false
        return
    }
    $alto = 56
    $ancho = [int](($alto * $relacionAncho) / $relacionAlto)
    if ($ancho -gt $disponible) {
        $ancho = $disponible
        $alto = [int](($ancho * $relacionAlto) / $relacionAncho)
        if ($alto -lt 1) { $alto = 1 }
    }
    if ($ancho -lt 1) { $ancho = 1 }
    $left = [int](([int]$script:ui.Modo.Width - $ancho) / 2)
    if ($left -lt 8) { $left = 8 }
    $radio = [int][Math]::Round(([double]$alto * 0.22))
    if ($radio -lt 6) { $radio = 6 }
    $fondo = $script:ColorNoche
    $mapa = $null
    if ($script:ui.MapaFondo) { $mapa = $script:ui.MapaFondo }
    if ($mapa) {
        $px = [int]$script:ui.Modo.Left + $left
        $py = [int]$script:ui.Modo.Top + 18
        if ($px -lt 0) { $px = 0 }
        if ($py -lt 0) { $py = 0 }
        if ($px -ge $mapa.Width) { $px = $mapa.Width - 1 }
        if ($py -ge $mapa.Height) { $py = $mapa.Height - 1 }
        try { $fondo = $mapa.GetPixel($px, $py) } catch { $fondo = $script:ColorNoche }
    }
    $logo.BackColor = $fondo
    $redonda = New-ImagenConPuntasRedondas -Imagen $imagen -Ancho $ancho -Alto $alto -Radio $radio -Fondo $fondo
    $previa = $logo.Image
    $logo.Image = $redonda
    if ($previa -and -not [object]::ReferenceEquals($previa, $imagen)) { $previa.Dispose() }
    $logo.Visible = $true
    $logo.SetBounds($left, 18, $ancho, $alto)
}

function Set-AnchoDeBarra {
    param($Relleno, $Carril, [int]$Porcentaje)
    if (-not $Relleno -or -not $Carril) { return }
    if ($Porcentaje -lt 0) { $Porcentaje = 0 }
    if ($Porcentaje -gt 100) { $Porcentaje = 100 }
    $Carril.Tag = $Porcentaje
    $ancho = [int]$Carril.ClientSize.Width
    if ($ancho -lt 1) { $ancho = [int]$Carril.Width }
    $nuevo = 0
    if ($ancho -gt 0 -and $Porcentaje -gt 0) {
        $nuevo = [int](($ancho * $Porcentaje) / 100)
        if ($nuevo -lt 4) { $nuevo = 4 }
        if ($nuevo -gt $ancho) { $nuevo = $ancho }
    }
    $alto = [int]$Carril.ClientSize.Height
    if ($alto -lt 1) { $alto = [int]$Carril.Height }
    $Relleno.SetBounds(0, 0, $nuevo, $alto)
}

function Add-LineaPantalla {
    param([string]$Texto)
    if (-not $script:ui -or -not $script:ui.Registro) { return }
    $caja = $script:ui.Registro
    $caja.AppendText($Texto + "`r`n")
    if ($caja.TextLength -gt 200000) {
        $caja.Text = $caja.Text.Substring($caja.TextLength - 100000)
    }
    $caja.SelectionStart = $caja.TextLength
    $caja.ScrollToCaret()
}

function Set-ControlesOcupados {
    param([bool]$Ocupado)
    $script:ajustandoLista = $true
    try {
    $script:enCurso = $Ocupado
    $activo = -not $Ocupado
    $script:ui.Antiguo.Enabled = $activo
    $script:ui.Nuevo.Enabled = $activo
    $script:ui.Ruta.Enabled = $activo
    $script:ui.Examinar.Enabled = $activo
    $script:ui.Marcar.Enabled = $activo
    $script:ui.Quitar.Enabled = $activo
    $script:ui.Lista.Enabled = $true
    if ($script:ui.Lista.BackColor.ToArgb() -ne $script:ColorGris.ToArgb()) {
        $script:ui.Lista.BackColor = $script:ColorGris
    }
    if ($script:ui.Lista.ForeColor.ToArgb() -ne [System.Drawing.Color]::White.ToArgb()) {
        $script:ui.Lista.ForeColor = [System.Drawing.Color]::White
    }
    if ($script:ui.DiscoOpcion) { $script:ui.DiscoOpcion.Enabled = $activo }
    if ($script:ui.InventarioOpcion) { $script:ui.InventarioOpcion.Enabled = $activo }
    if ($script:ui.FuenteDisco) { $script:ui.FuenteDisco.Enabled = $activo }
    if ($script:ui.DestinoDisco) { $script:ui.DestinoDisco.Enabled = $activo }
    if ($script:ui.ElegirFuente) { $script:ui.ElegirFuente.Enabled = $activo }
    if ($script:ui.ElegirDestino) { $script:ui.ElegirDestino.Enabled = $activo }
    if ($script:ui.BuscarCarpetas) { $script:ui.BuscarCarpetas.Enabled = $activo }
    if ($script:ui.Limpiar) { $script:ui.Limpiar.Enabled = $activo -and $script:ui.Nuevo.Checked }
    if ($Ocupado) {
        $script:ui.Accion.Text = 'Detener'
        $script:ui.Accion.Enabled = $true
        $script:enPausa = $false
        if ($script:ui.Pausar) {
            $script:ui.Pausar.Text = 'Pausar'
            $script:ui.Pausar.Enabled = $true
        }
    } else {
        $script:enPausa = $false
        if ($script:ui.Pausar) { $script:ui.Pausar.Text = 'Pausar' }
        Actualizar-TextoAccion
        $script:ui.Accion.Enabled = (Test-EsAdministrador)
    }
    try { Update-DisposicionVentana } catch { }
    } finally {
        $script:ajustandoLista = $false
    }
}

function Wait-SiHayPausa {
    while ($script:enPausa) {
        if ($script:pedidoDetener -and $script:pedidoDetener.WaitOne(0)) { return }
        try { [System.Windows.Forms.Application]::DoEvents() } catch { }
        Start-Sleep -Milliseconds 150
    }
}

function Actualizar-TextoAccion {
    if ($script:ui.Nuevo.Checked) {
        $script:ui.Accion.Text = 'Poner en los perfiles'
        $script:ui.Marcar.Text = 'Marcar todas'
        $script:ui.RutaEtiqueta.Text = 'Carpeta de la copia'
        if ($script:ui.Limpiar) { $script:ui.Limpiar.Visible = (Test-EsAdministrador) }
    } else {
        $script:ui.Accion.Text = 'Copiar carpetas'
        $script:ui.Marcar.Text = 'Marcar cuentas del dominio'
        $script:ui.RutaEtiqueta.Text = 'Guardar la copia en'
        if ($script:ui.Limpiar) { $script:ui.Limpiar.Visible = $false }
    }
}

function Limpiar-Lista {
    $script:ui.Lista.Items.Clear()
}

function Cargar-ListaEquipo {
    Limpiar-Lista
    $inv = Get-PerfilesEquipo
    foreach ($perfil in @($inv.Usuarios)) {
        $texto = [string]$perfil.Usuario
        if (-not [string]::IsNullOrEmpty([string]$perfil.Dominio)) {
            $texto = $perfil.Dominio + '\' + $perfil.Usuario
        }
        $item = New-Object System.Windows.Forms.ListViewItem $texto
        if ($perfil.SesionAbierta) {
            [void]$item.SubItems.Add('Sesión abierta')
        } else {
            [void]$item.SubItems.Add('Sesión cerrada')
        }
        $nombres = New-Object System.Collections.ArrayList
        foreach ($carpeta in @($perfil.Carpetas)) {
            [void]$nombres.Add((Get-NombreCarpetaVisible -Nombre ([string]$carpeta)))
        }
        [void]$item.SubItems.Add(($nombres -join ', '))
        $item.Checked = [bool]$perfil.Marcar
        if (Test-CuentaApartada -Dominio ([string]$perfil.Dominio) -Usuario ([string]$perfil.Usuario)) {
            $item.ForeColor = $script:ColorApartada
        }
        $item.Tag = $perfil
        [void]$script:ui.Lista.Items.Add($item)
    }
    Add-LineaPantalla ('Personas visibles en este equipo: ' + $script:ui.Lista.Items.Count)
}

function Cargar-ListaPaquete {
    param([string]$Ruta)
    Limpiar-Lista
    $paquete = Resolve-CarpetaPaquete -RutaElegida $Ruta
    $script:ui.Ruta.Text = $paquete
    $datos = Read-DatosMigracion -RutaXml (Join-Path $paquete 'DatosMigracion.xml')
    $script:paqueteLeido = $datos
    foreach ($usuario in @($datos.Usuarios)) {
        $item = New-Object System.Windows.Forms.ListViewItem ($usuario.Dominio + '\' + $usuario.Usuario)
        [void]$item.SubItems.Add([string]$usuario.Archivos.Count + ' archivos')
        [void]$item.SubItems.Add([string]$datos.Equipo)
        $apartada = Test-CuentaApartada -Dominio ([string]$usuario.Dominio) -Usuario ([string]$usuario.Usuario)
        if ($apartada) {
            $item.Checked = $false
            $item.ForeColor = $script:ColorApartada
        } else {
            $item.Checked = $true
        }
        $item.Tag = $usuario
        [void]$script:ui.Lista.Items.Add($item)
    }
    Add-LineaPantalla ('Copia del equipo ' + $datos.Equipo + '. Personas: ' + $script:ui.Lista.Items.Count)
}

function Get-Seleccion {
    $lista = New-Object System.Collections.ArrayList
    foreach ($item in @($script:ui.Lista.CheckedItems)) {
        [void]$lista.Add($item.Tag)
    }
    return ,$lista
}

function Invoke-LimpiezaDesdeVentana {
    if ($script:enCurso) { return }
    if (-not $script:ui.Nuevo.Checked) { return }
    if (-not (Test-EsAdministrador)) {
        [System.Windows.Forms.MessageBox]::Show($script:ui.Formulario, 'Hay que abrirlo como administrador.', 'Migración de perfiles') | Out-Null
        return
    }
    $seleccion = Get-Seleccion
    if ($seleccion.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show($script:ui.Formulario, 'Marca a la persona cuyos restos quieres quitar.', 'Migración de perfiles') | Out-Null
        return
    }
    $lineas = New-Object System.Collections.ArrayList
    foreach ($item in @($seleccion)) {
        [void]$lineas.Add($item.Dominio + '\' + $item.Usuario)
    }
    $aviso = "Se van a quitar del equipo nuevo los restos de:`r`n" + ($lineas -join "`r`n") + "`r`n`r`nDesaparece su carpeta en Usuarios, la copia escondida y la nota de Windows. La cuenta del dominio no se borra. La copia del disco externo no se toca.`r`n`r`nLa sesión de esa persona tiene que estar cerrada."
    $respuesta = [System.Windows.Forms.MessageBox]::Show($script:ui.Formulario, $aviso, 'Quitar restos', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning)
    if ($respuesta -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    foreach ($item in @($seleccion)) {
        $persona = $item.Dominio + '\' + $item.Usuario
        try {
            $avisos = Clear-RastrosDeCuenta -Sid ([string]$item.Sid) -Usuario ([string]$item.Usuario) -Dominio ([string]$item.Dominio)
            Add-LineaPantalla ('Restos de ' + $persona + ':')
            foreach ($linea in @($avisos)) { Add-LineaPantalla ([string]$linea) }
        } catch {
            Add-LineaPantalla ($persona + ': ' + $_.Exception.Message)
        }
    }
}

function Elegir-Carpeta {
    param(
        [string]$Descripcion,
        [bool]$PermitirNueva = $true
    )
    $dialogo = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialogo.Description = $Descripcion
    $dialogo.ShowNewFolderButton = $PermitirNueva
    $respuesta = $dialogo.ShowDialog($script:ui.Formulario)
    if ($respuesta -ne [System.Windows.Forms.DialogResult]::OK) { return '' }
    return [string]$dialogo.SelectedPath
}

function Invoke-BuscarCarpetas {
    if ($script:enCurso) { return }
    if (-not $script:ui.Antiguo.Checked) { return }
    if ($script:ui.Lista.SelectedItems.Count -ne 1) {
        [System.Windows.Forms.MessageBox]::Show($script:ui.Formulario, 'Selecciona a la persona que no tiene carpetas en Usuarios.', 'Migración de perfiles') | Out-Null
        return
    }
    $item = $script:ui.Lista.SelectedItems[0]
    $perfil = $item.Tag
    $tieneEnPerfil = $false
    if ($perfil -and $perfil.Carpetas -and (@($perfil.Carpetas).Count -gt 0)) { $tieneEnPerfil = $true }
    if ($tieneEnPerfil) {
        [System.Windows.Forms.MessageBox]::Show($script:ui.Formulario, 'Esta persona ya tiene sus carpetas en el perfil. Buscar carpetas es para quien no las tiene en Usuarios.', 'Migración de perfiles') | Out-Null
        return
    }
    $elegida = Elegir-Carpeta -Descripcion 'Elige la carpeta donde están Escritorio, Documentos y las demás' -PermitirNueva $false
    if ([string]::IsNullOrEmpty($elegida)) { return }
    $halladas = $null
    try {
        $halladas = Get-CarpetasEnRutaElegida -Ruta $elegida
    } catch {
        [System.Windows.Forms.MessageBox]::Show($script:ui.Formulario, $_.Exception.Message, 'Migración de perfiles') | Out-Null
        return
    }
    $rutaHallada = [string]($halladas.Ruta)
    if ($perfil -is [System.Collections.IDictionary]) {
        $perfil['RutaCarpetasExterna'] = $rutaHallada
    }
    $nombres = New-Object System.Collections.ArrayList
    foreach ($carpetaHallada in @($halladas.Carpetas)) {
        [void]$nombres.Add((Get-NombreCarpetaVisible -Nombre ([string]$carpetaHallada)))
    }
    $item.SubItems[2].Text = (($nombres -join ', ') + ' — ' + $rutaHallada)
    $persona = [string]$item.Text
    $linea = $persona + ': se copiarán ' + ($nombres -join ', ') + ' desde ' + $rutaHallada + '. En el equipo nuevo quedarán dentro de su perfil, con permiso para que las abra.'
    if ($script:ui.DiscoOpcion -and $script:ui.DiscoOpcion.Checked) {
        $linea = $linea + ' Si también copias el Disco Local D, esos mismos archivos van otra vez en esa copia.'
    }
    Add-LineaPantalla $linea
}

function Start-ComoAdministrador {
    $vbs = Join-Path $script:RaizHerramienta 'Iniciar.vbs'
    if (-not (Test-Path -LiteralPath $vbs)) {
        throw 'No se encontró Iniciar.vbs junto al programa.'
    }
    $wscript = Join-Path $env:SystemRoot 'System32\wscript.exe'
    Start-Process -FilePath $wscript -ArgumentList @('//nologo', $vbs) -Verb RunAs -WindowStyle Hidden | Out-Null
}

function Get-TextoFinDeMigracion {
    param(
        [bool]$EquipoNuevo,
        [bool]$Cancelado,
        [bool]$HuboPersonas,
        [bool]$ConDisco,
        [int]$Personas,
        [int]$Fallos,
        [int]$Pendientes,
        [string]$Ruta
    )
    $clase = 'terminada'
    $estado = 'Copia terminada'
    $titulo = 'Copia terminada'
    if ($EquipoNuevo) {
        $estado = 'Preparación terminada'
        $titulo = 'Preparación terminada'
    }
    if ($Pendientes -gt 0 -or $Fallos -gt 0) {
        $clase = 'avisos'
        if ($EquipoNuevo) {
            $estado = 'Preparación terminada con avisos'
            $titulo = 'Preparación terminada con avisos'
        } else {
            $estado = 'Copia terminada con avisos'
            $titulo = 'Copia terminada con avisos'
        }
    }
    if ($Cancelado) {
        $clase = 'detenida'
        if ($EquipoNuevo) {
            $estado = 'Preparación detenida'
            $titulo = 'Preparación detenida'
        } else {
            $estado = 'Copia detenida'
            $titulo = 'Copia detenida'
        }
    }
    $texto = ''
    if ($Cancelado) {
        if ($EquipoNuevo) {
            $texto = "La preparación se detuvo.`r`n`r`nLo que ya quedó se conserva. Puedes volver a ejecutarla para continuar."
        } else {
            $texto = "La copia se detuvo.`r`n`r`nLo que ya se copió se queda. Puedes volver a ejecutarla para continuar."
        }
    } elseif ($EquipoNuevo) {
        $texto = 'La preparación terminó.'
        if ($clase -eq 'avisos') { $texto = 'La preparación terminó con avisos.' }
        $texto = $texto + "`r`n`r`nPersonas preparadas: " + $Personas.ToString()
        if ($Fallos -gt 0) { $texto = $texto + "`r`nSin preparar: " + $Fallos.ToString() }
        if ($ConDisco) { $texto = $texto + "`r`n`r`nEl Disco Local D también se copió." }
        if ($clase -eq 'avisos') {
            $texto = $texto + "`r`n`r`nRevisa el recuadro de avisos. Hay archivos que no se pudieron leer o que ya existían distintos."
        } else {
            $texto = $texto + "`r`n`r`nLas carpetas quedaron en Usuarios. El Explorador lo crea Windows al entrar."
        }
    } elseif (-not $HuboPersonas) {
        $texto = 'La copia del Disco Local D terminó.'
        if ($clase -eq 'avisos') { $texto = 'La copia del Disco Local D terminó con avisos.' }
        $texto = $texto + "`r`n`r`nDestino: " + $Ruta
        if ($clase -eq 'avisos') {
            $texto = $texto + "`r`n`r`nRevisa el recuadro de avisos. Hay archivos que no se pudieron leer o que ya existían distintos."
        }
    } else {
        $texto = 'La copia terminó.'
        if ($clase -eq 'avisos') { $texto = 'La copia terminó con avisos.' }
        $texto = $texto + "`r`n`r`nPersonas: " + $Personas.ToString()
        if (-not [string]::IsNullOrEmpty($Ruta)) { $texto = $texto + "`r`nCarpeta: " + $Ruta }
        if ($ConDisco) { $texto = $texto + "`r`n`r`nEl Disco Local D quedó en esa copia." }
        if ($clase -eq 'avisos') {
            $texto = $texto + "`r`n`r`nRevisa el recuadro de avisos. Hay archivos que no se pudieron leer o que ya existían distintos."
        }
    }
    if ($Cancelado -and -not [string]::IsNullOrEmpty($Ruta)) {
        $texto = $texto + "`r`n`r`nCarpeta: " + $Ruta
    }
    return @{ Titulo = $titulo; Texto = $texto; Clase = $clase; Estado = $estado }
}

function Play-SonidoDeFin {
    param([string]$Clase)
    try {
        if ($Clase -eq 'detenida') { [System.Media.SystemSounds]::Hand.Play() }
        elseif ($Clase -eq 'avisos') { [System.Media.SystemSounds]::Exclamation.Play() }
        else { [System.Media.SystemSounds]::Asterisk.Play() }
    } catch { }
}

function Show-FinDeMigracion {
    param(
        [string]$Titulo,
        [string]$Texto,
        [string]$Clase
    )
    Play-SonidoDeFin -Clase $Clase
    $franjaColor = $script:ColorLima
    if ($Clase -eq 'avisos') { $franjaColor = $script:ColorArena }
    if ($Clase -eq 'detenida') { $franjaColor = [System.Drawing.Color]::FromArgb(156, 64, 52) }
    $aviso = New-Object System.Windows.Forms.Form
    $aviso.Text = 'Migración de perfiles'
    $aviso.FormBorderStyle = 'FixedDialog'
    $aviso.StartPosition = 'CenterParent'
    $aviso.MaximizeBox = $false
    $aviso.MinimizeBox = $false
    $aviso.ShowInTaskbar = $false
    $aviso.BackColor = $script:ColorGris
    $aviso.Font = Get-FuenteMarca -Tamano 10
    $franja = New-Object System.Windows.Forms.Panel
    $franja.Dock = 'Top'
    $franja.Height = 8
    $franja.BackColor = $franjaColor
    $encabezado = New-Object System.Windows.Forms.Label
    $encabezado.Text = $Titulo
    $encabezado.AutoSize = $true
    $encabezado.MaximumSize = New-Object System.Drawing.Size(470, 0)
    $encabezado.ForeColor = [System.Drawing.Color]::White
    $encabezado.BackColor = $script:ColorGris
    $encabezado.Font = Get-FuenteMarca -Tamano 14 -Estilo Bold
    $encabezado.Location = New-Object System.Drawing.Point(22, 24)
    $cuerpo = New-Object System.Windows.Forms.Label
    $cuerpo.Text = $Texto
    $cuerpo.AutoSize = $true
    $cuerpo.MaximumSize = New-Object System.Drawing.Size(470, 0)
    $cuerpo.ForeColor = [System.Drawing.Color]::White
    $cuerpo.BackColor = $script:ColorGris
    $cuerpo.Font = Get-FuenteMarca -Tamano 10
    $aviso.Controls.Add($franja)
    $aviso.Controls.Add($encabezado)
    $aviso.Controls.Add($cuerpo)
    $cuerpo.Location = New-Object System.Drawing.Point(22, ($encabezado.Bottom + 14))
    $alto = $cuerpo.Bottom + 72
    if ($alto -lt 230) { $alto = 230 }
    if ($alto -gt 480) { $alto = 480 }
    $aviso.ClientSize = New-Object System.Drawing.Size(520, $alto)
    $boton = New-Object System.Windows.Forms.Button
    $boton.Text = 'Aceptar'
    $boton.SetBounds(354, ($alto - 50), 144, 34)
    $boton.DialogResult = [System.Windows.Forms.DialogResult]::OK
    Set-BotonPlano -Boton $boton -Fondo $script:ColorLima -Texto $script:ColorNoche -Tamano 10
    $aviso.Controls.Add($boton)
    $aviso.AcceptButton = $boton
    $aviso.CancelButton = $boton
    try {
        if ($script:ui -and $script:ui.Formulario -and -not $script:ui.Formulario.IsDisposed) {
            [void]$aviso.ShowDialog($script:ui.Formulario)
        } else {
            $aviso.StartPosition = 'CenterScreen'
            [void]$aviso.ShowDialog()
        }
    } finally {
        $aviso.Dispose()
    }
}

function Invoke-CopiaDesdeVentana {
    if ($script:enCurso) {
        if ($script:confirmandoDetener) { return }
        $script:confirmandoDetener = $true
        $seguir = [System.Windows.Forms.DialogResult]::No
        try {
            $seguir = [System.Windows.Forms.MessageBox]::Show($script:ui.Formulario, "¿Detener la copia?`r`n`r`nLo que ya se copió se queda. Puedes volver a ejecutarla para continuar.", 'Detener la copia', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question)
        } finally {
            $script:confirmandoDetener = $false
        }
        if ($seguir -ne [System.Windows.Forms.DialogResult]::Yes) { return }
        $script:pedidoDetener.Set() | Out-Null
        try { [MigracionPerfiles.Nativo]::MarcarDetencion() } catch { }
        $script:ui.Estado.Text = 'Deteniendo la copia...'
        return
    }
    if (-not (Test-EsAdministrador)) {
        [System.Windows.Forms.MessageBox]::Show($script:ui.Formulario, 'Hay que abrirlo como administrador.', 'Migración de perfiles') | Out-Null
        return
    }
    $seleccion = Get-Seleccion
    $usaDisco = ($script:ui.DiscoOpcion -and $script:ui.DiscoOpcion.Checked)
    if ($seleccion.Count -eq 0 -and -not $usaDisco) {
        [System.Windows.Forms.MessageBox]::Show($script:ui.Formulario, 'Elige al menos una persona.', 'Migración de perfiles') | Out-Null
        return
    }
    $ruta = $script:ui.Ruta.Text.Trim()
    if ($seleccion.Count -gt 0 -and [string]::IsNullOrEmpty($ruta)) {
        [System.Windows.Forms.MessageBox]::Show($script:ui.Formulario, 'Elige una carpeta.', 'Migración de perfiles') | Out-Null
        return
    }
    $parDisco = $null
    if ($usaDisco) {
        try {
            $destinoDisco = $script:ui.DestinoDisco.Text.Trim()
            $juntoAPerfiles = -not $script:ui.Nuevo.Checked
            if ($juntoAPerfiles -and $seleccion.Count -gt 0) {
                $destinoDisco = Get-CarpetaDiscoJuntoAlPaquete -RutaSalida $ruta
                $juntoAPerfiles = $false
            }
            $parDisco = Assert-ParDiscoLocal -Origen $script:ui.FuenteDisco.Text.Trim() -Destino $destinoDisco -JuntoAPerfiles $juntoAPerfiles
        } catch {
            [System.Windows.Forms.MessageBox]::Show($script:ui.Formulario, $_.Exception.Message, 'Migración de perfiles') | Out-Null
            return
        }
    }
    $lineas = New-Object System.Collections.ArrayList
    $mostradas = 0
    foreach ($item in @($seleccion)) {
        $mostradas++
        if ($mostradas -gt 12) { continue }
        if ($script:ui.Nuevo.Checked) {
            [void]$lineas.Add($item.Dominio + '\' + $item.Usuario)
        } else {
            $nombre = [string]$item.Usuario
            if (-not [string]::IsNullOrEmpty([string]$item.Dominio)) { $nombre = $item.Dominio + '\' + $item.Usuario }
            [void]$lineas.Add($nombre)
        }
    }
    if ($mostradas -gt 12) {
        [void]$lineas.Add(('y ' + ($mostradas - 12) + ' personas más'))
    }
    $aviso = ''
    $botones = [System.Windows.Forms.MessageBoxButtons]::YesNo
    $icono = [System.Windows.Forms.MessageBoxIcon]::Question
    if ($script:ui.Nuevo.Checked) {
        $aviso = "Se van a preparar los archivos de:`r`n" + ($lineas -join "`r`n") + "`r`n`r`nSe crea la carpeta de cada persona en Usuarios y se copian ahí sus archivos. El Explorador lo crea Windows. No se trae la configuración del equipo antiguo."
        if ($script:paqueteLeido -and $script:paqueteLeido.Equipo -eq $env:COMPUTERNAME) {
            $aviso = "Esta copia salió de este mismo equipo.`r`n`r`n" + $aviso
            $icono = [System.Windows.Forms.MessageBoxIcon]::Warning
        }
    } else {
        $aviso = "Se van a copiar las carpetas de:`r`n" + ($lineas -join "`r`n") + "`r`n`r`nNo se borra nada del equipo antiguo."
    }
    if ($parDisco) {
        $avisoDisco = "También se copia el Disco Local D.`r`nFuente: " + $parDisco.Origen + "`r`nDestino: " + $parDisco.Destino + "`r`n`r`nNo se borra la fuente. Si un archivo ya está en el destino con otro tamaño, no se reemplaza."
        if ($seleccion.Count -eq 0) { $aviso = $avisoDisco } else { $aviso = $aviso + "`r`n`r`n" + $avisoDisco }
    }
    $inventariarAlTerminar = ($script:ui.InventarioOpcion -and $script:ui.InventarioOpcion.Checked)
    if ($inventariarAlTerminar) {
        if ($script:ui.Nuevo.Checked) {
            $aviso = $aviso + "`r`n`r`nAl terminar se inventarían las aplicaciones de este equipo."
        } else {
            $aviso = $aviso + "`r`n`r`nAl terminar se inventarían las aplicaciones de este equipo. El informe queda en la carpeta de la copia, dentro de InventarioAPP."
        }
    }
    $respuesta = [System.Windows.Forms.MessageBox]::Show($script:ui.Formulario, $aviso, 'Confirmar', $botones, $icono)
    if ($respuesta -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    $script:pedidoDetener.Reset() | Out-Null
    Set-ControlesOcupados -Ocupado $true
    $alAvance = {
        param($porcentaje, $mensaje, $porcentajeArchivo)
        $pct = [int]$porcentaje
        if ($pct -lt 0) { $pct = 0 }
        if ($pct -gt 100) { $pct = 100 }
        Set-AnchoDeBarra -Relleno $script:ui.RellenoTotal -Carril $script:ui.CarrilTotal -Porcentaje $pct
        $script:ui.EtiquetaTotal.Text = 'Total ' + $pct.ToString() + '%'
        if ($null -ne $porcentajeArchivo -and ([string]$porcentajeArchivo).Length -gt 0) {
            $pa = [int]$porcentajeArchivo
            if ($pa -lt 0) { $pa = 0 }
            if ($pa -gt 100) { $pa = 100 }
            Set-AnchoDeBarra -Relleno $script:ui.RellenoArchivo -Carril $script:ui.CarrilArchivo -Porcentaje $pa
            $script:ui.EtiquetaArchivo.Text = 'Archivo ' + $pa.ToString() + '%'
        }
        $script:ui.Estado.Text = [string]$mensaje
        $script:ultimoPorcentaje = $pct
        [System.Windows.Forms.Application]::DoEvents()
    }
    $alAviso = {
        param($linea)
        Add-LineaPantalla -Texto ([string]$linea)
        [System.Windows.Forms.Application]::DoEvents()
    }
    $alCancelar = {
        Wait-SiHayPausa
        $script:pedidoDetener.WaitOne(0)
    }
    $alTick = {
        Wait-SiHayPausa
        [System.Windows.Forms.Application]::DoEvents()
    }
    $inventarioPendiente = $false
    $script:ultimoPorcentaje = 0
    $fin = $null
    try {
        $resultado = $null
        $cancelado = $false
        if ($seleccion.Count -gt 0 -and $script:ui.Nuevo.Checked) {
            $sids = New-Object System.Collections.ArrayList
            foreach ($item in @($seleccion)) { [void]$sids.Add([string]$item.Sid) }
            $resultado = Import-Paquete -RutaPaquete $ruta -Sids $sids -AlAvance $alAvance -AlAviso $alAviso -AlCancelar $alCancelar -AlTick $alTick
            if ($resultado.Cancelado) {
                $cancelado = $true
                Add-LineaPantalla 'La preparación se detuvo. Puedes volver a ejecutarla para continuar.'
            } elseif ([int]$resultado.Fallos -gt 0 -and [int]$resultado.Preparados -eq 0) {
                Add-LineaPantalla 'No quedó preparada ninguna persona. Revisa los avisos de esta ventana.'
            } elseif ([int]$resultado.Fallos -gt 0) {
                Add-LineaPantalla 'Algunas personas no quedaron preparadas. Revisa los avisos.'
            } else {
                Add-LineaPantalla 'Listo. La carpeta quedó en Usuarios, con los archivos. El Explorador lo crea Windows al entrar.'
            }
        } elseif ($seleccion.Count -gt 0) {
            $resultado = Export-Paquete -RutaSalida $ruta -Perfiles $seleccion -AlAvance $alAvance -AlAviso $alAviso -AlCancelar $alCancelar -AlTick $alTick
            if ($resultado.Cancelado) {
                $cancelado = $true
                Add-LineaPantalla 'La copia se detuvo. Puedes volver a ejecutarla para continuar.'
            } else {
                Add-LineaPantalla ('Copia guardada en ' + $resultado.Ruta)
            }
        }
        $resultadoDisco = $null
        if ($parDisco -and -not $cancelado) {
            $resultadoDisco = Copy-DiscoLocal -Origen $parDisco.Origen -Destino $parDisco.Destino -AlAvance $alAvance -AlAviso $alAviso -AlCancelar $alCancelar -AlTick $alTick
            if ($resultadoDisco.Cancelado) { $cancelado = $true }
        }
        if ($inventariarAlTerminar -and -not $cancelado) { $inventarioPendiente = $true }
        $personasFin = 0
        $fallosFin = 0
        $pendientesFin = 0
        $rutaFin = ''
        $huboPersonas = ($seleccion.Count -gt 0)
        if ($resultado) {
            if ($script:ui.Nuevo.Checked) {
                $personasFin = [int]$resultado.Preparados
                $fallosFin = [int]$resultado.Fallos
                $pendientesFin = [int]$resultado.PermisosPendientes
                if ($resultado.Filas) {
                    foreach ($filaFin in @($resultado.Filas)) { $pendientesFin += [int]$filaFin.Problemas }
                }
            } else {
                $personasFin = @($resultado.Usuarios).Count
                $pendientesFin = [int]$resultado.Problemas + [int]$resultado.Distintos
            }
            $rutaFin = [string]$resultado.Ruta
        }
        if ($resultadoDisco) {
            $pendientesFin += [int]$resultadoDisco.Problemas + [int]$resultadoDisco.Omitidos
            if ([string]::IsNullOrEmpty($rutaFin)) { $rutaFin = [string]$resultadoDisco.Destino }
        }
        $fin = Get-TextoFinDeMigracion -EquipoNuevo ([bool]$script:ui.Nuevo.Checked) -Cancelado $cancelado -HuboPersonas $huboPersonas -ConDisco ($null -ne $resultadoDisco) -Personas $personasFin -Fallos $fallosFin -Pendientes $pendientesFin -Ruta $rutaFin
    } catch {
        $inventarioPendiente = $false
        $fin = $null
        Add-LineaPantalla $_.Exception.Message
        [System.Windows.Forms.MessageBox]::Show($script:ui.Formulario, $_.Exception.Message, 'Migración de perfiles', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
    } finally {
        Set-ControlesOcupados -Ocupado $false
        if ($fin) {
            $pctFin = 100
            if ($fin.Clase -eq 'detenida') { $pctFin = [int]$script:ultimoPorcentaje }
            if ($pctFin -lt 0) { $pctFin = 0 }
            if ($pctFin -gt 100) { $pctFin = 100 }
            Set-AnchoDeBarra -Relleno $script:ui.RellenoTotal -Carril $script:ui.CarrilTotal -Porcentaje $pctFin
            Set-AnchoDeBarra -Relleno $script:ui.RellenoArchivo -Carril $script:ui.CarrilArchivo -Porcentaje 0
            if ($pctFin -gt 0) { $script:ui.EtiquetaTotal.Text = 'Total ' + $pctFin.ToString() + '%' } else { $script:ui.EtiquetaTotal.Text = 'Total' }
            $script:ui.EtiquetaArchivo.Text = 'Archivo'
            $script:ui.Estado.Text = [string]$fin.Estado
        } else {
            Set-AnchoDeBarra -Relleno $script:ui.RellenoTotal -Carril $script:ui.CarrilTotal -Porcentaje 0
            Set-AnchoDeBarra -Relleno $script:ui.RellenoArchivo -Carril $script:ui.CarrilArchivo -Porcentaje 0
            $script:ui.EtiquetaTotal.Text = 'Total'
            $script:ui.EtiquetaArchivo.Text = 'Archivo'
            $script:ui.Estado.Text = 'En espera'
        }
    }
    if ($fin) {
        Show-FinDeMigracion -Titulo ([string]$fin.Titulo) -Texto ([string]$fin.Texto) -Clase ([string]$fin.Clase)
    }
    if ($inventarioPendiente) {
        try {
            $rutaInventario = ''
            if (-not $script:ui.Nuevo.Checked) {
                if ($resultado) {
                    $rutaCopia = [string]($resultado.Ruta)
                    if (-not [string]::IsNullOrEmpty($rutaCopia)) { $rutaInventario = $rutaCopia }
                }
                if ([string]::IsNullOrEmpty($rutaInventario) -and $parDisco) {
                    $destinoDiscoInv = [string]($parDisco.Destino)
                    $hojaDiscoInv = Split-Path -Leaf $destinoDiscoInv
                    if ($hojaDiscoInv -eq 'Disco Local D') {
                        $rutaInventario = [string](Split-Path -Parent $destinoDiscoInv)
                    }
                }
            }
            Start-InventarioDesdeVentana -Comparador $false -RutaPaquete $rutaInventario
        } catch { Add-LineaPantalla $_.Exception.Message }
    }
}

function Initialize-OpcionConPunto {
    if ($script:TipoOpcionConPunto) { return }
    try {
        $tipo = $null
        foreach ($ensamblado in [AppDomain]::CurrentDomain.GetAssemblies()) {
            $hallado = $ensamblado.GetType('MigracionPerfiles.OpcionConPunto', $false)
            if ($hallado) { $tipo = $hallado; break }
        }
        if (-not $tipo) {
            $codigo = @'
using System.Windows.Forms;
namespace MigracionPerfiles
{
    public class OpcionConPunto : RadioButton
    {
        public OpcionConPunto()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
        }
    }
}
'@
            $referencia = [System.Windows.Forms.Control].Assembly.Location
            Add-Type -ReferencedAssemblies $referencia -TypeDefinition $codigo -ErrorAction Stop
            foreach ($ensamblado in [AppDomain]::CurrentDomain.GetAssemblies()) {
                $hallado = $ensamblado.GetType('MigracionPerfiles.OpcionConPunto', $false)
                if ($hallado) { $tipo = $hallado; break }
            }
        }
        $script:TipoOpcionConPunto = $tipo
    } catch {
        $script:TipoOpcionConPunto = $null
    }
}

function New-OpcionEquipo {
    Initialize-OpcionConPunto
    if ($script:TipoOpcionConPunto) {
        return New-Object $script:TipoOpcionConPunto
    }
    return New-Object System.Windows.Forms.RadioButton
}

function Enable-PuntoRojo {
    param($Opcion)
    if ($Opcion.GetType().Name -ne 'OpcionConPunto') { return }
    $Opcion.Add_Paint({
        param($origen, $ev)
        $pintado = $false
        if ($origen.Parent -and $origen.Parent.BackgroundImage) {
            try {
                $dest = New-Object System.Drawing.Rectangle (-[int]$origen.Left), (-[int]$origen.Top), [int]$origen.Parent.Width, [int]$origen.Parent.Height
                $ev.Graphics.DrawImage($origen.Parent.BackgroundImage, $dest)
                $pintado = $true
            } catch { $pintado = $false }
        }
        if (-not $pintado) { $ev.Graphics.Clear($origen.BackColor) }
        $ev.Graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $alto = [int](($origen.Height - 14) / 2)
        if ($alto -lt 1) { $alto = 1 }
        $anillo = New-Object System.Drawing.Rectangle 2, $alto, 13, 13
        $colorMarca = [System.Drawing.Color]::FromArgb(128, 188, 0)
        $borde = New-Object System.Drawing.Pen $colorMarca, 2
        try { $ev.Graphics.DrawEllipse($borde, $anillo) } finally { $borde.Dispose() }
        if ($origen.Checked) {
            $relleno = New-Object System.Drawing.SolidBrush $colorMarca
            $punto = New-Object System.Drawing.Rectangle ($anillo.X + 3), ($anillo.Y + 3), 7, 7
            try { $ev.Graphics.FillEllipse($relleno, $punto) } finally { $relleno.Dispose() }
        }
        $colorTexto = [System.Drawing.Color]::FromArgb(214, 209, 202)
        if ($origen.Checked) { $colorTexto = $colorMarca }
        $textoRect = New-Object System.Drawing.Rectangle 22, 0, ([Math]::Max(8, $origen.Width - 24)), $origen.Height
        $formato = [System.Windows.Forms.TextFormatFlags]::Left -bor [System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::NoPrefix
        [System.Windows.Forms.TextRenderer]::DrawText($ev.Graphics, [string]$origen.Text, $origen.Font, $textoRect, $colorTexto, $formato)
    })
}

function Get-IndiceNotaVecina {
    param([int]$Desde, [int]$Paso)
    if (-not $script:notasVersion) { return -1 }
    $i = $Desde + $Paso
    while ($i -ge 0 -and $i -lt $script:notasVersion.Count) {
        if (-not $script:notasVersion[$i].EsGrupo) { return $i }
        $i += $Paso
    }
    return -1
}

function Update-DetalleNota {
    param([int]$Indice)
    if (-not $script:ui -or -not $script:ui.CuerpoNota) { return }
    if (-not $script:notasVersion -or $Indice -lt 0 -or $Indice -ge $script:notasVersion.Count) { return }
    $nota = $script:notasVersion[$Indice]
    if ($nota.EsGrupo) { return }
    $script:ui.TituloNota.Text = [string]$nota.Version
    $encabezado = [string]$nota.Encabezado
    if ([string]::IsNullOrEmpty($encabezado)) { $encabezado = ' ' }
    $script:ui.FechaNota.Text = $encabezado
    $n = [int]$nota.Cambios
    $palabra = 'cambios'
    if ($n -eq 1) { $palabra = 'cambio' }
    $marca = ''
    if ($nota.Version -eq [string]$script:VersionHerramienta) { $marca = '  ·  versión actual' }
    $script:ui.CuentaNota.Text = ([string]$n + ' ' + $palabra + $marca)
    $cuerpo = New-Object System.Text.StringBuilder
    foreach ($linea in @($nota.Lineas)) {
        if ($linea.Tipo -eq 'cambio') {
            [void]$cuerpo.AppendLine('•  ' + [string]$linea.Texto)
        } else {
            [void]$cuerpo.AppendLine([string]$linea.Texto)
        }
        [void]$cuerpo.AppendLine()
    }
    if ($cuerpo.Length -eq 0) {
        [void]$cuerpo.AppendLine('Esta versión no tiene cambios anotados.')
    }
    $script:ui.CuerpoNota.Text = $cuerpo.ToString().TrimEnd()
    $anterior = Get-IndiceNotaVecina -Desde $Indice -Paso -1
    $siguiente = Get-IndiceNotaVecina -Desde $Indice -Paso 1
    $script:ui.MasReciente.Enabled = ($anterior -ge 0)
    $script:ui.MasAntigua.Enabled = ($siguiente -ge 0)
    if ($anterior -ge 0) {
        $script:ui.MasReciente.Text = 'Más reciente   ' + [string]$script:notasVersion[$anterior].Version
    } else {
        $script:ui.MasReciente.Text = 'Más reciente'
    }
    if ($siguiente -ge 0) {
        $script:ui.MasAntigua.Text = [string]$script:notasVersion[$siguiente].Version + '   Más antigua'
    } else {
        $script:ui.MasAntigua.Text = 'Más antigua'
    }
}

function Import-NotasEnLista {
    if (-not $script:ui -or -not $script:ui.ListaNotas) { return }
    $script:cargandoNotas = $true
    try {
        $script:ui.ListaNotas.Items.Clear()
        $leidas = @(Get-NotasDeVersion)
        $script:notasVersion = New-Object System.Collections.ArrayList
        $grupos = New-Object System.Collections.ArrayList
        $mapa = @{}
        foreach ($nota in $leidas) {
            $grupo = '1.0'
            if ([string]$nota.Version -match '^(\d+\.\d+)\.') { $grupo = [string]$Matches[1] }
            if (-not $mapa.ContainsKey($grupo)) {
                $mapa[$grupo] = New-Object System.Collections.ArrayList
                [void]$grupos.Add($grupo)
            }
            [void]$mapa[$grupo].Add($nota)
        }
        foreach ($grupo in @($grupos)) {
            $cantidad = @($mapa[$grupo]).Count
            $palabra = 'versiones'
            if ($cantidad -eq 1) { $palabra = 'versión' }
            $cabecera = [pscustomobject]@{
                EsGrupo = $true
                Version = [string]$grupo
                Cuenta = ([string]$cantidad)
                Encabezado = ($cantidad.ToString() + ' ' + $palabra)
                Cambios = 0
                Lineas = @()
            }
            [void]$script:notasVersion.Add($cabecera)
            [void]$script:ui.ListaNotas.Items.Add([string]$grupo)
            foreach ($nota in @($mapa[$grupo])) {
                [void]$script:notasVersion.Add($nota)
                [void]$script:ui.ListaNotas.Items.Add([string]$nota.Version)
            }
        }
    } finally {
        $script:cargandoNotas = $false
    }
    $primero = Get-IndiceNotaVecina -Desde -1 -Paso 1
    if ($primero -ge 0) {
        $script:ui.ListaNotas.SelectedIndex = $primero
    } elseif ($script:ui.CuerpoNota) {
        $script:ui.TituloNota.Text = 'Sin notas'
        $script:ui.FechaNota.Text = ' '
        $script:ui.CuentaNota.Text = '0 cambios'
        $script:ui.CuerpoNota.Text = 'No hay notas en Notas_de_version.md.'
    }
}

function Set-ColorBotonNotas {
    param([bool]$Activo)
    if (-not $script:ui -or -not $script:ui.BotonNotas) { return }
    $fondo = $script:ColorArena
    if ($Activo) { $fondo = $script:ColorLima }
    $boton = $script:ui.BotonNotas
    $boton.BackColor = $fondo
    $boton.ForeColor = $script:ColorNoche
    $boton.FlatAppearance.MouseOverBackColor = $fondo
    $boton.FlatAppearance.MouseDownBackColor = $fondo
}

function Invoke-IrAInicio {
    Set-NotasVisibles -Visible $false
}

function Set-NotasVisibles {
    param([bool]$Visible)
    if (-not $script:ui -or -not $script:ui.PanelNotas) { return }
    if ([bool]$script:ui.PanelNotas.Visible -eq [bool]$Visible) { return }
    $form = $script:ui.Formulario
    if ($form) { $form.SuspendLayout() }
    try {
        if ($Visible) { Import-NotasEnLista }
        $script:ui.PanelNotas.Visible = $Visible
        Set-ColorBotonNotas -Activo $Visible
        if ($Visible) {
            Update-DisposicionNotas
            $script:ui.PanelNotas.BringToFront()
            if ($script:ui.Modo) { $script:ui.Modo.BringToFront() }
        }
        if ($script:ui.Inicio) { $script:ui.Inicio.Invalidate() }
    } finally {
        if ($form) { $form.ResumeLayout($false) }
    }
}

function Enable-IconoInicio {
    param($Icono)
    $Icono.Add_Paint({
        param($origen, $ev)
        $g = $ev.Graphics
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $pintado = $false
        if ($origen.Parent -and $origen.Parent.BackgroundImage) {
            try {
                $dest = New-Object System.Drawing.Rectangle (-[int]$origen.Left), (-[int]$origen.Top), [int]$origen.Parent.Width, [int]$origen.Parent.Height
                $g.DrawImage($origen.Parent.BackgroundImage, $dest)
                $pintado = $true
            } catch { $pintado = $false }
        }
        if (-not $pintado) { $g.Clear($script:ColorNoche) }
        $enInicio = -not ($script:ui -and $script:ui.PanelNotas -and $script:ui.PanelNotas.Visible)
        $color = [System.Drawing.Color]::FromArgb(214, 209, 202)
        if ($enInicio) { $color = [System.Drawing.Color]::FromArgb(128, 188, 0) }
        $lapiz = New-Object System.Drawing.Pen $color, 2
        $pincel = New-Object System.Drawing.SolidBrush $color
        $techo = $null
        try {
            $ancho = [int]$origen.Width
            $alto = [int]$origen.Height
            $cx = [int]($ancho / 2)
            $techo = New-Object System.Drawing.Drawing2D.GraphicsPath
            $techo.AddLine(3, 12, $cx, 2)
            $techo.AddLine($cx, 2, ($ancho - 4), 12)
            $g.DrawPath($lapiz, $techo)
            $g.DrawRectangle($lapiz, 6, 12, ($ancho - 13), ($alto - 16))
            $g.FillRectangle($pincel, ($cx - 2), ($alto - 10), 4, 6)
        } finally {
            if ($techo) { $techo.Dispose() }
            $lapiz.Dispose()
            $pincel.Dispose()
        }
    })
    $Icono.Add_Click({
        try { Invoke-IrAInicio } catch { }
    })
}

function Update-DisposicionNotas {
    if (-not $script:ui -or -not $script:ui.PanelNotas -or -not $script:ui.Formulario) { return }
    $cliente = $script:ui.Formulario.ClientSize
    $w = [int]$cliente.Width
    $h = [int]$cliente.Height
    if ($w -lt 300 -or $h -lt 300) { return }
    $barra = 248
    if ($script:AnchoBarra) { $barra = [int]$script:AnchoBarra }
    $script:ui.PanelNotas.SetBounds($barra, 0, [Math]::Max(200, $w - $barra), [Math]::Max(200, $h - 34))
    $ph = [int]$script:ui.PanelNotas.Height
    $pw = [int]$script:ui.PanelNotas.Width
    $col = 300
    if ($pw -lt 760) { $col = 240 }
    $script:ui.ColumnaNotas.SetBounds(0, 0, $col, $ph)
    $script:ui.TituloColumnaNotas.Location = New-Object System.Drawing.Point 16, 16
    $script:ui.ListaNotas.SetBounds(8, 52, [Math]::Max(80, $col - 16), [Math]::Max(80, $ph - 68))
    $script:ui.DetalleNotas.SetBounds($col, 0, [Math]::Max(200, $pw - $col), $ph)
    $dw = [int]$script:ui.DetalleNotas.Width
    $dh = [int]$script:ui.DetalleNotas.Height
    $script:ui.TituloNota.Location = New-Object System.Drawing.Point 28, 24
    $script:ui.FechaNota.Location = New-Object System.Drawing.Point 30, 68
    $script:ui.FechaNota.MaximumSize = New-Object System.Drawing.Size ([Math]::Max(140, $dw - 60), 36)
    $script:ui.CuentaNota.Location = New-Object System.Drawing.Point 30, 100
    $altoCuerpo = $dh - 210
    if ($altoCuerpo -lt 80) { $altoCuerpo = 80 }
    $script:ui.CuerpoNota.SetBounds(28, 132, [Math]::Max(120, $dw - 56), $altoCuerpo)
    $anchoBoton = 230
    if (($dw - 84) -lt ($anchoBoton * 2)) { $anchoBoton = [Math]::Max(120, [int](($dw - 84) / 2)) }
    $script:ui.MasReciente.SetBounds(28, ($dh - 62), $anchoBoton, 36)
    $script:ui.MasAntigua.SetBounds(($dw - 28 - $anchoBoton), ($dh - 62), $anchoBoton, 36)
}

function Add-DibujoListaNotas {
    param($Lista)
    $Lista.Add_DrawItem({
        param($origen, $ev)
        if ($ev.Index -lt 0) { return }
        $nota = $null
        if ($script:notasVersion -and $ev.Index -lt $script:notasVersion.Count) {
            $nota = $script:notasVersion[$ev.Index]
        }
        $esGrupo = ($nota -and $nota.EsGrupo)
        $seleccion = (([int]$ev.State -band [int][System.Windows.Forms.DrawItemState]::Selected) -ne 0)
        $colorFondo = [System.Drawing.Color]::FromArgb(48, 48, 48)
        if ($seleccion -and -not $esGrupo) { $colorFondo = [System.Drawing.Color]::FromArgb(0, 125, 50) }
        $pincel = New-Object System.Drawing.SolidBrush $colorFondo
        try { $ev.Graphics.FillRectangle($pincel, $ev.Bounds) } finally { $pincel.Dispose() }
        $texto = ''
        $cuenta = ''
        $colorTexto = [System.Drawing.Color]::White
        if ($esGrupo) {
            $texto = [string]$nota.Version
            $cuenta = [string]$nota.Cuenta
            $colorTexto = [System.Drawing.Color]::FromArgb(128, 188, 0)
        } elseif ($nota) {
            $texto = [string]$nota.Version
            $cuenta = [string]([int]$nota.Cambios)
        } else {
            $texto = [string]$origen.Items[$ev.Index]
        }
        $flags = [System.Windows.Forms.TextFormatFlags]::Left -bor [System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::NoPrefix
        $rect = New-Object System.Drawing.Rectangle ($ev.Bounds.X + 14), $ev.Bounds.Y, ($ev.Bounds.Width - 62), $ev.Bounds.Height
        [System.Windows.Forms.TextRenderer]::DrawText($ev.Graphics, $texto, $origen.Font, $rect, $colorTexto, $flags)
        if (-not [string]::IsNullOrEmpty($cuenta)) {
            $flagsDer = [System.Windows.Forms.TextFormatFlags]::Right -bor [System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::NoPrefix
            $rectDer = New-Object System.Drawing.Rectangle ($ev.Bounds.Right - 52), $ev.Bounds.Y, 40, $ev.Bounds.Height
            $colorCuenta = [System.Drawing.Color]::FromArgb(214, 209, 202)
            [System.Windows.Forms.TextRenderer]::DrawText($ev.Graphics, $cuenta, $origen.Font, $rectDer, $colorCuenta, $flagsDer)
        }
    })
}

function New-FormularioPrincipal {
    Initialize-EstiloVentana
    if (-not $script:pedidoDetener) {
        $script:pedidoDetener = New-Object System.Threading.ManualResetEvent $false
    }
    $script:enCurso = $false
    $script:enPausa = $false
    $script:paqueteLeido = $null
    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'Migración de perfiles'
    $form.StartPosition = 'CenterScreen'
    $form.Size = New-Object System.Drawing.Size(980, 700)
    $form.MinimumSize = New-Object System.Drawing.Size(860, 640)
    $form.WindowState = [System.Windows.Forms.FormWindowState]::Maximized
    $form.BackColor = $script:ColorNoche
    $form.Font = Get-FuenteMarca -Tamano 10
    $form.Opacity = 0
    Enable-DobleBuffer -Control $form

    $cabecera = New-Object System.Windows.Forms.Panel
    $cabecera.Height = 96
    $cabecera.BackColor = $script:ColorNoche
    Enable-DobleBuffer -Control $cabecera
    $titulo = New-Object System.Windows.Forms.Label
    $titulo.Text = 'Migración de perfiles'
    $titulo.ForeColor = [System.Drawing.Color]::White
    $titulo.Font = Get-FuenteMarca -Tamano 18 -Estilo Bold
    $titulo.AutoSize = $true
    $titulo.BackColor = [System.Drawing.Color]::Transparent
    $titulo.Location = New-Object System.Drawing.Point(20, 16)
    $subtitulo = New-Object System.Windows.Forms.Label
    $union = Get-UnionDelEquipo
    $dominioTxt = 'sin dominio'
    if ($union.EsDominio -and -not [string]::IsNullOrEmpty($union.Nombre)) { $dominioTxt = $union.Nombre }
    $adminTxt = 'sin permisos de administrador'
    if (Test-EsAdministrador) { $adminTxt = 'con permisos de administrador' }
    $subtitulo.Text = 'Equipo ' + $env:COMPUTERNAME + ' · ' + $dominioTxt + ' · ' + $adminTxt
    $subtitulo.ForeColor = $script:ColorLima
    $subtitulo.Font = Get-FuenteMarca -Tamano 10
    $subtitulo.AutoSize = $true
    $subtitulo.BackColor = [System.Drawing.Color]::Transparent
    $subtitulo.Location = New-Object System.Drawing.Point(22, 54)
    $botonInventario = New-Object System.Windows.Forms.Button
    $botonInventario.Text = 'Inventariar este equipo'
    $botonInventario.Height = 38
    Set-BotonPlano -Boton $botonInventario -Fondo $script:ColorHoja -Texto ([System.Drawing.Color]::White) -Tamano 9
    $botonComparar = New-Object System.Windows.Forms.Button
    $botonComparar.Text = 'Comparar'
    $botonComparar.Height = 38
    Set-BotonPlano -Boton $botonComparar -Fondo $script:ColorArena -Texto $script:ColorNoche -Tamano 9
    $botonNotas = New-Object System.Windows.Forms.Button
    $botonNotas.Text = 'Notas de la versión'
    $botonNotas.Height = 38
    Set-BotonPlano -Boton $botonNotas -Fondo $script:ColorArena -Texto $script:ColorNoche -Tamano 8
    $logo = New-Object System.Windows.Forms.PictureBox
    $logo.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
    $logo.BackColor = $cabecera.BackColor
    $logo.Visible = $false
    $imagenLogo = $null
    $rutaLogo = ''
    if (-not [string]::IsNullOrEmpty($script:RaizHerramienta)) {
        $rutaLogo = Join-Path $script:RaizHerramienta 'Logo_MCV.png'
    }
    if ((-not [string]::IsNullOrEmpty($rutaLogo)) -and (Test-Path -LiteralPath $rutaLogo)) {
        try { $imagenLogo = [System.Drawing.Image]::FromFile($rutaLogo) } catch { $imagenLogo = $null }
    }
    $imagenFondo = $null
    $rutaFondo = Get-RutaFondoMarca
    if (-not [string]::IsNullOrEmpty($rutaFondo)) {
        try { $imagenFondo = [System.Drawing.Image]::FromFile($rutaFondo) } catch { $imagenFondo = $null }
    }
    $cabecera.Controls.Add($titulo)
    $cabecera.Controls.Add($subtitulo)

    $modo = New-Object System.Windows.Forms.Panel
    $modo.Width = $script:AnchoBarra
    $modo.BackColor = $script:ColorNoche
    Enable-DobleBuffer -Control $modo
    $inicio = New-Object System.Windows.Forms.Panel
    $inicio.Size = New-Object System.Drawing.Size(28, 28)
    $inicio.BackColor = $script:ColorNoche
    $inicio.Cursor = [System.Windows.Forms.Cursors]::Hand
    $inicio.AccessibleName = 'Inicio'
    Enable-IconoInicio -Icono $inicio
    $ayudaInicio = New-Object System.Windows.Forms.ToolTip
    $ayudaInicio.SetToolTip($inicio, 'Inicio')
    $modo.Controls.Add($logo)
    $modo.Controls.Add($inicio)
    $modo.Controls.Add($botonInventario)
    $modo.Controls.Add($botonComparar)
    $modo.Controls.Add($botonNotas)
    $fuenteOpcion = Get-FuenteMarca -Tamano 11 -Estilo Bold
    $antiguo = New-OpcionEquipo
    $antiguo.Text = 'Equipo Antiguo'
    $antiguo.Font = $fuenteOpcion
    $antiguo.Checked = $true
    $antiguo.AutoSize = $false
    $antiguo.BackColor = $script:ColorNoche
    $antiguo.ForeColor = $script:ColorArena
    $antiguo.Location = New-Object System.Drawing.Point(16, 112)
    $nuevo = New-OpcionEquipo
    $nuevo.Text = 'Equipo Nuevo'
    $nuevo.Font = $fuenteOpcion
    $nuevo.AutoSize = $false
    $nuevo.BackColor = $script:ColorNoche
    $nuevo.ForeColor = $script:ColorArena
    $nuevo.Location = New-Object System.Drawing.Point(16, 154)
    $sinSuspension = New-Object System.Windows.Forms.CheckBox
    $sinSuspension.Text = 'Evitar suspensión'
    $sinSuspension.AutoSize = $false
    $sinSuspension.ForeColor = [System.Drawing.Color]::White
    $sinSuspension.BackColor = [System.Drawing.Color]::Transparent
    $sinSuspension.TextAlign = 'MiddleLeft'
    $sinSuspension.CheckAlign = 'MiddleLeft'
    $sinSuspension.Font = Get-FuenteMarca -Tamano 9
    $sinSuspension.Location = New-Object System.Drawing.Point(16, 520)
    $modo.Controls.Add($antiguo)
    $modo.Controls.Add($nuevo)
    $modo.Controls.Add($sinSuspension)
    Enable-PuntoRojo -Opcion $antiguo
    Enable-PuntoRojo -Opcion $nuevo

    $filaRuta = New-Object System.Windows.Forms.Panel
    $filaRuta.Height = 42
    $filaRuta.BackColor = $script:ColorGris
    $etiqueta = New-Object System.Windows.Forms.Label
    $etiqueta.Text = 'Guardar la copia en'
    $etiqueta.AutoSize = $true
    $etiqueta.ForeColor = [System.Drawing.Color]::White
    $etiqueta.BackColor = $script:ColorGris
    $etiqueta.Font = Get-FuenteMarca -Tamano 10 -Estilo Bold
    $etiqueta.Location = New-Object System.Drawing.Point(12, 12)
    $ruta = New-Object System.Windows.Forms.TextBox
    $ruta.Location = New-Object System.Drawing.Point(180, 8)
    $ruta.Width = 640
    $ruta.BackColor = $script:ColorCarril
    $ruta.ForeColor = [System.Drawing.Color]::White
    $ruta.BorderStyle = 'FixedSingle'
    $ruta.Font = Get-FuenteMarca -Tamano 10
    $examinar = New-Object System.Windows.Forms.Button
    $examinar.Text = 'Elegir carpeta'
    $examinar.Location = New-Object System.Drawing.Point(830, 6)
    $examinar.Width = 124
    $examinar.Height = 28
    Set-BotonPlano -Boton $examinar -Fondo $script:ColorHoja -Texto ([System.Drawing.Color]::White) -Tamano 9
    $filaRuta.Controls.Add($etiqueta)
    $filaRuta.Controls.Add($ruta)
    $filaRuta.Controls.Add($examinar)

    $botones = New-Object System.Windows.Forms.Panel
    $botones.Height = 48
    $botones.BackColor = $script:ColorGris
    $marcar = New-Object System.Windows.Forms.Button
    $marcar.Text = 'Marcar cuentas del dominio'
    $marcar.Location = New-Object System.Drawing.Point(8, 8)
    $marcar.Width = 210
    $marcar.Height = 32
    Set-BotonPlano -Boton $marcar -Fondo $script:ColorArena -Texto $script:ColorNoche -Tamano 9
    $quitar = New-Object System.Windows.Forms.Button
    $quitar.Text = 'Quitar marcas'
    $quitar.Location = New-Object System.Drawing.Point(226, 8)
    $quitar.Width = 120
    $quitar.Height = 32
    Set-BotonPlano -Boton $quitar -Fondo $script:ColorArena -Texto $script:ColorNoche -Tamano 9
    $limpiar = New-Object System.Windows.Forms.Button
    $limpiar.Text = 'Quitar restos'
    $limpiar.Location = New-Object System.Drawing.Point(560, 8)
    $limpiar.Width = 140
    $limpiar.Height = 32
    $limpiar.Visible = $false
    Set-BotonPlano -Boton $limpiar -Fondo $script:ColorNoche -Texto ([System.Drawing.Color]::White) -Tamano 9
    $pausar = New-Object System.Windows.Forms.Button
    $pausar.Text = 'Pausar'
    $pausar.Width = 220
    $pausar.Height = 34
    $pausar.Visible = $false
    $pausar.Top = 7
    Set-BotonPlano -Boton $pausar -Fondo $script:ColorLima -Texto $script:ColorNoche -Tamano 10
    $accion = New-Object System.Windows.Forms.Button
    $accion.Text = 'Copiar carpetas'
    $accion.Location = New-Object System.Drawing.Point(720, 7)
    $accion.Width = 220
    $accion.Height = 34
    Set-BotonPlano -Boton $accion -Fondo $script:ColorLima -Texto $script:ColorNoche -Tamano 10
    $elevar = New-Object System.Windows.Forms.Button
    $elevar.Text = 'Abrir como administrador'
    $elevar.Location = New-Object System.Drawing.Point(360, 8)
    $elevar.Width = 200
    $elevar.Height = 32
    $elevar.Visible = -not (Test-EsAdministrador)
    Set-BotonPlano -Boton $elevar -Fondo $script:ColorHoja -Texto ([System.Drawing.Color]::White) -Tamano 9
    $botones.Controls.Add($marcar)
    $botones.Controls.Add($quitar)
    $botones.Controls.Add($limpiar)
    $botones.Controls.Add($elevar)
    $botones.Controls.Add($pausar)
    $botones.Controls.Add($accion)

    $colorCarril = $script:ColorCarril
    $etiquetaTotal = New-Object System.Windows.Forms.Label
    $etiquetaTotal.Text = 'Total'
    $etiquetaTotal.Height = 20
    $etiquetaTotal.ForeColor = [System.Drawing.Color]::White
    $etiquetaTotal.BackColor = $script:ColorGris
    $etiquetaTotal.Font = Get-FuenteMarca -Tamano 9 -Estilo Bold
    $carrilTotal = New-Object System.Windows.Forms.Panel
    $carrilTotal.Height = 14
    $carrilTotal.BackColor = $colorCarril
    $carrilTotal.Tag = 0
    $rellenoTotal = New-Object System.Windows.Forms.Panel
    $rellenoTotal.BackColor = $script:ColorLima
    $rellenoTotal.Height = 14
    $carrilTotal.Controls.Add($rellenoTotal)
    $etiquetaArchivo = New-Object System.Windows.Forms.Label
    $etiquetaArchivo.Text = 'Archivo'
    $etiquetaArchivo.Height = 20
    $etiquetaArchivo.ForeColor = [System.Drawing.Color]::White
    $etiquetaArchivo.BackColor = $script:ColorGris
    $etiquetaArchivo.Font = Get-FuenteMarca -Tamano 9 -Estilo Bold
    $carrilArchivo = New-Object System.Windows.Forms.Panel
    $carrilArchivo.Height = 14
    $carrilArchivo.BackColor = $colorCarril
    $carrilArchivo.Tag = 0
    $rellenoArchivo = New-Object System.Windows.Forms.Panel
    $rellenoArchivo.BackColor = [System.Drawing.Color]::FromArgb(156, 64, 52)
    $rellenoArchivo.Height = 14
    $carrilArchivo.Controls.Add($rellenoArchivo)

    $estado = New-Object System.Windows.Forms.Label
    $estado.Height = 22
    $estado.Text = 'En espera'
    $estado.ForeColor = [System.Drawing.Color]::White
    $estado.BackColor = $script:ColorGris
    $estado.Font = Get-FuenteMarca -Tamano 9
    $estado.Padding = New-Object System.Windows.Forms.Padding(4, 2, 0, 0)

    $marcoRegistro = New-Object System.Windows.Forms.Panel
    $marcoRegistro.BackColor = $script:ColorArena
    $marcoRegistro.Padding = New-Object System.Windows.Forms.Padding(2)
    $registro = New-Object System.Windows.Forms.TextBox
    $registro.Multiline = $true
    $registro.ReadOnly = $true
    $registro.ScrollBars = 'Vertical'
    $registro.BorderStyle = 'None'
    $registro.Dock = 'Fill'
    $registro.BackColor = $script:ColorCarril
    $registro.ForeColor = [System.Drawing.Color]::White
    $registro.Font = Get-FuenteMarca -Tamano 9
    $marcoRegistro.Controls.Add($registro)

    $pie = New-Object System.Windows.Forms.Label
    $pie.Height = 34
    $pie.Text = '  No usa internet. No borra el equipo antiguo. No copia programas ni contraseñas: el inventario solo los anota.'
    $pie.ForeColor = [System.Drawing.Color]::White
    $pie.BackColor = [System.Drawing.Color]::Transparent
    $pie.Font = Get-FuenteMarca -Tamano 9
    $pie.TextAlign = 'MiddleLeft'

    $marcoLista = New-Object System.Windows.Forms.Panel
    $marcoLista.BackColor = [System.Drawing.Color]::White
    $lista = New-Object System.Windows.Forms.ListView
    $lista.View = 'Details'
    $lista.CheckBoxes = $true
    $lista.FullRowSelect = $true
    $lista.GridLines = $false
    $lista.BorderStyle = 'None'
    $lista.BackColor = $script:ColorGris
    $lista.ForeColor = [System.Drawing.Color]::White
    $lista.Font = Get-FuenteMarca -Tamano 10
    [void]$lista.Columns.Add('Persona', 280)
    [void]$lista.Columns.Add('Estado', 180)
    [void]$lista.Columns.Add('Carpetas', 420)
    $marcoLista.Controls.Add($lista)

    $filaDisco = New-Object System.Windows.Forms.Panel
    $filaDisco.Height = 28
    $filaDisco.BackColor = $script:ColorGris
    $discoOpcion = New-Object System.Windows.Forms.CheckBox
    $discoOpcion.Text = 'Copiar Disco Local D'
    $discoOpcion.AutoSize = $true
    $discoOpcion.ForeColor = [System.Drawing.Color]::White
    $discoOpcion.BackColor = $script:ColorGris
    $discoOpcion.Font = Get-FuenteMarca -Tamano 10
    $discoOpcion.Location = New-Object System.Drawing.Point(12, 4)
    $inventarioOpcion = New-Object System.Windows.Forms.CheckBox
    $inventarioOpcion.Text = 'Inventariar aplicaciones'
    $inventarioOpcion.AutoSize = $true
    $inventarioOpcion.ForeColor = [System.Drawing.Color]::White
    $inventarioOpcion.BackColor = $script:ColorGris
    $inventarioOpcion.Font = Get-FuenteMarca -Tamano 10
    $inventarioOpcion.Location = New-Object System.Drawing.Point(230, 4)
    $fuenteEtiqueta = New-Object System.Windows.Forms.Label
    $fuenteEtiqueta.Text = 'Fuente'
    $fuenteEtiqueta.AutoSize = $true
    $fuenteEtiqueta.ForeColor = [System.Drawing.Color]::White
    $fuenteEtiqueta.BackColor = $script:ColorGris
    $fuenteEtiqueta.Location = New-Object System.Drawing.Point(12, 36)
    $fuenteDisco = New-Object System.Windows.Forms.TextBox
    $fuenteDisco.Location = New-Object System.Drawing.Point(78, 32)
    $fuenteDisco.BackColor = $script:ColorCarril
    $fuenteDisco.ForeColor = [System.Drawing.Color]::White
    $fuenteDisco.BorderStyle = 'FixedSingle'
    $elegirFuente = New-Object System.Windows.Forms.Button
    $elegirFuente.Text = 'Elegir fuente'
    $elegirFuente.Width = 110
    $elegirFuente.Height = 26
    Set-BotonPlano -Boton $elegirFuente -Fondo $script:ColorHoja -Texto ([System.Drawing.Color]::White) -Tamano 8
    $destinoEtiqueta = New-Object System.Windows.Forms.Label
    $destinoEtiqueta.Text = 'Destino'
    $destinoEtiqueta.AutoSize = $true
    $destinoEtiqueta.ForeColor = [System.Drawing.Color]::White
    $destinoEtiqueta.BackColor = $script:ColorGris
    $destinoDisco = New-Object System.Windows.Forms.TextBox
    $destinoDisco.BackColor = $script:ColorCarril
    $destinoDisco.ForeColor = [System.Drawing.Color]::White
    $destinoDisco.BorderStyle = 'FixedSingle'
    $elegirDestino = New-Object System.Windows.Forms.Button
    $elegirDestino.Text = 'Elegir destino'
    $elegirDestino.Width = 120
    $elegirDestino.Height = 26
    Set-BotonPlano -Boton $elegirDestino -Fondo $script:ColorHoja -Texto ([System.Drawing.Color]::White) -Tamano 8
    $notaDisco = New-Object System.Windows.Forms.Label
    $notaDisco.Text = 'El disco se guarda en la carpeta del equipo, dentro de Disco Local D.'
    $notaDisco.ForeColor = [System.Drawing.Color]::White
    $notaDisco.BackColor = $script:ColorGris
    $notaDisco.Visible = $false
    $buscarCarpetas = New-Object System.Windows.Forms.Button
    $buscarCarpetas.Text = 'Buscar carpetas'
    $buscarCarpetas.Width = 170
    $buscarCarpetas.Height = 24
    Set-BotonPlano -Boton $buscarCarpetas -Fondo $script:ColorArena -Texto $script:ColorNoche -Tamano 8
    $buscarCarpetas.Anchor = 'Top,Right'
    $filaDisco.Controls.Add($discoOpcion)
    $filaDisco.Controls.Add($inventarioOpcion)
    $filaDisco.Controls.Add($fuenteEtiqueta)
    $filaDisco.Controls.Add($fuenteDisco)
    $filaDisco.Controls.Add($elegirFuente)
    $filaDisco.Controls.Add($destinoEtiqueta)
    $filaDisco.Controls.Add($destinoDisco)
    $filaDisco.Controls.Add($elegirDestino)
    $filaDisco.Controls.Add($notaDisco)
    $filaDisco.Controls.Add($buscarCarpetas)

    $colorColumnaNotas = [System.Drawing.Color]::FromArgb(48, 48, 48)
    $panelNotas = New-Object System.Windows.Forms.Panel
    $panelNotas.Visible = $false
    $panelNotas.BackColor = $script:ColorGris
    Enable-DobleBuffer -Control $panelNotas
    $columnaNotas = New-Object System.Windows.Forms.Panel
    $columnaNotas.BackColor = $colorColumnaNotas
    $tituloColumnaNotas = New-Object System.Windows.Forms.Label
    $tituloColumnaNotas.Text = 'Notas de la versión'
    $tituloColumnaNotas.AutoSize = $true
    $tituloColumnaNotas.ForeColor = [System.Drawing.Color]::White
    $tituloColumnaNotas.BackColor = $colorColumnaNotas
    $tituloColumnaNotas.Font = Get-FuenteMarca -Tamano 12 -Estilo Bold
    $listaNotas = New-Object System.Windows.Forms.ListBox
    $listaNotas.IntegralHeight = $false
    $listaNotas.BorderStyle = 'None'
    $listaNotas.DrawMode = 'OwnerDrawFixed'
    $listaNotas.ItemHeight = 36
    $listaNotas.BackColor = $colorColumnaNotas
    $listaNotas.ForeColor = [System.Drawing.Color]::White
    $listaNotas.Font = Get-FuenteMarca -Tamano 10 -Estilo Bold
    Add-DibujoListaNotas -Lista $listaNotas
    $detalleNotas = New-Object System.Windows.Forms.Panel
    $detalleNotas.BackColor = $script:ColorGris
    $tituloNota = New-Object System.Windows.Forms.Label
    $tituloNota.Text = ''
    $tituloNota.AutoSize = $true
    $tituloNota.ForeColor = [System.Drawing.Color]::White
    $tituloNota.BackColor = $script:ColorGris
    $tituloNota.Font = Get-FuenteMarca -Tamano 22 -Estilo Bold
    $fechaNota = New-Object System.Windows.Forms.Label
    $fechaNota.Text = ' '
    $fechaNota.AutoSize = $true
    $fechaNota.ForeColor = $script:ColorLima
    $fechaNota.BackColor = $script:ColorGris
    $fechaNota.Font = Get-FuenteMarca -Tamano 10
    $cuentaNota = New-Object System.Windows.Forms.Label
    $cuentaNota.Text = ''
    $cuentaNota.AutoSize = $true
    $cuentaNota.ForeColor = [System.Drawing.Color]::White
    $cuentaNota.BackColor = $script:ColorGris
    $cuentaNota.Font = Get-FuenteMarca -Tamano 10
    $cuerpoNota = New-Object System.Windows.Forms.TextBox
    $cuerpoNota.Multiline = $true
    $cuerpoNota.ReadOnly = $true
    $cuerpoNota.WordWrap = $true
    $cuerpoNota.ScrollBars = 'Vertical'
    $cuerpoNota.BorderStyle = 'None'
    $cuerpoNota.BackColor = $script:ColorGris
    $cuerpoNota.ForeColor = [System.Drawing.Color]::White
    $cuerpoNota.Font = Get-FuenteMarca -Tamano 10
    $masReciente = New-Object System.Windows.Forms.Button
    $masReciente.Text = 'Más reciente'
    $masReciente.Height = 36
    Set-BotonPlano -Boton $masReciente -Fondo $script:ColorArena -Texto $script:ColorNoche -Tamano 9
    $masAntigua = New-Object System.Windows.Forms.Button
    $masAntigua.Text = 'Más antigua'
    $masAntigua.Height = 36
    Set-BotonPlano -Boton $masAntigua -Fondo $script:ColorArena -Texto $script:ColorNoche -Tamano 9
    $columnaNotas.Controls.Add($tituloColumnaNotas)
    $columnaNotas.Controls.Add($listaNotas)
    $detalleNotas.Controls.Add($tituloNota)
    $detalleNotas.Controls.Add($fechaNota)
    $detalleNotas.Controls.Add($cuentaNota)
    $detalleNotas.Controls.Add($cuerpoNota)
    $detalleNotas.Controls.Add($masReciente)
    $detalleNotas.Controls.Add($masAntigua)
    $panelNotas.Controls.Add($detalleNotas)
    $panelNotas.Controls.Add($columnaNotas)

    $hoja = New-Object System.Windows.Forms.Panel
    $hoja.BackColor = $script:ColorGris
    $form.Controls.Add($hoja)
    $form.Controls.Add($panelNotas)
    $hoja.SendToBack()
    $form.Controls.Add($marcoLista)
    $form.Controls.Add($filaDisco)
    $form.Controls.Add($filaRuta)
    $form.Controls.Add($modo)
    $form.Controls.Add($cabecera)
    $form.Controls.Add($botones)
    $form.Controls.Add($etiquetaTotal)
    $form.Controls.Add($carrilTotal)
    $form.Controls.Add($etiquetaArchivo)
    $form.Controls.Add($carrilArchivo)
    $form.Controls.Add($estado)
    $form.Controls.Add($marcoRegistro)
    $form.Controls.Add($pie)

    $script:ui = @{
        Formulario = $form
        Lista = $lista
        MarcoLista = $marcoLista
        Ruta = $ruta
        RutaEtiqueta = $etiqueta
        Examinar = $examinar
        Antiguo = $antiguo
        Nuevo = $nuevo
        SinSuspension = $sinSuspension
        Marcar = $marcar
        Quitar = $quitar
        Limpiar = $limpiar
        Accion = $accion
        Pausar = $pausar
        Elevar = $elevar
        EtiquetaTotal = $etiquetaTotal
        CarrilTotal = $carrilTotal
        RellenoTotal = $rellenoTotal
        EtiquetaArchivo = $etiquetaArchivo
        CarrilArchivo = $carrilArchivo
        RellenoArchivo = $rellenoArchivo
        Estado = $estado
        Registro = $registro
        MarcoRegistro = $marcoRegistro
        Cabecera = $cabecera
        Titulo = $titulo
        Subtitulo = $subtitulo
        Logo = $logo
        ImagenLogo = $imagenLogo
        Fondo = $null
        ImagenFondo = $imagenFondo
        MapaFondo = $null
        Hoja = $hoja
        Modo = $modo
        FilaRuta = $filaRuta
        Pie = $pie
        Botones = $botones
        FilaDisco = $filaDisco
        DiscoOpcion = $discoOpcion
        InventarioOpcion = $inventarioOpcion
        FuenteEtiqueta = $fuenteEtiqueta
        FuenteDisco = $fuenteDisco
        ElegirFuente = $elegirFuente
        DestinoEtiqueta = $destinoEtiqueta
        DestinoDisco = $destinoDisco
        ElegirDestino = $elegirDestino
        NotaDisco = $notaDisco
        BuscarCarpetas = $buscarCarpetas
        BotonInventario = $botonInventario
        BotonComparar = $botonComparar
        BotonNotas = $botonNotas
        Inicio = $inicio
        AyudaInicio = $ayudaInicio
        PanelNotas = $panelNotas
        ColumnaNotas = $columnaNotas
        TituloColumnaNotas = $tituloColumnaNotas
        ListaNotas = $listaNotas
        DetalleNotas = $detalleNotas
        TituloNota = $tituloNota
        FechaNota = $fechaNota
        CuentaNota = $cuentaNota
        CuerpoNota = $cuerpoNota
        MasReciente = $masReciente
        MasAntigua = $masAntigua
    }

    $form.Add_FormClosed({
        try {
            if ($script:ui -and $script:ui.Logo -and $script:ui.Logo.Image) {
                $mostrada = $script:ui.Logo.Image
                $script:ui.Logo.Image = $null
                if (-not ($script:ui.ImagenLogo -and [object]::ReferenceEquals($mostrada, $script:ui.ImagenLogo))) {
                    $mostrada.Dispose()
                }
            }
            if ($script:ui -and $script:ui.ImagenLogo) {
                $script:ui.ImagenLogo.Dispose()
                $script:ui.ImagenLogo = $null
            }
            foreach ($controlFondo in @($script:ui.Formulario, $script:ui.Modo, $script:ui.Cabecera)) {
                if ($controlFondo -and $controlFondo.BackgroundImage) {
                    $imgFondo = $controlFondo.BackgroundImage
                    $controlFondo.BackgroundImage = $null
                    $esOriginal = ($script:ui.ImagenFondo -and [object]::ReferenceEquals($imgFondo, $script:ui.ImagenFondo))
                    if (-not $esOriginal) {
                        try { $imgFondo.Dispose() } catch { }
                    }
                }
            }
            $script:ui.MapaFondo = $null
            if ($script:ui.ImagenFondo) {
                $script:ui.ImagenFondo.Dispose()
                $script:ui.ImagenFondo = $null
            }
        } catch { }
    })
    $form.Add_Resize({
        try { Update-DisposicionVentana } catch { }
    })
    $form.Add_Shown({
        param($origen, $ev)
        try { Update-DisposicionVentana } catch { }
        $ventana = $origen
        if (-not $ventana -and $script:ui) { $ventana = $script:ui.Formulario }
        try { if ($ventana) { $ventana.Opacity = 1 } } catch { }
    })
    Update-DisposicionVentana

    $antiguo.Add_CheckedChanged({
        if (-not $script:ui.Antiguo.Checked) { return }
        Actualizar-TextoAccion
        $script:paqueteLeido = $null
        try { Cargar-ListaEquipo } catch { Add-LineaPantalla $_.Exception.Message }
        try { Update-DisposicionVentana } catch { }
    })
    $nuevo.Add_CheckedChanged({
        if (-not $script:ui.Nuevo.Checked) { return }
        Actualizar-TextoAccion
        Limpiar-Lista
        $script:paqueteLeido = $null
        Add-LineaPantalla 'Elige la carpeta donde está la copia del equipo antiguo.'
        try { Update-DisposicionVentana } catch { }
    })
    $discoOpcion.Add_CheckedChanged({
        try { Update-DisposicionVentana } catch { }
    })
    $lista.Add_ItemCheck({
        if ($script:ajustandoLista) { return }
        if (-not $script:enCurso) { return }
        if ($args.Count -lt 1) { return }
        $cambio = $args[$args.Count - 1]
        if ($null -eq $cambio) { return }
        if ($cambio.NewValue -eq $cambio.CurrentValue) { return }
        $cambio.NewValue = $cambio.CurrentValue
    })
    $lista.Add_ItemChecked({
        if ($script:ajustandoLista -or $script:enCurso) { return }
        try { Update-DisposicionVentana } catch { }
    })
    $sinSuspension.Add_CheckedChanged({
        if ($script:ajustandoSuspension) { return }
        $pedido = [bool]$script:ui.SinSuspension.Checked
        $pudo = $false
        try { $pudo = Set-EquipoSinSuspension -Activo $pedido } catch { $pudo = $false }
        if (-not $pudo) {
            $script:ajustandoSuspension = $true
            $script:ui.SinSuspension.Checked = $false
            $script:ajustandoSuspension = $false
            Add-LineaPantalla 'Windows no dejó evitar la suspensión.'
            return
        }
        if ($pedido) {
            Add-LineaPantalla 'El equipo no se suspenderá y la pantalla seguirá encendida mientras esta ventana siga abierta.'
        } else {
            Add-LineaPantalla 'El equipo ya puede volver a suspenderse.'
        }
    })
    $buscarCarpetas.Add_Click({
        try { Invoke-BuscarCarpetas } catch { Add-LineaPantalla $_.Exception.Message }
    })
    $elegirFuente.Add_Click({
        try {
            $elegida = Elegir-Carpeta -Descripcion 'Elige la fuente del Disco Local D'
            if ($elegida) { $script:ui.FuenteDisco.Text = $elegida }
        } catch {
            Add-LineaPantalla $_.Exception.Message
        }
    })
    $elegirDestino.Add_Click({
        try {
            $elegida = Elegir-Carpeta -Descripcion 'Elige el destino del Disco Local D'
            if ($elegida) { $script:ui.DestinoDisco.Text = $elegida }
        } catch {
            Add-LineaPantalla $_.Exception.Message
        }
    })
    $examinar.Add_Click({
        try {
            if ($script:ui.Nuevo.Checked) {
                $elegida = Elegir-Carpeta -Descripcion 'Elige la carpeta de la copia'
                if ($elegida) { Cargar-ListaPaquete -Ruta $elegida }
            } else {
                $elegida = Elegir-Carpeta -Descripcion 'Elige dónde guardar la copia'
                if ($elegida) { $script:ui.Ruta.Text = $elegida }
            }
        } catch {
            Add-LineaPantalla $_.Exception.Message
        }
    })
    $marcar.Add_Click({
        try {
            foreach ($item in @($script:ui.Lista.Items)) {
                $apartada = $false
                if ($item.Tag) {
                    $cuentaTag = $item.Tag
                    $apartada = Test-CuentaApartada -Dominio ([string]($cuentaTag.Dominio)) -Usuario ([string]($cuentaTag.Usuario))
                }
                if ($apartada) {
                    $item.Checked = $false
                } elseif ($script:ui.Nuevo.Checked) {
                    $item.Checked = $true
                } elseif ($item.Tag) {
                    $item.Checked = [bool]$item.Tag.EsDominio
                }
            }
        } catch {
            Add-LineaPantalla $_.Exception.Message
        }
    })
    $quitar.Add_Click({
        try {
            foreach ($item in @($script:ui.Lista.Items)) { $item.Checked = $false }
        } catch {
            Add-LineaPantalla $_.Exception.Message
        }
    })
    $elevar.Add_Click({
        try { Start-ComoAdministrador } catch { Add-LineaPantalla $_.Exception.Message }
    })
    $limpiar.Add_Click({
        try { Invoke-LimpiezaDesdeVentana } catch { Add-LineaPantalla $_.Exception.Message }
    })
    $pausar.Add_Click({
        if (-not $script:enCurso) { return }
        $script:enPausa = -not $script:enPausa
        if ($script:enPausa) {
            $script:ui.Pausar.Text = 'Continuar'
            $script:ui.Estado.Text = 'En pausa. Pulsa Continuar para seguir.'
        } else {
            $script:ui.Pausar.Text = 'Pausar'
        }
    })
    $accion.Add_Click({
        try { Invoke-CopiaDesdeVentana } catch { Add-LineaPantalla $_.Exception.Message }
    })
    $botonInventario.Add_Click({
        try { Start-InventarioDesdeVentana -Comparador $false } catch { Add-LineaPantalla $_.Exception.Message }
    })
    $botonComparar.Add_Click({
        try { Start-InventarioDesdeVentana -Comparador $true } catch { Add-LineaPantalla $_.Exception.Message }
    })
    $botonNotas.Add_Click({
        try { Set-NotasVisibles -Visible (-not $script:ui.PanelNotas.Visible) } catch { Add-LineaPantalla $_.Exception.Message }
    })
    $listaNotas.Add_SelectedIndexChanged({
        if ($script:cargandoNotas) { return }
        $indice = [int]$script:ui.ListaNotas.SelectedIndex
        if ($indice -lt 0 -or -not $script:notasVersion -or $indice -ge $script:notasVersion.Count) { return }
        if ($script:notasVersion[$indice].EsGrupo) {
            $siguiente = Get-IndiceNotaVecina -Desde $indice -Paso 1
            if ($siguiente -lt 0) { $siguiente = Get-IndiceNotaVecina -Desde $indice -Paso -1 }
            if ($siguiente -ge 0 -and $siguiente -ne $indice) { $script:ui.ListaNotas.SelectedIndex = $siguiente }
            return
        }
        Update-DetalleNota -Indice $indice
    })
    $masReciente.Add_Click({
        $actual = [int]$script:ui.ListaNotas.SelectedIndex
        $vecina = Get-IndiceNotaVecina -Desde $actual -Paso -1
        if ($vecina -ge 0) { $script:ui.ListaNotas.SelectedIndex = $vecina }
    })
    $masAntigua.Add_Click({
        $actual = [int]$script:ui.ListaNotas.SelectedIndex
        $vecina = Get-IndiceNotaVecina -Desde $actual -Paso 1
        if ($vecina -ge 0) { $script:ui.ListaNotas.SelectedIndex = $vecina }
    })
    $form.Add_FormClosing({
        if ($script:enCurso) {
            $script:pedidoDetener.Set() | Out-Null
            try { [MigracionPerfiles.Nativo]::MarcarDetencion() } catch { }
            $_.Cancel = $true
            $script:ui.Estado.Text = 'Deteniendo... cuando termine, ciérralo de nuevo.'
            return
        }
        try { Set-EquipoSinSuspension -Activo $false | Out-Null } catch { }
    })
    if (-not (Test-EsAdministrador)) {
        $accion.Enabled = $false
        Add-LineaPantalla 'Ábrelo como administrador para copiar. Puedes ver la lista, pero la copia está desactivada.'
    }
    try { Cargar-ListaEquipo } catch { Add-LineaPantalla $_.Exception.Message }
    return $form
}

function Show-Ventana {
    $form = New-FormularioPrincipal
    [System.Windows.Forms.Application]::Run($form)
}
