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
    public delegate void MarcaLectura(long leidos);

    public static class Nativo
    {
        [DllImport("userenv.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern int CreateProfile(
            string pszUserSid,
            string pszUserName,
            IntPtr pszProfilePath,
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
            HabilitarPrivilegio("SeRestorePrivilege");
            HabilitarPrivilegio("SeBackupPrivilege");
            const int caracteres = 260;
            IntPtr buffer = Marshal.AllocHGlobal(caracteres * 2);
            try
            {
                for (int i = 0; i < caracteres * 2; i++)
                    Marshal.WriteByte(buffer, i, 0);
                int hr = CreateProfile(sid, usuario, buffer, (uint)caracteres);
                string ruta = Marshal.PtrToStringUni(buffer);
                if (ruta == null)
                    ruta = "";
                return hr.ToString() + "|" + ruta;
            }
            finally
            {
                Marshal.FreeHGlobal(buffer);
            }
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
        static extern bool LookupPrivilegeValue(string system, string name, IntPtr luid);

        [DllImport("advapi32.dll", SetLastError = true)]
        static extern bool AdjustTokenPrivileges(IntPtr token, bool disableAll, ref TokenPrivilegio nuevo, int longitud, IntPtr anterior, IntPtr devuelta);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegLoadKey(IntPtr hKey, string subKey, string file);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegUnLoadKey(IntPtr hKey, string subKey);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegOpenKeyEx(IntPtr hKey, string subKey, uint options, int sam, out IntPtr result);

        [DllImport("advapi32.dll")]
        static extern int RegCloseKey(IntPtr hKey);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegCreateKeyEx(IntPtr hKey, string subKey, int reserved, string className, int options, int sam, IntPtr security, out IntPtr result, out int disposition);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegSetValueEx(IntPtr hKey, string valueName, int reserved, int type, byte[] data, int cbData);

        [DllImport("advapi32.dll")]
        static extern int RegFlushKey(IntPtr hKey);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
        static extern int RegEnumKeyEx(IntPtr hKey, uint index, StringBuilder name, ref int cchName, IntPtr reserved, IntPtr lpClass, IntPtr cchClass, IntPtr lastWrite);

        [DllImport("advapi32.dll")]
        static extern int RegSetKeySecurity(IntPtr hKey, int securityInformation, IntPtr descriptor);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern bool ConvertStringSecurityDescriptorToSecurityDescriptor(string sddl, uint revision, out IntPtr descriptor, out uint size);

        [StructLayout(LayoutKind.Sequential, Pack = 1)]
        struct TokenPrivilegio
        {
            public int Count;
            public int LuidLow;
            public int LuidHigh;
            public int Attr;
        }

        static bool HabilitarPrivilegio(string nombre)
        {
            IntPtr token;
            if (!OpenProcessToken(GetCurrentProcess(), TokenAdjust | TokenQuery, out token))
                return false;
            IntPtr luid = IntPtr.Zero;
            try
            {
                luid = Marshal.AllocHGlobal(8);
                Marshal.WriteInt32(luid, 0, 0);
                Marshal.WriteInt32(luid, 4, 0);
                if (!LookupPrivilegeValue(null, nombre, luid))
                    return false;
                TokenPrivilegio privilegio = new TokenPrivilegio();
                privilegio.Count = 1;
                privilegio.LuidLow = Marshal.ReadInt32(luid, 0);
                privilegio.LuidHigh = Marshal.ReadInt32(luid, 4);
                privilegio.Attr = (int)PrivilegeEnabled;
                if (!AdjustTokenPrivileges(token, false, ref privilegio, 0, IntPtr.Zero, IntPtr.Zero))
                    return false;
                return Marshal.GetLastWin32Error() == 0;
            }
            finally
            {
                if (luid != IntPtr.Zero) Marshal.FreeHGlobal(luid);
                CloseHandle(token);
            }
        }

        public static void PrepararPrivilegiosDeCopia()
        {
            HabilitarPrivilegio("SeBackupPrivilege");
            HabilitarPrivilegio("SeRestorePrivilege");
            HabilitarPrivilegio("SeTakeOwnershipPrivilege");
        }

        static bool EsReparse(string ruta)
        {
            uint atributos = GetFileAttributesW(ruta);
            if (atributos == 0xFFFFFFFF)
                return false;
            return (atributos & 0x400) != 0;
        }

        static bool EsDirectorio(string ruta)
        {
            uint atributos = GetFileAttributesW(ruta);
            if (atributos == 0xFFFFFFFF)
                return false;
            return (atributos & 0x10) != 0;
        }

        static string SidActual()
        {
            return System.Security.Principal.WindowsIdentity.GetCurrent().User.Value;
        }

        static uint PonerSeguridad(string ruta, string sidDueno, string sddl)
        {
            IntPtr sid = IntPtr.Zero;
            IntPtr descriptor = IntPtr.Zero;
            try
            {
                if (!ConvertStringSidToSid(sidDueno, out sid))
                    return (uint)Marshal.GetLastWin32Error();
                uint tamano;
                if (!ConvertStringSecurityDescriptorToSecurityDescriptor(sddl, 1, out descriptor, out tamano))
                    return (uint)Marshal.GetLastWin32Error();
                bool presente;
                bool porDefecto;
                IntPtr dacl;
                if (!GetSecurityDescriptorDacl(descriptor, out presente, out dacl, out porDefecto) || !presente)
                    return 87;
                PrepararPrivilegiosDeCopia();
                string nombre = ruta;
                uint codigoDacl = SetNamedSecurityInfo(nombre, 1, 0x80000004, IntPtr.Zero, IntPtr.Zero, dacl, IntPtr.Zero);
                if (codigoDacl != 0)
                    codigoDacl = SetNamedSecurityInfo(nombre, 1, 0x4, IntPtr.Zero, IntPtr.Zero, dacl, IntPtr.Zero);
                if (codigoDacl != 0)
                {
                    IntPtr sidAdmin = IntPtr.Zero;
                    try
                    {
                        if (ConvertStringSidToSid("S-1-5-32-544", out sidAdmin))
                            SetNamedSecurityInfo(nombre, 1, 0x1, sidAdmin, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero);
                    }
                    finally
                    {
                        if (sidAdmin != IntPtr.Zero)
                            LocalFree(sidAdmin);
                    }
                    codigoDacl = SetNamedSecurityInfo(nombre, 1, 0x80000004, IntPtr.Zero, IntPtr.Zero, dacl, IntPtr.Zero);
                    if (codigoDacl != 0)
                        codigoDacl = SetNamedSecurityInfo(nombre, 1, 0x4, IntPtr.Zero, IntPtr.Zero, dacl, IntPtr.Zero);
                }
                if (codigoDacl == 0)
                    SetNamedSecurityInfo(nombre, 1, 0x1, sid, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero);
                return codigoDacl;
            }
            finally
            {
                if (sid != IntPtr.Zero)
                    LocalFree(sid);
                if (descriptor != IntPtr.Zero)
                    LocalFree(descriptor);
            }
        }

        static string MascaraDeRuta(string ruta)
        {
            if (EsDirectorio(ruta))
                return "OICI";
            return "";
        }

        public static int DarAccesoAdministrador(string ruta)
        {
            if (string.IsNullOrEmpty(ruta))
                return 87;
            if (EsReparse(ruta))
                return 0;
            string propio = SidActual();
            string marcas = MascaraDeRuta(ruta);
            string sddl = "D:P(A;" + marcas + ";FA;;;BA)(A;" + marcas + ";FA;;;SY)(A;" + marcas + ";FA;;;" + propio + ")";
            uint codigo = PonerSeguridad(ruta, "S-1-5-32-544", sddl);
            if (codigo != 0)
                codigo = PonerSeguridad(ruta, propio, sddl);
            return (int)codigo;
        }

        public static int DarAccesoUsuario(string ruta, string sid)
        {
            if (string.IsNullOrEmpty(ruta) || string.IsNullOrEmpty(sid))
                return 87;
            if (!Regex.IsMatch(sid, @"^S-1-5-\d+(-\d+)+$"))
                return 87;
            if (EsReparse(ruta))
                return 0;
            string marcas = MascaraDeRuta(ruta);
            string sddl = "D:P(A;" + marcas + ";FA;;;" + sid + ")(A;" + marcas + ";FA;;;BA)(A;" + marcas + ";FA;;;SY)";
            uint codigo = PonerSeguridad(ruta, sid, sddl);
            if (codigo != 0)
                codigo = PonerSeguridad(ruta, SidActual(), sddl);
            return (int)codigo;
        }

        public static int DarLecturaConservandoDueno(string ruta, string sidDueno)
        {
            if (string.IsNullOrEmpty(ruta) || string.IsNullOrEmpty(sidDueno))
                return 87;
            if (!Regex.IsMatch(sidDueno, @"^S-1-5-\d+(-\d+)+$"))
                return 87;
            if (EsReparse(ruta))
                return 0;
            string propio = SidActual();
            string marcas = MascaraDeRuta(ruta);
            string sddl = "D:P(A;" + marcas + ";FA;;;" + sidDueno + ")(A;" + marcas + ";FA;;;BA)(A;" + marcas + ";FA;;;SY)(A;" + marcas + ";FA;;;" + propio + ")";
            uint codigo = PonerSeguridad(ruta, sidDueno, sddl);
            if (codigo != 0)
            {
                codigo = PonerSeguridad(ruta, "S-1-5-32-544", sddl);
                if (codigo == 0)
                    PonerSeguridad(ruta, sidDueno, sddl);
            }
            return (int)codigo;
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
        static extern uint GetFileAttributesW(string nombre);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern IntPtr CreateFileW(string nombre, uint acceso, uint compartir, IntPtr seguridad, uint disposicion, uint banderas, IntPtr plantilla);

        [DllImport("kernel32.dll", SetLastError = true)]
        static extern bool ReadFile(IntPtr archivo, byte[] buffer, uint cantidad, out uint leidos, IntPtr superpuesto);

        [DllImport("kernel32.dll", SetLastError = true)]
        static extern bool GetFileSizeEx(IntPtr archivo, out long tamano);

        [DllImport("kernel32.dll", SetLastError = true)]
        static extern bool WriteFile(IntPtr archivo, byte[] buffer, uint cantidad, out uint escritos, IntPtr superpuesto);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern bool ConvertStringSidToSid(string texto, out IntPtr sid);

        [DllImport("advapi32.dll", SetLastError = true)]
        static extern bool GetSecurityDescriptorDacl(IntPtr descriptor, out bool presente, out IntPtr dacl, out bool porDefecto);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern uint SetNamedSecurityInfo(string nombre, int tipo, uint info, IntPtr dueno, IntPtr grupo, IntPtr dacl, IntPtr sacl);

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
        const uint LecturaDeCopia = 0x00120089;
        const uint CompartirTodo = 7;
        const uint AbrirExistente = 3;
        const uint BanderaCopia = 0x02000000;
        const uint BanderaSecuencial = 0x08000000;
        const uint BanderaNoSeguir = 0x00200000;
        const uint CodigoReparse = 0x000900A8;
        const int ClaveLectura = 0x20019;

        static bool LecturaYaCompleta(IntPtr archivo, long llevados)
        {
            long tamano;
            if (archivo == IntPtr.Zero || archivo == IdentificadorInvalido || llevados <= 0)
                return false;
            if (!GetFileSizeEx(archivo, out tamano))
                return false;
            return llevados >= tamano;
        }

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

        sealed class FlujoDeLectura : Stream
        {
            SafeFileHandle mango;
            bool cerrado;
            long llevados;

            public FlujoDeLectura(SafeFileHandle mango)
            {
                this.mango = mango;
            }

            public override bool CanRead { get { return true; } }
            public override bool CanSeek { get { return false; } }
            public override bool CanWrite { get { return false; } }
            public override long Length { get { throw new NotSupportedException(); } }
            public override long Position
            {
                get { throw new NotSupportedException(); }
                set { throw new NotSupportedException(); }
            }
            public override void Flush() { }
            public override long Seek(long offset, SeekOrigin origin) { throw new NotSupportedException(); }
            public override void SetLength(long value) { throw new NotSupportedException(); }
            public override void Write(byte[] buffer, int offset, int count) { throw new NotSupportedException(); }

            public override int Read(byte[] buffer, int offset, int count)
            {
                if (mango == null || mango.IsInvalid || mango.IsClosed)
                    throw new IOException("No se pudo leer el archivo.");
                uint leidos = 0;
                bool ok;
                if (offset == 0)
                    ok = ReadFile(mango.DangerousGetHandle(), buffer, (uint)count, out leidos, IntPtr.Zero);
                else
                {
                    byte[] temporal = new byte[count];
                    ok = ReadFile(mango.DangerousGetHandle(), temporal, (uint)count, out leidos, IntPtr.Zero);
                    if (ok && leidos > 0)
                        Buffer.BlockCopy(temporal, 0, buffer, offset, (int)leidos);
                }
                if (!ok)
                {
                    int fallo = Marshal.GetLastWin32Error();
                    if (fallo == 38 || fallo == 109)
                        return 0;
                    if ((fallo == 5 || fallo == 0) && LecturaYaCompleta(mango.DangerousGetHandle(), llevados))
                        return 0;
                    if (fallo == 0)
                        fallo = 5;
                    throw new IOException("No se pudo leer el archivo.", new System.ComponentModel.Win32Exception(fallo));
                }
                llevados += leidos;
                return (int)leidos;
            }

            protected override void Dispose(bool disposing)
            {
                if (!cerrado)
                {
                    cerrado = true;
                    if (mango != null)
                        mango.Dispose();
                }
                base.Dispose(disposing);
            }
        }

        static Stream AbrirMango(IntPtr handle)
        {
            return new FlujoDeLectura(new SafeFileHandle(handle, true));
        }

        public static Stream AbrirLectura(string ruta)
        {
            PrepararPrivilegiosDeCopia();
            string normal = RutaParaAbrir(ruta);
            string larga = normal;
            if (!string.IsNullOrEmpty(ruta) && !ruta.StartsWith(@"\\") && !normal.StartsWith(@"\\?\"))
                larga = @"\\?\" + ruta;
            string[] listas = new string[] { normal, larga };
            uint[] accesos = new uint[] { LecturaGenerica, LecturaDeCopia, 0x00100089, LecturaGenerica };
            uint[] banderas = new uint[] { BanderaSecuencial, BanderaCopia | BanderaSecuencial, BanderaCopia | BanderaSecuencial, BanderaCopia | BanderaSecuencial };
            int error = 5;
            for (int lista = 0; lista < listas.Length; lista++)
            {
                if (lista == 1 && listas[1] == listas[0])
                    break;
                for (int i = 0; i < accesos.Length; i++)
                {
                    if (lista == 1 && i == 0)
                        continue;
                    PrepararPrivilegiosDeCopia();
                    IntPtr handle = CreateFileW(listas[lista], accesos[i], CompartirTodo, IntPtr.Zero, AbrirExistente, banderas[i], IntPtr.Zero);
                    if (handle == IdentificadorInvalido)
                    {
                        error = Marshal.GetLastWin32Error();
                        if ((error == 2 || error == 3) && lista == 0 && i == 0 && listas[1] == listas[0])
                            goto fin;
                        continue;
                    }
                    return AbrirMango(handle);
                }
            }
        fin:
            throw new IOException("No se pudo leer el archivo.", new System.ComponentModel.Win32Exception(error));
        }

        static int Volcar(IntPtr origen, string destino)
        {
            string salidaRuta = destino;
            if (!string.IsNullOrEmpty(destino) && !destino.StartsWith(@"\\?\") && destino.Length >= 240)
                salidaRuta = @"\\?\" + destino;
            IntPtr salida = CreateFileW(salidaRuta, 0x40000000, 0, IntPtr.Zero, 2, 0x80 | BanderaSecuencial, IntPtr.Zero);
            if (salida == IdentificadorInvalido)
                return Marshal.GetLastWin32Error();
            try
            {
                byte[] buffer = new byte[1048576];
                long acumulado = 0;
                while (true)
                {
                    if (PedirDetener)
                        return 1223;
                    uint leidos;
                    if (!ReadFile(origen, buffer, (uint)buffer.Length, out leidos, IntPtr.Zero))
                    {
                        int fallo = Marshal.GetLastWin32Error();
                        if (fallo == 38 || fallo == 109)
                            break;
                        if ((fallo == 5 || fallo == 0) && LecturaYaCompleta(origen, acumulado))
                            break;
                        return fallo == 0 ? 5 : fallo;
                    }
                    if (leidos == 0)
                        break;
                    uint escritos;
                    if (!WriteFile(salida, buffer, leidos, out escritos, IntPtr.Zero) || escritos != leidos)
                    {
                        int fallo = Marshal.GetLastWin32Error();
                        return fallo == 0 ? 5 : fallo;
                    }
                    acumulado += leidos;
                    AvisarMarca(acumulado);
                    if (PedirDetener)
                        return 1223;
                }
                AvisarMarca(acumulado);
                return 0;
            }
            finally
            {
                CloseHandle(salida);
            }
        }

        static int AbrirYVolcar(string origen, string destino)
        {
            PrepararPrivilegiosDeCopia();
            string normal = RutaParaAbrir(origen);
            string larga = normal;
            if (!string.IsNullOrEmpty(origen) && !origen.StartsWith(@"\\") && !normal.StartsWith(@"\\?\"))
                larga = @"\\?\" + origen;
            string[] listas = new string[] { normal, larga };
            uint[] accesos = new uint[] { LecturaGenerica, LecturaDeCopia, 0x00100089, 0x00100081, LecturaGenerica };
            uint[] banderas = new uint[] { BanderaSecuencial, BanderaCopia | BanderaSecuencial, BanderaCopia | BanderaSecuencial, BanderaCopia | BanderaSecuencial, BanderaCopia | BanderaSecuencial };
            int error = 5;
            for (int lista = 0; lista < listas.Length; lista++)
            {
                if (lista == 1 && listas[1] == listas[0])
                    break;
                for (int i = 0; i < accesos.Length; i++)
                {
                    if (lista == 1 && i == 0)
                        continue;
                    IntPtr handle = CreateFileW(listas[lista], accesos[i], CompartirTodo, IntPtr.Zero, AbrirExistente, banderas[i], IntPtr.Zero);
                    if (handle == IdentificadorInvalido)
                    {
                        error = Marshal.GetLastWin32Error();
                        continue;
                    }
                    int codigo = Volcar(handle, destino);
                    CloseHandle(handle);
                    if (codigo == 0)
                        return 0;
                    error = codigo;
                    try
                    {
                        if (File.Exists(destino))
                            File.Delete(destino);
                    }
                    catch { }
                }
            }
            return error;
        }

        public static int CopiarContenido(string origen, string destino, string sidDueno)
        {
            if (string.IsNullOrEmpty(origen) || string.IsNullOrEmpty(destino))
                return 87;
            int error = AbrirYVolcar(origen, destino);
            if (error == 0)
                return 0;
            if (error != 5)
                return error;
            if (!string.IsNullOrEmpty(sidDueno) && Regex.IsMatch(sidDueno, @"^S-1-5-\d+(-\d+)+$"))
                DarLecturaConservandoDueno(origen, sidDueno);
            else
                DarAccesoAdministrador(origen);
            try
            {
                if (File.Exists(destino))
                    File.Delete(destino);
            }
            catch { }
            return AbrirYVolcar(origen, destino);
        }

        public static bool PrivilegioDeCopiaActivo()
        {
            return HabilitarPrivilegio("SeBackupPrivilege");
        }

        public static MarcaLectura Marca;
        public static long EsperadoMarca;
        public static bool PedirDetener;
        public static int Atenciones;

        public static void FijarMarca(MarcaLectura marca, long esperado)
        {
            Marca = marca;
            EsperadoMarca = esperado;
            PedirDetener = false;
        }

        public static void MarcarDetencion()
        {
            PedirDetener = true;
        }

        static void AvisarMarca(long leidos)
        {
            if (Marca == null)
                return;
            try { Marca(leidos); } catch { }
        }

        static void AtenderVentana()
        {
            Atenciones++;
            try
            {
                System.Reflection.Assembly[] cargados = AppDomain.CurrentDomain.GetAssemblies();
                for (int i = 0; i < cargados.Length; i++)
                {
                    Type tipo = cargados[i].GetType("System.Windows.Forms.Application", false);
                    if (tipo == null)
                        continue;
                    System.Reflection.MethodInfo metodo = tipo.GetMethod("DoEvents", System.Reflection.BindingFlags.Public | System.Reflection.BindingFlags.Static);
                    if (metodo != null)
                        metodo.Invoke(null, null);
                    return;
                }
            }
            catch { }
        }

        public static string ListarDirectorio(string ruta)
        {
            if (string.IsNullOrEmpty(ruta))
                return "ERR";
            PrepararPrivilegiosDeCopia();
            string normal = RutaParaAbrir(ruta);
            string larga = normal;
            if (!string.IsNullOrEmpty(ruta) && !ruta.StartsWith(@"\\") && !normal.StartsWith(@"\\?\"))
                larga = @"\\?\" + ruta;
            uint[] accesosDir = new uint[] { 0x00100081, 0x00100001, LecturaDeCopia, LecturaGenerica };
            IntPtr handle = IdentificadorInvalido;
            for (int lista = 0; lista < 2 && handle == IdentificadorInvalido; lista++)
            {
                string candidato = lista == 0 ? normal : larga;
                if (lista == 1 && candidato == normal)
                    break;
                for (int i = 0; i < accesosDir.Length; i++)
                {
                    handle = CreateFileW(candidato, accesosDir[i], CompartirTodo, IntPtr.Zero, AbrirExistente, BanderaCopia, IntPtr.Zero);
                    if (handle != IdentificadorInvalido)
                        break;
                    handle = IdentificadorInvalido;
                }
            }
            if (handle == IdentificadorInvalido)
                return "ERR";
            try
            {
                List<string> lista = new List<string>();
                IntPtr buffer = Marshal.AllocHGlobal(262144);
                int contados = 0;
                try
                {
                    int reinicio = 1;
                    while (true)
                    {
                        if (PedirDetener)
                            break;
                        if (contados > 0)
                            AtenderVentana();
                        if (PedirDetener)
                            break;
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
                            {
                                lista.Add(atributos.ToString() + "\t" + tamano.ToString() + "\t" + nombre);
                                contados++;
                                if ((contados % 80) == 0)
                                {
                                    AtenderVentana();
                                    if (PedirDetener)
                                        break;
                                }
                            }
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
                StringBuilder unido = new StringBuilder();
                unido.Append("OK");
                for (int n = 0; n < lista.Count; n++)
                {
                    unido.Append('\n');
                    unido.Append(lista[n]);
                    if ((n % 400) == 0)
                    {
                        AtenderVentana();
                        if (PedirDetener)
                            break;
                    }
                }
                return unido.ToString();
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

        static bool RutaUncValida(string ruta)
        {
            if (string.IsNullOrEmpty(ruta) || ruta.Length < 5 || ruta.Length > 260)
                return false;
            if (!ruta.StartsWith(@"\\"))
                return false;
            if (ruta.IndexOf('/') >= 0 || ruta.IndexOf('|') >= 0 || ruta.IndexOf('\n') >= 0 || ruta.IndexOf('\r') >= 0)
                return false;
            if (ruta.IndexOf('"') >= 0 || ruta.IndexOf('\'') >= 0 || ruta.IndexOf(';') >= 0)
                return false;
            string resto = ruta.Substring(2);
            int corte = resto.IndexOf('\\');
            if (corte < 1 || corte >= resto.Length - 1)
                return false;
            if (resto.IndexOf("..") >= 0)
                return false;
            return true;
        }

        static string UsuarioDeConexion(string usuario)
        {
            if (string.IsNullOrEmpty(usuario))
                return "";
            if (usuario.Length > 128)
                return "";
            foreach (char ch in usuario)
            {
                if (char.IsLetterOrDigit(ch) || ch == '\\' || ch == '.' || ch == '-' || ch == '_' || ch == ' ')
                    continue;
                return "";
            }
            return usuario.Trim();
        }

        static bool LeerEnteroRegistro(IntPtr clave, string nombre, out int valor)
        {
            valor = 0;
            int tipo;
            int tamano = 4;
            byte[] datos = new byte[4];
            int codigo = RegQueryValueEx(clave, nombre, IntPtr.Zero, out tipo, datos, ref tamano);
            if (codigo != 0 || tipo != 4 || tamano < 4)
                return false;
            valor = BitConverter.ToInt32(datos, 0);
            return true;
        }

        static void AgregarConexiones(StringBuilder resultado, string montaje)
        {
            IntPtr red;
            if (RegOpenKeyEx(HkeyUsers, montaje + @"\Network", 0, ClaveLectura, out red) == 0)
            {
                try
                {
                    uint indice = 0;
                    int anotadas = 0;
                    while (anotadas < 32)
                    {
                        StringBuilder nombre = new StringBuilder(64);
                        int cch = nombre.Capacity;
                        if (RegEnumKeyEx(red, indice, nombre, ref cch, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero) != 0)
                            break;
                        indice++;
                        string letra = nombre.ToString().Trim().TrimEnd('\0');
                        if (letra.Length != 1)
                            continue;
                        char marca = char.ToUpperInvariant(letra[0]);
                        if (marca < 'A' || marca > 'Z')
                            continue;
                        IntPtr unidad;
                        if (RegOpenKeyEx(red, letra, 0, ClaveLectura, out unidad) != 0)
                            continue;
                        try
                        {
                            int tipo = 1;
                            int leido;
                            if (LeerEnteroRegistro(unidad, "ConnectionType", out leido))
                                tipo = leido;
                            if (tipo != 1)
                                continue;
                            string ruta = LeerValorRegistro(unidad, "RemotePath");
                            if (!RutaUncValida(ruta))
                                continue;
                            string cuenta = UsuarioDeConexion(LeerValorRegistro(unidad, "UserName"));
                            resultado.Append('U').Append('|').Append(marca).Append('|').Append(ruta).Append('|').Append(cuenta).Append('\n');
                            anotadas++;
                        }
                        finally { RegCloseKey(unidad); }
                    }
                }
                finally { RegCloseKey(red); }
            }
        }

        static bool SidDeUsuarioValido(string sid)
        {
            return !string.IsNullOrEmpty(sid) && Regex.IsMatch(sid, @"^S-1-5-21(-\d+){4,12}$");
        }

        public static string LeerConexionesVivas(string sid)
        {
            if (!SidDeUsuarioValido(sid))
                return "";
            IntPtr usuario;
            if (RegOpenKeyEx(HkeyUsers, sid, 0, ClaveLectura, out usuario) != 0)
                return "";
            RegCloseKey(usuario);
            StringBuilder resultado = new StringBuilder();
            resultado.Append("V|\n");
            AgregarConexiones(resultado, sid);
            return resultado.ToString();
        }

        static int PonerTextoReg(IntPtr clave, string nombre, string valor)
        {
            if (valor == null)
                valor = "";
            byte[] datos = Encoding.Unicode.GetBytes(valor + "\0");
            return RegSetValueEx(clave, nombre, 0, 1, datos, datos.Length);
        }

        static int PonerEnteroReg(IntPtr clave, string nombre, int valor)
        {
            byte[] datos = BitConverter.GetBytes(valor);
            return RegSetValueEx(clave, nombre, 0, 4, datos, datos.Length);
        }

        static int PonerBinarioReg(IntPtr clave, string nombre, byte[] datos)
        {
            if (datos == null || datos.Length == 0)
                return -5;
            return RegSetValueEx(clave, nombre, 0, 3, datos, datos.Length);
        }

        static byte[] OpcionesDeUnidadPropia()
        {
            byte[] datos = new byte[124];
            datos[0] = 0x44;
            datos[1] = 0x65;
            datos[2] = 0x66;
            datos[3] = 0x43;
            datos[4] = 0x7C;
            datos[8] = 0x04;
            datos[10] = 0x74;
            datos[14] = 0x02;
            datos[16] = 0x03;
            datos[60] = 0x6F;
            datos[122] = 0x80;
            return datos;
        }

        public static int EscribirConexionesEnPerfil(string rutaHive, string sid, string texto)
        {
            if (!SidDeUsuarioValido(sid))
                return -87;
            if (string.IsNullOrEmpty(texto))
                return 0;
            if (texto.Length > 65536)
                return -87;
            HabilitarPrivilegio("SeRestorePrivilege");
            HabilitarPrivilegio("SeBackupPrivilege");
            bool cargado = false;
            string montaje = sid;
            IntPtr prueba;
            if (RegOpenKeyEx(HkeyUsers, sid, 0, ClaveLectura, out prueba) == 0)
            {
                RegCloseKey(prueba);
            }
            else
            {
                if (!RutaDeHivePermitida(rutaHive))
                    return -87;
                montaje = "MPC" + Guid.NewGuid().ToString("N").Substring(0, 12);
                int carga = RegLoadKey(HkeyUsers, montaje, Path.GetFullPath(rutaHive));
                if (carga != 0)
                    return -carga;
                cargado = true;
            }
            try
            {
                int hechas = 0;
                int usadas = 0;
                string[] lineas = texto.Split('\n');
                foreach (string cruda in lineas)
                {
                    if (usadas >= 96)
                        break;
                    if (cruda == null)
                        continue;
                    string linea = cruda.Trim().TrimEnd('\r');
                    if (linea.Length == 0 || linea.StartsWith("V|"))
                        continue;
                    if (linea.StartsWith("U|"))
                    {
                        string[] trozos = linea.Split(new char[] { '|' }, 4);
                        if (trozos.Length < 4)
                            continue;
                        string letra = trozos[1].ToUpperInvariant();
                        if (letra.Length != 1)
                            continue;
                        char marca = letra[0];
                        if (marca < 'A' || marca > 'Z')
                            continue;
                        string ruta = trozos[2];
                        if (!RutaUncValida(ruta))
                            continue;
                        string cuenta = trozos.Length >= 4 ? UsuarioDeConexion(trozos[3]) : "";
                        IntPtr clave;
                        int disposicion;
                        int rc = RegCreateKeyEx(HkeyUsers, montaje + @"\Network\" + letra, 0, null, 0, 0x20006, IntPtr.Zero, out clave, out disposicion);
                        if (rc != 0)
                            return -rc;
                        try
                        {
                            if (PonerTextoReg(clave, "RemotePath", ruta) != 0)
                                return -5;
                            if (PonerTextoReg(clave, "ProviderName", "Microsoft Windows Network") != 0)
                                return -5;
                            if (PonerEnteroReg(clave, "ProviderType", 131072) != 0)
                                return -5;
                            if (PonerEnteroReg(clave, "ConnectionType", 1) != 0)
                                return -5;
                            if (PonerEnteroReg(clave, "DeferFlags", 4) != 0)
                                return -5;
                            if (PonerEnteroReg(clave, "ConnectFlags", 0) != 0)
                                return -5;
                            if (cuenta.Length == 0)
                            {
                                if (PonerEnteroReg(clave, "UserName", 0) != 0)
                                    return -5;
                                if (PonerBinarioReg(clave, "UseOptions", OpcionesDeUnidadPropia()) != 0)
                                    return -5;
                            }
                            else if (PonerTextoReg(clave, "UserName", cuenta) != 0)
                            {
                                return -5;
                            }
                            RegFlushKey(clave);
                            hechas++;
                            usadas++;
                        }
                        finally { RegCloseKey(clave); }
                    }
                }
                return hechas;
            }
            finally
            {
                if (cargado)
                {
                    IntPtr raizHive;
                    if (RegOpenKeyEx(HkeyUsers, montaje, 0, 0x20006, out raizHive) == 0)
                    {
                        RegFlushKey(raizHive);
                        RegCloseKey(raizHive);
                    }
                    RegUnLoadKey(HkeyUsers, montaje);
                }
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
                    int bloques = 0;
                    while ((leidos = entrada.Read(bloque, 0, bloque.Length)) > 0)
                    {
                        salida.Write(bloque, 0, leidos);
                        bloques++;
                        if ((bloques % 2) == 0)
                        {
                            AtenderVentana();
                            if (PedirDetener)
                                return "";
                        }
                    }
                }
            }
            finally
            {
                if (origen != IntPtr.Zero)
                    CloseHandle(origen);
            }
            if (PedirDetener)
                return "";
            string[] caja = new string[1];
            System.Threading.Thread hilo = new System.Threading.Thread(delegate()
            {
                caja[0] = MontarYLeerCarpetas(temporalCompleta);
            });
            hilo.IsBackground = true;
            hilo.Start();
            while (hilo.IsAlive)
            {
                AtenderVentana();
                System.Threading.Thread.Sleep(40);
            }
            if (caja[0] == null)
                return "";
            return caja[0];
        }

        static string MontarYLeerCarpetas(string temporalCompleta)
        {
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
                AgregarConexiones(resultado, montaje);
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

        [DllImport("kernel32.dll")]
        static extern uint SetThreadExecutionState(uint esFlags);

        public static bool FijarSuspension(bool evitar)
        {
            const uint continuo = 0x80000000;
            const uint sistema = 0x00000001;
            const uint pantalla = 0x00000002;
            uint pedido = continuo;
            if (evitar)
                pedido = continuo | sistema | pantalla;
            uint anterior = SetThreadExecutionState(pedido);
            return anterior != 0;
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

function Set-EquipoSinSuspension {
    param([bool]$Activo)
    $metodo = Get-MetodoNativo -Nombre 'FijarSuspension'
    $parametros = New-Object object[] 1
    $parametros[0] = $Activo
    return [bool]$metodo.Invoke($null, $parametros)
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

function Enable-PrivilegiosDeCopia {
    $metodo = Get-MetodoNativo -Nombre 'PrepararPrivilegiosDeCopia'
    $vacio = New-Object object[] 0
    [void]$metodo.Invoke($null, $vacio)
}

function Grant-AccesoAdministrador {
    param([string]$Ruta)
    $metodo = Get-MetodoNativo -Nombre 'DarAccesoAdministrador'
    $parametros = New-Object object[] 1
    $parametros[0] = $Ruta
    return [int]$metodo.Invoke($null, $parametros)
}

function Grant-LecturaConservandoDueno {
    param(
        [string]$Ruta,
        [string]$Sid
    )
    if (-not (Test-SidDeUsuario -Sid $Sid)) { return 87 }
    $metodo = Get-MetodoNativo -Nombre 'DarLecturaConservandoDueno'
    $parametros = New-Object object[] 2
    $parametros[0] = $Ruta
    $parametros[1] = $Sid
    return [int]$metodo.Invoke($null, $parametros)
}

function Grant-AccesoUsuario {
    param(
        [string]$Ruta,
        [string]$Sid
    )
    if (-not (Test-SidDeUsuario -Sid $Sid)) { return 87 }
    $metodo = Get-MetodoNativo -Nombre 'DarAccesoUsuario'
    $parametros = New-Object object[] 2
    $parametros[0] = $Ruta
    $parametros[1] = $Sid
    return [int]$metodo.Invoke($null, $parametros)
}

function Copy-ContenidoNativo {
    param(
        [string]$Origen,
        [string]$Destino,
        [string]$Sid
    )
    $metodo = Get-MetodoNativo -Nombre 'CopiarContenido'
    $parametros = New-Object object[] 3
    $parametros[0] = $Origen
    $parametros[1] = $Destino
    $parametros[2] = $Sid
    return [int]$metodo.Invoke($null, $parametros)
}

function Set-MarcaLecturaNativa {
    param($Accion, [int64]$Esperado = 0)
    try {
        if (-not $script:TipoNativo) { Initialize-Nativo }
        if ($Accion) {
            [MigracionPerfiles.Nativo]::FijarMarca($Accion, [int64]$Esperado)
        } else {
            [MigracionPerfiles.Nativo]::FijarMarca($null, [int64]0)
        }
    } catch { }
}

function Test-PrivilegioDeCopia {
    try {
        $metodo = Get-MetodoNativo -Nombre 'PrivilegioDeCopiaActivo'
        $vacio = New-Object object[] 0
        return [bool]$metodo.Invoke($null, $vacio)
    } catch {
        return $false
    }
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

function Get-ConexionesVivas {
    param([string]$Sid)
    try {
        $metodo = Get-MetodoNativo -Nombre 'LeerConexionesVivas'
        $parametros = New-Object object[] 1
        $parametros[0] = $Sid
        return [string]$metodo.Invoke($null, $parametros)
    } catch {
        return ''
    }
}

function Set-ConexionesEnHive {
    param(
        [string]$RutaHive,
        [string]$Sid,
        [string]$Texto
    )
    $metodo = Get-MetodoNativo -Nombre 'EscribirConexionesEnPerfil'
    $parametros = New-Object object[] 3
    $parametros[0] = $RutaHive
    $parametros[1] = $Sid
    $parametros[2] = $Texto
    return [int]$metodo.Invoke($null, $parametros)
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
