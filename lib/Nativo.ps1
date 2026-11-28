# Acceso local a Windows. No abre conexiones de red.
$ErrorActionPreference = 'Stop'

$script:CodigoNativo = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using Microsoft.Win32.SafeHandles;

namespace MigracionPerfiles
{
    public static class Nativo
    {
        [DllImport("userenv.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern int CreateProfile(
            string pszUserSid,
            string pszUserName,
            StringBuilder pszProfilePath,
            uint cchProfilePath);

        [DllImport("netapi32.dll", CharSet = CharSet.Unicode)]
        static extern int NetGetJoinInformation(
            string lpServer,
            out IntPtr lpNameBuffer,
            out int bufferType);

        [DllImport("netapi32.dll")]
        static extern int NetApiBufferFree(IntPtr buffer);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern bool CreateHardLink(
            string lpFileName,
            string lpExistingFileName,
            IntPtr lpSecurityAttributes);

        public static string CrearPerfil(string sid, string usuario)
        {
            // CreateProfile rechaza un búfer mayor que MAX_PATH con el código 1783.
            StringBuilder sb = new StringBuilder(260, 260);
            int hr = CreateProfile(sid, usuario, sb, 260);
            return hr.ToString() + "|" + sb.ToString();
        }

        public static bool CrearEnlaceDuro(string nuevo, string existente)
        {
            return CreateHardLink(nuevo, existente, IntPtr.Zero);
        }

        const uint TokenAdjust = 0x0020;
        const uint TokenQuery = 0x0008;
        const uint PrivilegeEnabled = 0x00000002;
        const int KeyAllAccess = 0xF003F;
        const int OwnerGroupDacl = 0x00000001 | 0x00000002 | 0x00000004;
        static readonly IntPtr HkeyUsers = ClaveDeUsuarios();

        static IntPtr ClaveDeUsuarios()
        {
            if (IntPtr.Size == 8)
                return new IntPtr(0x80000003L);
            return new IntPtr(unchecked((int)0x80000003));
        }

        static IntPtr SumarPuntero(IntPtr origen, int desplazamiento)
        {
            long destino = origen.ToInt64() + desplazamiento;
            if (IntPtr.Size == 8)
                return new IntPtr(destino);
            return new IntPtr(unchecked((int)destino));
        }

        [DllImport("kernel32.dll")]
        static extern IntPtr GetCurrentProcess();

        [DllImport("kernel32.dll", SetLastError = true)]
        static extern bool CloseHandle(IntPtr handle);

        [DllImport("kernel32.dll")]
        static extern IntPtr LocalFree(IntPtr hMem);

        [DllImport("advapi32.dll", SetLastError = true)]
        static extern bool OpenProcessToken(IntPtr process, uint access, out IntPtr token);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern bool LookupPrivilegeValue(string system, string name, out long luid);

        [DllImport("advapi32.dll", SetLastError = true)]
        static extern bool AdjustTokenPrivileges(IntPtr token, bool disableAll, ref PrivilegioUnico nuevo, int longitud, IntPtr anterior, IntPtr devuelta);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegLoadKey(IntPtr hKey, string subKey, string file);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegUnLoadKey(IntPtr hKey, string subKey);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegOpenKeyEx(IntPtr hKey, string subKey, uint options, int sam, out IntPtr result);

        [DllImport("advapi32.dll")]
        static extern int RegCloseKey(IntPtr hKey);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegEnumKeyEx(IntPtr hKey, uint index, StringBuilder name, ref int cchName, IntPtr reserved, IntPtr lpClass, IntPtr cchClass, IntPtr lastWrite);

        [DllImport("advapi32.dll")]
        static extern int RegSetKeySecurity(IntPtr hKey, int securityInformation, IntPtr descriptor);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern bool ConvertStringSecurityDescriptorToSecurityDescriptor(string sddl, uint revision, out IntPtr descriptor, out uint size);

        [StructLayout(LayoutKind.Sequential, Pack = 4)]
        struct PrivilegioUnico
        {
            public uint Count;
            public uint Low;
            public int High;
            public uint Attributes;
        }

        static bool HabilitarPrivilegio(string nombre)
        {
            IntPtr token;
            if (!OpenProcessToken(GetCurrentProcess(), TokenAdjust | TokenQuery, out token))
                return false;
            try
            {
                long luid;
                if (!LookupPrivilegeValue(null, nombre, out luid))
                    return false;
                PrivilegioUnico tp = new PrivilegioUnico();
                tp.Count = 1;
                tp.Low = (uint)(luid & 0xFFFFFFFF);
                tp.High = (int)(luid >> 32);
                tp.Attributes = PrivilegeEnabled;
                if (!AdjustTokenPrivileges(token, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero))
                    return false;
                return Marshal.GetLastWin32Error() == 0;
            }
            finally
            {
                CloseHandle(token);
            }
        }

        static bool RutaDeHivePermitida(string ruta)
        {
            if (string.IsNullOrEmpty(ruta))
                return false;
            string full;
            try { full = Path.GetFullPath(ruta); }
            catch { return false; }
            if (!full.EndsWith("\\NTUSER.DAT", StringComparison.OrdinalIgnoreCase))
                return false;
            string perfil = Path.GetDirectoryName(full);
            if (string.IsNullOrEmpty(perfil))
                return false;
            string usuarios = Path.GetDirectoryName(perfil);
            if (string.IsNullOrEmpty(usuarios))
                return false;
            if (!string.Equals(Path.GetFileName(usuarios), "Users", StringComparison.OrdinalIgnoreCase))
                return false;
            string hoja = Path.GetFileName(perfil);
            if (string.IsNullOrEmpty(hoja))
                return false;
            string baja = hoja.ToLowerInvariant();
            if (baja == "default" || baja == "public" || baja == "default user" || baja == "all users" || baja == "defaultuser0")
                return false;
            return true;
        }

        static int AplicarDescriptor(string raiz, IntPtr descriptor)
        {
            Stack<string> pila = new Stack<string>();
            pila.Push(raiz);
            int hechas = 0;
            int tope = 200000;
            while (pila.Count > 0)
            {
                if (hechas > tope)
                    break;
                string actual = pila.Pop();
                if (actual.Length > 1024)
                    continue;
                IntPtr clave;
                int abierto = RegOpenKeyEx(HkeyUsers, actual, 0, KeyAllAccess, out clave);
                if (abierto != 0)
                {
                    if (hechas == 0)
                        return -abierto;
                    continue;
                }
                try
                {
                    int puesto = RegSetKeySecurity(clave, OwnerGroupDacl, descriptor);
                    if (puesto != 0)
                    {
                        if (hechas == 0)
                            return -puesto;
                        continue;
                    }
                    hechas++;
                    uint indice = 0;
                    while (pila.Count + hechas < tope)
                    {
                        StringBuilder nombre = new StringBuilder(512);
                        int cch = nombre.Capacity;
                        int enumerado = RegEnumKeyEx(clave, indice, nombre, ref cch, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero);
                        if (enumerado != 0)
                            break;
                        string hijo = nombre.ToString();
                        if (hijo.Length > 0 && hijo.IndexOf('\\') < 0 && hijo != "." && hijo != "..")
                        {
                            int partes = actual.Split('\\').Length;
                            if (partes < 80)
                                pila.Push(actual + "\\" + hijo);
                        }
                        indice++;
                    }
                }
                finally
                {
                    RegCloseKey(clave);
                }
            }
            return hechas;
        }

        public static string AsegurarHive(string ruta, string sid)
        {
            if (string.IsNullOrEmpty(sid) || sid.Length > 184 || !Regex.IsMatch(sid, "^S-1-5-21(-\\d+){4,12}$"))
                return "87|cuenta";
            if (!RutaDeHivePermitida(ruta))
                return "87|ruta";
            string full = Path.GetFullPath(ruta);
            if (!File.Exists(full))
                return "2|archivo";
            if (!HabilitarPrivilegio("SeRestorePrivilege") || !HabilitarPrivilegio("SeBackupPrivilege") || !HabilitarPrivilegio("SeTakeOwnershipPrivilege"))
                return "1314|privilegio";
            string montaje = "MP-" + sid;
            RegUnLoadKey(HkeyUsers, montaje);
            int carga = RegLoadKey(HkeyUsers, montaje, full);
            if (carga != 0)
                return carga.ToString() + "|carga";
            IntPtr descriptor = IntPtr.Zero;
            try
            {
                string sddl = "O:" + sid + "G:" + sid + "D:P(A;CI;KA;;;SY)(A;CI;KA;;;BA)(A;CI;KA;;;" + sid + ")";
                uint tamano;
                if (!ConvertStringSecurityDescriptorToSecurityDescriptor(sddl, 1, out descriptor, out tamano))
                    return "87|permiso";
                int hechas = AplicarDescriptor(montaje, descriptor);
                if (hechas <= 0)
                {
                    int codigo = hechas < 0 ? -hechas : 5;
                    return codigo.ToString() + "|permiso";
                }
                return "0|" + hechas.ToString();
            }
            finally
            {
                if (descriptor != IntPtr.Zero)
                    LocalFree(descriptor);
                RegUnLoadKey(HkeyUsers, montaje);
            }
        }

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern IntPtr CreateFileW(string nombre, uint acceso, uint compartir, IntPtr seguridad, uint disposicion, uint banderas, IntPtr plantilla);

        [DllImport("kernel32.dll", SetLastError = true)]
        static extern bool DeviceIoControl(IntPtr dispositivo, uint codigo, IntPtr entrada, uint tamEntrada, IntPtr salida, uint tamSalida, out uint devueltos, IntPtr superpuesto);

        [DllImport("ntdll.dll")]
        static extern int NtQueryDirectoryFile(IntPtr archivo, IntPtr evento, IntPtr rutina, IntPtr contexto, ref IoEstado io, IntPtr buffer, uint tamano, int clase, int uno, IntPtr nombre, int reinicio);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegQueryValueEx(IntPtr clave, string nombre, IntPtr reservado, out int tipo, byte[] datos, ref int tamano);

        [StructLayout(LayoutKind.Sequential)]
        struct IoEstado
        {
            public IntPtr Codigo;
            public IntPtr Informacion;
        }

        static readonly IntPtr IdentificadorInvalido = new IntPtr(-1);
        const uint LecturaGenerica = 0x80000000;
        const uint LecturaDeCopia = 0x0001 | 0x0008 | 0x0080 | 0x00100000;
        const uint CompartirTodo = 7;
        const uint AbrirExistente = 3;
        const uint BanderaCopia = 0x02000000;
        const uint BanderaNoSeguir = 0x00200000;
        const uint CodigoReparse = 0x000900A8;
        const int ClaveLectura = 0x20019;

        static string RutaParaAbrir(string ruta)
        {
            if (string.IsNullOrEmpty(ruta))
                return ruta;
            if (ruta.StartsWith(@"\\?\"))
                return ruta;
            if (ruta.Length >= 240)
                return @"\\?\" + ruta;
            return ruta;
        }

        static void PrivilegiosDeLectura()
        {
            HabilitarPrivilegio("SeBackupPrivilege");
            HabilitarPrivilegio("SeRestorePrivilege");
        }

        static IntPtr AbrirParaLeer(string ruta)
        {
            PrivilegiosDeLectura();
            string nombre = RutaParaAbrir(ruta);
            IntPtr handle = CreateFileW(nombre, LecturaGenerica, CompartirTodo, IntPtr.Zero, AbrirExistente, BanderaCopia, IntPtr.Zero);
            if (handle != IdentificadorInvalido)
                return handle;
            int error = Marshal.GetLastWin32Error();
            if (error != 5)
                return handle;
            PrivilegiosDeLectura();
            return CreateFileW(nombre, LecturaDeCopia, CompartirTodo, IntPtr.Zero, AbrirExistente, BanderaCopia, IntPtr.Zero);
        }

        public static FileStream AbrirLectura(string ruta)
        {
            IntPtr handle = AbrirParaLeer(ruta);
            if (handle == IdentificadorInvalido)
            {
                int error = Marshal.GetLastWin32Error();
                throw new IOException("No se pudo leer el archivo.", new System.ComponentModel.Win32Exception(error));
            }
            SafeFileHandle seguro = new SafeFileHandle(handle, true);
            return new FileStream(seguro, FileAccess.Read, 1048576, false);
        }

        public static string ListarDirectorio(string ruta)
        {
            if (string.IsNullOrEmpty(ruta))
                return "ERR";
            IntPtr handle = AbrirParaLeer(ruta);
            if (handle == IdentificadorInvalido)
                return "ERR";
            try
            {
                List<string> lista = new List<string>();
                IntPtr buffer = Marshal.AllocHGlobal(262144);
                try
                {
                    int reinicio = 1;
                    while (true)
                    {
                        IoEstado io = new IoEstado();
                        int estado = NtQueryDirectoryFile(handle, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, ref io, buffer, 262144, 1, 0, IntPtr.Zero, reinicio);
                        reinicio = 0;
                        if (estado == unchecked((int)0x80000006))
                            break;
                        if (estado != 0)
                            break;
                        int offset = 0;
                        while (true)
                        {
                            int siguiente = Marshal.ReadInt32(buffer, offset);
                            long tamano = Marshal.ReadInt64(buffer, offset + 40);
                            uint atributos = (uint)Marshal.ReadInt32(buffer, offset + 56);
                            int largoNombre = Marshal.ReadInt32(buffer, offset + 60);
                            if (largoNombre < 0 || largoNombre > 1024)
                                return "ERR";
                            string nombre = Marshal.PtrToStringUni(SumarPuntero(buffer, offset + 64), largoNombre / 2);
                            if (nombre != "." && nombre != "..")
                                lista.Add(atributos.ToString() + "\t" + tamano.ToString() + "\t" + nombre);
                            if (siguiente == 0)
                                break;
                            offset += siguiente;
                            if (offset < 0 || offset > 262144)
                                return "ERR";
                        }
                    }
                }
                finally
                {
                    Marshal.FreeHGlobal(buffer);
                }
                return "OK\n" + string.Join("\n", lista.ToArray());
            }
            finally
            {
                CloseHandle(handle);
            }
        }

        public static int EtiquetaReparse(string ruta)
        {
            IntPtr handle = CreateFileW(RutaParaAbrir(ruta), LecturaGenerica, CompartirTodo, IntPtr.Zero, AbrirExistente, BanderaCopia | BanderaNoSeguir, IntPtr.Zero);
            if (handle == IdentificadorInvalido)
                return 0;
            try
            {
                IntPtr buffer = Marshal.AllocHGlobal(16384);
                try
                {
                    uint devueltos;
                    if (!DeviceIoControl(handle, CodigoReparse, IntPtr.Zero, 0, buffer, 16384, out devueltos, IntPtr.Zero))
                        return 0;
                    if (devueltos < 4)
                        return 0;
                    return Marshal.ReadInt32(buffer, 0);
                }
                finally
                {
                    Marshal.FreeHGlobal(buffer);
                }
            }
            finally
            {
                CloseHandle(handle);
            }
        }

        public static string DestinoDeUnion(string ruta)
        {
            IntPtr handle = CreateFileW(RutaParaAbrir(ruta), LecturaGenerica, CompartirTodo, IntPtr.Zero, AbrirExistente, BanderaCopia | BanderaNoSeguir, IntPtr.Zero);
            if (handle == IdentificadorInvalido)
                return "";
            try
            {
                IntPtr buffer = Marshal.AllocHGlobal(16384);
                try
                {
                    uint devueltos;
                    if (!DeviceIoControl(handle, CodigoReparse, IntPtr.Zero, 0, buffer, 16384, out devueltos, IntPtr.Zero))
                        return "";
                    if (devueltos < 16)
                        return "";
                    uint etiqueta = (uint)Marshal.ReadInt32(buffer, 0);
                    if (etiqueta != 0xA0000003 && etiqueta != 0xA000000C)
                        return "";
                    int inicio = etiqueta == 0xA000000C ? 20 : 16;
                    int desplaza = (ushort)Marshal.ReadInt16(buffer, 8);
                    int largo = (ushort)Marshal.ReadInt16(buffer, 10);
                    if (largo <= 0 || largo > 2048 || inicio + desplaza + largo > devueltos)
                        return "";
                    string destino = Marshal.PtrToStringUni(SumarPuntero(buffer, inicio + desplaza), largo / 2);
                    if (string.IsNullOrEmpty(destino))
                        return "";
                    if (destino.StartsWith(@"\??\"))
                        destino = destino.Substring(4);
                    else if (destino.StartsWith(@"\\?\"))
                        destino = destino.Substring(4);
                    if (etiqueta == 0xA000000C)
                    {
                        uint banderas = (uint)Marshal.ReadInt32(buffer, 16);
                        if ((banderas & 1) != 0)
                        {
                            string padre = Path.GetDirectoryName(ruta);
                            if (string.IsNullOrEmpty(padre))
                                return "";
                            destino = Path.GetFullPath(Path.Combine(padre, destino));
                        }
                    }
                    return destino;
                }
                finally
                {
                    Marshal.FreeHGlobal(buffer);
                }
            }
            finally
            {
                CloseHandle(handle);
            }
        }

        static string LeerValorRegistro(IntPtr clave, string nombre)
        {
            int tipo;
            int tamano = 0;
            int codigo = RegQueryValueEx(clave, nombre, IntPtr.Zero, out tipo, null, ref tamano);
            if (codigo != 0 && codigo != 234)
                return "";
            if (tamano <= 0 || tamano > 4096)
                return "";
            byte[] datos = new byte[tamano];
            codigo = RegQueryValueEx(clave, nombre, IntPtr.Zero, out tipo, datos, ref tamano);
            if (codigo != 0 || (tipo != 1 && tipo != 2))
                return "";
            string texto = Encoding.Unicode.GetString(datos);
            int corte = texto.IndexOf('\0');
            if (corte >= 0)
                texto = texto.Substring(0, corte);
            return texto.Trim();
        }

        public static string LeerCarpetasShell(string rutaHive, string rutaTemporal)
        {
            if (!RutaDeHivePermitida(rutaHive))
                return "";
            if (string.IsNullOrEmpty(rutaTemporal))
                return "";
            string temporalCompleta;
            try { temporalCompleta = Path.GetFullPath(rutaTemporal); }
            catch { return ""; }
            if (!temporalCompleta.StartsWith(@"C:\ProgramData\MigracionPerfiles\Temporal\", StringComparison.OrdinalIgnoreCase))
                return "";
            try
            {
                if ((File.GetAttributes(Path.GetDirectoryName(temporalCompleta)) & FileAttributes.ReparsePoint) != 0)
                    return "";
            }
            catch { return ""; }
            HabilitarPrivilegio("SeBackupPrivilege");
            HabilitarPrivilegio("SeRestorePrivilege");
            IntPtr origen = CreateFileW(RutaParaAbrir(rutaHive), LecturaGenerica, CompartirTodo, IntPtr.Zero, AbrirExistente, BanderaCopia, IntPtr.Zero);
            if (origen == IdentificadorInvalido)
                return "";
            try
            {
                SafeFileHandle seguro = new SafeFileHandle(origen, true);
                origen = IntPtr.Zero;
                using (FileStream entrada = new FileStream(seguro, FileAccess.Read, 1048576, false))
                using (FileStream salida = new FileStream(temporalCompleta, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                {
                    byte[] bloque = new byte[1048576];
                    int leidos;
                    while ((leidos = entrada.Read(bloque, 0, bloque.Length)) > 0)
                        salida.Write(bloque, 0, leidos);
                }
            }
            finally
            {
                if (origen != IntPtr.Zero)
                    CloseHandle(origen);
            }
            string montaje = "MPR" + Guid.NewGuid().ToString("N").Substring(0, 12);
            int cargado = RegLoadKey(HkeyUsers, montaje, temporalCompleta);
            if (cargado != 0)
                return "";
            try
            {
                string[] nombres = new string[] { "Desktop", "Personal", "My Pictures", "My Music", "My Video", "{374DE290-123F-4565-9164-39C4925E467B}" };
                string[] logicos = new string[] { "Desktop", "Documents", "Pictures", "Music", "Videos", "Downloads" };
                StringBuilder resultado = new StringBuilder();
                string[] subclaves = new string[] {
                    montaje + @"\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders",
                    montaje + @"\Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Folders"
                };
                for (int i = 0; i < nombres.Length; i++)
                {
                    string valor = "";
                    for (int s = 0; s < subclaves.Length && string.IsNullOrEmpty(valor); s++)
                    {
                        IntPtr clave;
                        if (RegOpenKeyEx(HkeyUsers, subclaves[s], 0, ClaveLectura, out clave) != 0)
                            continue;
                        try { valor = LeerValorRegistro(clave, nombres[i]); }
                        finally { RegCloseKey(clave); }
                    }
                    if (!string.IsNullOrEmpty(valor))
                        resultado.Append(logicos[i]).Append('|').Append(valor.Replace("|", "")).Append('\n');
                }
                return resultado.ToString();
            }
            finally
            {
                RegUnLoadKey(HkeyUsers, montaje);
            }
        }

        public static string ObtenerUnion()
        {
            IntPtr buffer = IntPtr.Zero;
            int estado = 0;
            int codigo = NetGetJoinInformation(null, out buffer, out estado);
            string nombre = "";
            try
            {
                if (codigo == 0 && buffer != IntPtr.Zero)
                    nombre = Marshal.PtrToStringUni(buffer);
            }
            finally
            {
                if (buffer != IntPtr.Zero)
                    NetApiBufferFree(buffer);
            }
            if (codigo != 0)
                return "0|";
            return estado.ToString() + "|" + nombre;
        }
    }
}
'@

function Get-MensajeInicioNativo {
    param($ErrorRegistro)
    $ex = $ErrorRegistro.Exception
    if (-not $ex) { return 'No se pudo abrir el programa en este Windows.' }
    $texto = $ex.Message
    $interno = $ex.InnerException
    while ($interno) {
        if (-not [string]::IsNullOrEmpty($interno.Message)) { $texto = $interno.Message }
        $interno = $interno.InnerException
    }
    return ('No se pudo abrir el programa en este Windows. ' + $texto)
}

function Initialize-Nativo {
    if ($script:TipoNativo) { return }
    try {
        Add-Type -TypeDefinition $script:CodigoNativo -ErrorAction Stop
    } catch {
        $mensaje = $_.Exception.Message
        if ($mensaje -notmatch 'already exists|ya existe') { throw (Get-MensajeInicioNativo -ErrorRegistro $_) }
    }
    try {
        foreach ($ensamblado in [AppDomain]::CurrentDomain.GetAssemblies()) {
            $tipo = $ensamblado.GetType('MigracionPerfiles.Nativo', $false)
            if ($tipo) {
                $script:TipoNativo = $tipo
                break
            }
        }
    } catch {
        throw (Get-MensajeInicioNativo -ErrorRegistro $_)
    }
    if (-not $script:TipoNativo) {
        throw 'No se pudo preparar el acceso local a Windows.'
    }
}

function Get-MetodoNativo {
    param([string]$Nombre)
    Initialize-Nativo
    $metodo = $script:TipoNativo.GetMethod($Nombre)
    if (-not $metodo) { throw 'No se encontró una función necesaria de Windows.' }
    return $metodo
}

function Split-ResultadoNativo {
    param([string]$Texto)
    $pos = $Texto.IndexOf('|')
    if ($pos -lt 1) { throw 'Windows devolvió una respuesta incompleta.' }
    return @{
        Codigo = [int]$Texto.Substring(0, $pos)
        Texto  = $Texto.Substring($pos + 1)
    }
}

function Invoke-CrearPerfilWindows {
    param(
        [string]$Sid,
        [string]$Usuario
    )
    $metodo = Get-MetodoNativo -Nombre 'CrearPerfil'
    $parametros = New-Object object[] 2
    $parametros[0] = $Sid
    $parametros[1] = $Usuario
    $texto = [string]$metodo.Invoke($null, $parametros)
    return Split-ResultadoNativo -Texto $texto
}

function Invoke-EnlaceDuro {
    param(
        [string]$Nuevo,
        [string]$Existente
    )
    try {
        $metodo = Get-MetodoNativo -Nombre 'CrearEnlaceDuro'
        $parametros = New-Object object[] 2
        $parametros[0] = $Nuevo
        $parametros[1] = $Existente
        return [bool]$metodo.Invoke($null, $parametros)
    } catch {
        return $false
    }
}

function Invoke-AsegurarHiveUsuario {
    param(
        [string]$RutaHive,
        [string]$Sid
    )
    if (-not (Test-SidDeUsuario -Sid $Sid)) { throw 'La cuenta no es válida.' }
    $metodo = Get-MetodoNativo -Nombre 'AsegurarHive'
    $parametros = New-Object object[] 2
    $parametros[0] = $RutaHive
    $parametros[1] = $Sid
    $texto = [string]$metodo.Invoke($null, $parametros)
    $resultado = Split-ResultadoNativo -Texto $texto
    if ($resultado.Codigo -eq 0) { return }
    if ($resultado.Codigo -eq 1314 -or $resultado.Codigo -eq 1300) {
        throw 'Hace falta abrir el programa como administrador para dar acceso al perfil.'
    }
    if ($resultado.Codigo -eq 32 -or $resultado.Codigo -eq 33) {
        throw 'La persona tiene el perfil abierto. Cierra esa sesión y vuelve a ejecutar.'
    }
    throw 'No se pudo dar a la persona permiso para iniciar sesión.'
}

function Open-LecturaArchivo {
    param([string]$Ruta)
    $metodo = Get-MetodoNativo -Nombre 'AbrirLectura'
    $parametros = New-Object object[] 1
    $parametros[0] = $Ruta
    return $metodo.Invoke($null, $parametros)
}

function Get-ListadoDirectorio {
    param([string]$Ruta)
    $metodo = Get-MetodoNativo -Nombre 'ListarDirectorio'
    $parametros = New-Object object[] 1
    $parametros[0] = $Ruta
    return [string]$metodo.Invoke($null, $parametros)
}

function Get-EtiquetaReparse {
    param([string]$Ruta)
    try {
        $metodo = Get-MetodoNativo -Nombre 'EtiquetaReparse'
        $parametros = New-Object object[] 1
        $parametros[0] = $Ruta
        return [int]$metodo.Invoke($null, $parametros)
    } catch {
        return 0
    }
}

function Get-DestinoDeUnion {
    param([string]$Ruta)
    try {
        $metodo = Get-MetodoNativo -Nombre 'DestinoDeUnion'
        $parametros = New-Object object[] 1
        $parametros[0] = $Ruta
        return [string]$metodo.Invoke($null, $parametros)
    } catch {
        return ''
    }
}

function Get-CarpetasShellDeHive {
    param(
        [string]$RutaHive,
        [string]$RutaTemporal
    )
    try {
        $metodo = Get-MetodoNativo -Nombre 'LeerCarpetasShell'
        $parametros = New-Object object[] 2
        $parametros[0] = $RutaHive
        $parametros[1] = $RutaTemporal
        return [string]$metodo.Invoke($null, $parametros)
    } catch {
        return ''
    }
}

function Get-UnionDelEquipo {
    $metodo = Get-MetodoNativo -Nombre 'ObtenerUnion'
    $parametros = New-Object object[] 0
    $texto = [string]$metodo.Invoke($null, $parametros)
    $partes = Split-ResultadoNativo -Texto $texto
    $estado = [int]$partes.Codigo
    $esDominio = ($estado -eq 3)
    return @{
        Estado    = $estado
        EsDominio = $esDominio
        Nombre    = [string]$partes.Texto
    }
}

Initialize-Nativo
