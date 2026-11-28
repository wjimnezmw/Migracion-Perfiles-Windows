# Migración de perfiles

Programa para Windows que copia las carpetas de cada persona al cambiar un equipo con Windows 7 por uno con Windows 11. Lleva Escritorio, Documentos, Descargas, Imágenes, Música y Vídeos. No instala programas ni copia contraseñas. Los archivos del equipo antiguo no se borran.

La guía completa, con el recorrido en el equipo antiguo y en el nuevo, está en [Guia_de_la_herramienta.md](Guia_de_la_herramienta.md).

## Requisitos

- Windows 7 en el equipo de origen y Windows 11 en el de destino
- El equipo nuevo unido al dominio antes de preparar los perfiles
- PowerShell, el que ya trae Windows
- Ejecutar como administrador

No hace falta instalar nada ni tener internet.

## Cómo se ejecuta

1. Copia la carpeta completa del programa al equipo, o ábrela desde el disco externo.
2. Clic derecho en `Iniciar.vbs` y elige **Ejecutar como administrador**.
3. En el equipo antiguo deja marcada **Este es el equipo antiguo**, elige a las personas y la carpeta del disco externo, y pulsa **Copiar carpetas**.
4. En el equipo nuevo marca **Este es el equipo nuevo**, elige la carpeta de la copia y pulsa **Poner en los perfiles**.

`Iniciar.bat` abre la misma herramienta, pero muestra una consola un instante. Para el uso normal conviene `Iniciar.vbs`.

`Probar-Herramienta.ps1` no migra equipos. Repite las comprobaciones de la herramienta.

## Estructura

| Ruta | Para qué sirve |
| --- | --- |
| `Iniciar.vbs` | Abre la ventana sin dejar la consola a la vista |
| `MigracionPerfiles.ps1` | Copia y colocación de carpetas |
| `Completar-PrimerIngreso.ps1` | Termina el primer ingreso en el equipo nuevo |
| `lib/` | Ventana, copia, perfiles, informe y comprobaciones |
| `Guia_de_la_herramienta.md` | Guía de uso |
| `Probar-Herramienta.ps1` | Comprobaciones locales |

El registro `Errores.txt` de una copia ya hecha no está en el repositorio: contiene rutas de archivos personales.
