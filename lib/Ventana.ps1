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
    $script:estiloListo = $true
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
        $script:ui.Cabecera.SetBounds(0, 0, $w, 78)
        $script:ui.Modo.SetBounds(0, 78, $w, 40)
        $script:ui.FilaRuta.SetBounds(0, 118, $w, 40)
        $script:ui.Ruta.Width = [Math]::Max(200, $w - 340)
        $script:ui.Examinar.Left = [Math]::Max(360, $w - 150)
        $script:ui.Pie.SetBounds(0, ($h - 28), $w, 28)
        $script:ui.Registro.SetBounds(12, ($h - 156), ($w - 24), 120)
        $script:ui.Estado.SetBounds(12, ($h - 180), ($w - 24), 22)
        $script:ui.Barra.SetBounds(16, ($h - 204), ($w - 32), 18)
        $script:ui.Botones.SetBounds(0, ($h - 256), $w, 48)
        $script:ui.Accion.Left = [Math]::Max(360, $w - 250)
        $script:ui.Elevar.Left = [Math]::Max(140, $w - 460)
        $script:ui.Lista.SetBounds(16, 166, [Math]::Max(200, $w - 32), [Math]::Max(80, $h - 430))
    } finally {
        $script:organizando = $false
    }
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
    $script:enCurso = $Ocupado
    $activo = -not $Ocupado
    $script:ui.Antiguo.Enabled = $activo
    $script:ui.Nuevo.Enabled = $activo
    $script:ui.Ruta.Enabled = $activo
    $script:ui.Examinar.Enabled = $activo
    $script:ui.Marcar.Enabled = $activo
    $script:ui.Quitar.Enabled = $activo
    $script:ui.Lista.Enabled = $activo
    if ($Ocupado) {
        $script:ui.Accion.Text = 'Detener'
        $script:ui.Accion.Enabled = $true
    } else {
        Actualizar-TextoAccion
        $script:ui.Accion.Enabled = (Test-EsAdministrador)
    }
}

function Actualizar-TextoAccion {
    if ($script:ui.Nuevo.Checked) {
        $script:ui.Accion.Text = 'Poner en los perfiles'
        $script:ui.Marcar.Text = 'Marcar todas'
        $script:ui.RutaEtiqueta.Text = 'Carpeta de la copia'
    } else {
        $script:ui.Accion.Text = 'Copiar carpetas'
        $script:ui.Marcar.Text = 'Marcar cuentas del dominio'
        $script:ui.RutaEtiqueta.Text = 'Guardar la copia en'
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
        $item.Checked = $true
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

function Elegir-Carpeta {
    param([string]$Descripcion)
    $dialogo = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialogo.Description = $Descripcion
    $dialogo.ShowNewFolderButton = $true
    $respuesta = $dialogo.ShowDialog($script:ui.Formulario)
    if ($respuesta -ne [System.Windows.Forms.DialogResult]::OK) { return '' }
    return [string]$dialogo.SelectedPath
}

function Start-ComoAdministrador {
    $vbs = Join-Path $script:RaizHerramienta 'Iniciar.vbs'
    if (-not (Test-Path -LiteralPath $vbs)) {
        throw 'No se encontró Iniciar.vbs junto al programa.'
    }
    $wscript = Join-Path $env:SystemRoot 'System32\wscript.exe'
    Start-Process -FilePath $wscript -ArgumentList @('//nologo', $vbs) -Verb RunAs -WindowStyle Hidden | Out-Null
}

function Invoke-CopiaDesdeVentana {
    if ($script:enCurso) {
        $script:pedidoDetener.Set() | Out-Null
        $script:ui.Estado.Text = 'Deteniendo la copia...'
        return
    }
    if (-not (Test-EsAdministrador)) {
        [System.Windows.Forms.MessageBox]::Show($script:ui.Formulario, 'Hay que abrirlo como administrador.', 'Migración de perfiles') | Out-Null
        return
    }
    $seleccion = Get-Seleccion
    if ($seleccion.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show($script:ui.Formulario, 'Elige al menos una persona.', 'Migración de perfiles') | Out-Null
        return
    }
    $ruta = $script:ui.Ruta.Text.Trim()
    if ([string]::IsNullOrEmpty($ruta)) {
        [System.Windows.Forms.MessageBox]::Show($script:ui.Formulario, 'Elige una carpeta.', 'Migración de perfiles') | Out-Null
        return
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
    $respuesta = [System.Windows.Forms.MessageBox]::Show($script:ui.Formulario, $aviso, 'Confirmar', $botones, $icono)
    if ($respuesta -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    $script:pedidoDetener.Reset() | Out-Null
    Set-ControlesOcupados -Ocupado $true
    $alAvance = {
        param($porcentaje, $mensaje)
        $script:ui.Barra.Value = [int]$porcentaje
        $script:ui.Estado.Text = [string]$mensaje
        [System.Windows.Forms.Application]::DoEvents()
    }
    $alAviso = {
        param($linea)
        Add-LineaPantalla -Texto ([string]$linea)
        [System.Windows.Forms.Application]::DoEvents()
    }
    $alCancelar = { $script:pedidoDetener.WaitOne(0) }
    $alTick = { [System.Windows.Forms.Application]::DoEvents() }
    try {
        if ($script:ui.Nuevo.Checked) {
            $sids = New-Object System.Collections.ArrayList
            foreach ($item in @($seleccion)) { [void]$sids.Add([string]$item.Sid) }
            $resultado = Import-Paquete -RutaPaquete $ruta -Sids $sids -AlAvance $alAvance -AlAviso $alAviso -AlCancelar $alCancelar -AlTick $alTick
            if ($resultado.Cancelado) {
                Add-LineaPantalla 'La preparación se detuvo. Puedes volver a ejecutarla para continuar.'
            } elseif ([int]$resultado.Fallos -gt 0 -and [int]$resultado.Preparados -eq 0) {
                Add-LineaPantalla 'No quedó preparada ninguna persona. Revisa los avisos de esta ventana.'
            } elseif ([int]$resultado.Fallos -gt 0) {
                Add-LineaPantalla 'Algunas personas no quedaron preparadas. Revisa los avisos.'
            } else {
                Add-LineaPantalla 'Listo. La carpeta quedó en Usuarios, con los archivos. El Explorador lo crea Windows al entrar.'
            }
        } else {
            $resultado = Export-Paquete -RutaSalida $ruta -Perfiles $seleccion -AlAvance $alAvance -AlAviso $alAviso -AlCancelar $alCancelar -AlTick $alTick
            if ($resultado.Cancelado) {
                Add-LineaPantalla 'La copia se detuvo. Puedes volver a ejecutarla para continuar.'
            } else {
                Add-LineaPantalla ('Copia guardada en ' + $resultado.Ruta)
            }
        }
    } catch {
        Add-LineaPantalla $_.Exception.Message
        [System.Windows.Forms.MessageBox]::Show($script:ui.Formulario, $_.Exception.Message, 'Migración de perfiles', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
    } finally {
        Set-ControlesOcupados -Ocupado $false
        $script:ui.Estado.Text = 'En espera'
    }
}

function New-FormularioPrincipal {
    Initialize-EstiloVentana
    if (-not $script:pedidoDetener) {
        $script:pedidoDetener = New-Object System.Threading.ManualResetEvent $false
    }
    $script:enCurso = $false
    $script:paqueteLeido = $null
    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'Migración de perfiles'
    $form.StartPosition = 'CenterScreen'
    $form.Size = New-Object System.Drawing.Size(980, 700)
    $form.MinimumSize = New-Object System.Drawing.Size(860, 620)
    $form.BackColor = [System.Drawing.Color]::FromArgb(247, 245, 242)
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 10)

    $cabecera = New-Object System.Windows.Forms.Panel
    $cabecera.Height = 78
    $cabecera.BackColor = [System.Drawing.Color]::FromArgb(27, 58, 75)
    $titulo = New-Object System.Windows.Forms.Label
    $titulo.Text = 'Migración de perfiles'
    $titulo.ForeColor = [System.Drawing.Color]::White
    $titulo.Font = New-Object System.Drawing.Font('Segoe UI', 16, [System.Drawing.FontStyle]::Bold)
    $titulo.AutoSize = $true
    $titulo.Location = New-Object System.Drawing.Point(16, 12)
    $subtitulo = New-Object System.Windows.Forms.Label
    $union = Get-UnionDelEquipo
    $dominioTxt = 'sin dominio'
    if ($union.EsDominio -and -not [string]::IsNullOrEmpty($union.Nombre)) { $dominioTxt = $union.Nombre }
    $adminTxt = 'sin permisos de administrador'
    if (Test-EsAdministrador) { $adminTxt = 'con permisos de administrador' }
    $subtitulo.Text = 'Equipo ' + $env:COMPUTERNAME + ' · ' + $dominioTxt + ' · ' + $adminTxt
    $subtitulo.ForeColor = [System.Drawing.Color]::FromArgb(232, 224, 208)
    $subtitulo.AutoSize = $true
    $subtitulo.Location = New-Object System.Drawing.Point(18, 46)
    $cabecera.Controls.Add($titulo)
    $cabecera.Controls.Add($subtitulo)

    $modo = New-Object System.Windows.Forms.Panel
    $modo.Height = 40
    $antiguo = New-Object System.Windows.Forms.RadioButton
    $antiguo.Text = 'Este es el equipo antiguo'
    $antiguo.Checked = $true
    $antiguo.AutoSize = $true
    $antiguo.Location = New-Object System.Drawing.Point(16, 12)
    $nuevo = New-Object System.Windows.Forms.RadioButton
    $nuevo.Text = 'Este es el equipo nuevo'
    $nuevo.AutoSize = $true
    $nuevo.Location = New-Object System.Drawing.Point(280, 12)
    $modo.Controls.Add($antiguo)
    $modo.Controls.Add($nuevo)

    $filaRuta = New-Object System.Windows.Forms.Panel
    $filaRuta.Height = 40
    $etiqueta = New-Object System.Windows.Forms.Label
    $etiqueta.Text = 'Guardar la copia en'
    $etiqueta.AutoSize = $true
    $etiqueta.Location = New-Object System.Drawing.Point(16, 10)
    $ruta = New-Object System.Windows.Forms.TextBox
    $ruta.Location = New-Object System.Drawing.Point(180, 7)
    $ruta.Width = 640
    $ruta.Anchor = 'Top,Left,Right'
    $examinar = New-Object System.Windows.Forms.Button
    $examinar.Text = 'Elegir carpeta'
    $examinar.Location = New-Object System.Drawing.Point(830, 5)
    $examinar.Width = 120
    $examinar.Anchor = 'Top,Right'
    $filaRuta.Controls.Add($etiqueta)
    $filaRuta.Controls.Add($ruta)
    $filaRuta.Controls.Add($examinar)

    $botones = New-Object System.Windows.Forms.Panel
    $botones.Height = 48
    $marcar = New-Object System.Windows.Forms.Button
    $marcar.Text = 'Marcar cuentas del dominio'
    $marcar.Location = New-Object System.Drawing.Point(16, 10)
    $marcar.Width = 210
    $quitar = New-Object System.Windows.Forms.Button
    $quitar.Text = 'Quitar marcas'
    $quitar.Location = New-Object System.Drawing.Point(236, 10)
    $quitar.Width = 120
    $accion = New-Object System.Windows.Forms.Button
    $accion.Text = 'Copiar carpetas'
    $accion.Location = New-Object System.Drawing.Point(720, 8)
    $accion.Width = 220
    $accion.Height = 34
    $accion.Anchor = 'Top,Right'
    $accion.BackColor = [System.Drawing.Color]::FromArgb(27, 58, 75)
    $accion.ForeColor = [System.Drawing.Color]::White
    $accion.FlatStyle = 'Flat'
    $elevar = New-Object System.Windows.Forms.Button
    $elevar.Text = 'Abrir como administrador'
    $elevar.Location = New-Object System.Drawing.Point(500, 10)
    $elevar.Width = 200
    $elevar.Anchor = 'Top,Right'
    $elevar.Visible = -not (Test-EsAdministrador)
    $botones.Controls.Add($marcar)
    $botones.Controls.Add($quitar)
    $botones.Controls.Add($elevar)
    $botones.Controls.Add($accion)

    $barra = New-Object System.Windows.Forms.ProgressBar
    $barra.Height = 18
    $barra.Minimum = 0
    $barra.Maximum = 100

    $estado = New-Object System.Windows.Forms.Label
    $estado.Height = 22
    $estado.Text = 'En espera'
    $estado.Padding = New-Object System.Windows.Forms.Padding(16, 4, 0, 0)

    $registro = New-Object System.Windows.Forms.TextBox
    $registro.Height = 120
    $registro.Multiline = $true
    $registro.ReadOnly = $true
    $registro.ScrollBars = 'Vertical'
    $registro.BackColor = [System.Drawing.Color]::FromArgb(255, 253, 248)
    $registro.Font = New-Object System.Drawing.Font('Segoe UI', 9)

    $pie = New-Object System.Windows.Forms.Label
    $pie.Height = 28
    $pie.Text = '  No usa internet. No borra nada del equipo antiguo. No copia programas ni contraseñas.'
    $pie.ForeColor = [System.Drawing.Color]::FromArgb(70, 80, 90)
    $pie.BackColor = [System.Drawing.Color]::FromArgb(232, 224, 208)

    $lista = New-Object System.Windows.Forms.ListView
    $lista.View = 'Details'
    $lista.CheckBoxes = $true
    $lista.FullRowSelect = $true
    $lista.GridLines = $true
    [void]$lista.Columns.Add('Persona', 280)
    [void]$lista.Columns.Add('Estado', 180)
    [void]$lista.Columns.Add('Carpetas', 420)

    $form.Controls.Add($lista)
    $form.Controls.Add($filaRuta)
    $form.Controls.Add($modo)
    $form.Controls.Add($cabecera)
    $form.Controls.Add($botones)
    $form.Controls.Add($barra)
    $form.Controls.Add($estado)
    $form.Controls.Add($registro)
    $form.Controls.Add($pie)

    $script:ui = @{
        Formulario = $form
        Lista = $lista
        Ruta = $ruta
        RutaEtiqueta = $etiqueta
        Examinar = $examinar
        Antiguo = $antiguo
        Nuevo = $nuevo
        Marcar = $marcar
        Quitar = $quitar
        Accion = $accion
        Elevar = $elevar
        Barra = $barra
        Estado = $estado
        Registro = $registro
        Cabecera = $cabecera
        Modo = $modo
        FilaRuta = $filaRuta
        Pie = $pie
        Botones = $botones
    }

    $form.Add_Resize({
        try { Update-DisposicionVentana } catch { }
    })
    Update-DisposicionVentana

    $antiguo.Add_CheckedChanged({
        if (-not $script:ui.Antiguo.Checked) { return }
        Actualizar-TextoAccion
        $script:paqueteLeido = $null
        try { Cargar-ListaEquipo } catch { Add-LineaPantalla $_.Exception.Message }
    })
    $nuevo.Add_CheckedChanged({
        if (-not $script:ui.Nuevo.Checked) { return }
        Actualizar-TextoAccion
        Limpiar-Lista
        $script:paqueteLeido = $null
        Add-LineaPantalla 'Elige la carpeta donde está la copia del equipo antiguo.'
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
                if ($script:ui.Nuevo.Checked) {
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
    $accion.Add_Click({
        try { Invoke-CopiaDesdeVentana } catch { Add-LineaPantalla $_.Exception.Message }
    })
    $form.Add_FormClosing({
        if ($script:enCurso) {
            $script:pedidoDetener.Set() | Out-Null
            $_.Cancel = $true
            $script:ui.Estado.Text = 'Deteniendo... cuando termine, ciérralo de nuevo.'
        }
    })
    if (-not (Test-EsAdministrador)) {
        $accion.Enabled = $false
        Add-LineaPantalla 'Ábrelo como administrador para copiar. Puedes ver la lista, pero la copia está desactivada.'
    }
    try { Cargar-ListaEquipo } catch { Add-LineaPantalla $_.Exception.Message }
    return $form
}

function Hide-Consola {
    if (-not ('MigracionPerfiles.Consola' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace MigracionPerfiles {
    public static class Consola {
        [DllImport("kernel32.dll")]
        public static extern IntPtr GetConsoleWindow();
        [DllImport("user32.dll")]
        public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    }
}
'@
    }
    $hwnd = [MigracionPerfiles.Consola]::GetConsoleWindow()
    if ($hwnd -ne [IntPtr]::Zero) {
        [void][MigracionPerfiles.Consola]::ShowWindow($hwnd, 0)
    }
}

function Show-Ventana {
    Hide-Consola
    $form = New-FormularioPrincipal
    $form.Add_Shown({
        Hide-Consola
        $form.Activate()
    })
    [System.Windows.Forms.Application]::Run($form)
}
