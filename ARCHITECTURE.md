# Arquitectura

Versión 2.0.16. Herramienta local de Windows. La usa un administrador en el equipo antiguo y, después, en el equipo nuevo. No tiene cuentas propias, ni base de datos, ni servicio publicado en la red.

## Piezas

| Pieza | Qué hace |
|---|---|
| `Iniciar.vbs` | Abre el programa sin dejar la consola a la vista. |
| `MigracionPerfiles.ps1` | Punto de entrada. Sin parámetros abre la ventana. |
| `lib\Ventana.ps1` | La ventana: personas, ruta, disco, barras, notas e inicio. |
| `lib\Copia.ps1`, `lib\Perfiles.ps1`, `lib\Paquete.ps1` | Leen las seis carpetas, comprueban cada archivo y arman la copia. |
| `lib\Nativo.ps1` | Crea la carpeta de la persona en Usuarios con lo que Windows ya trae. |
| `lib\PrimerIngreso.ps1`, `Completar-PrimerIngreso.ps1` | Si al entrar falta algo, lo vuelven a colocar. No guardan contraseñas. |
| `lib\Inventario.ps1` y `Inventario\` | Anotan los programas. No los copian. |
| `Inventario\Comparador.ps1` | Compara el equipo retirado con el nuevo. Mientras su ventana sigue abierta, escucha solo en este equipo y solo con la clave de esa ejecución. |
| `Notas_de_version.md` | Texto que muestra **Notas de la versión**. |

## Qué viaja

De cada persona: Escritorio, Documentos, Descargas, Imágenes, Música y Vídeos. También los archivados de Notes que estén en las dos carpetas previstas, y las letras de las unidades de red. No viaja la contraseña de esas unidades.

El disco D se copia aparte, si se marca. No se copia Windows ni un acceso que apunte a otra carpeta.

## Qué no hay

Autenticación del programa, sesiones, base de datos y API pública: no aplica. El permiso lo pone Windows al ejecutar como administrador. El programa no se conecta a internet.
