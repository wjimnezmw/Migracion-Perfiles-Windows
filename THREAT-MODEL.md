# Qué puede salir mal

Versión 2.0.16. El programa lo ejecuta un administrador en el equipo. No hay otro usuario del programa. Las cuentas, las sesiones y la base de datos no aplican: no existen.

| Qué puede pasar | Qué lo frena |
|---|---|
| Copiar archivos de fuera de las seis carpetas, o seguir un acceso a otro lugar | La ruta se comprueba antes de leer y de escribir. Un acceso no se sigue. |
| Meter en el equipo nuevo un archivo de la copia que alguien cambió | Cada archivo se comprueba. Si no coincide, no entra. |
| Pisar un archivo distinto que ya está en el equipo nuevo | Se conserva el que ya estaba y se avisa. |
| Leer una carpeta que Windows solo abre a su dueño | Se lee con el permiso de administrador, sin quitarle la propiedad a la persona. La copia queda legible para quien la ejecuta, para el grupo Administradores y para `mcvadmin` si esa cuenta existe. No se usa la contraseña. |
| Guardar el inventario fuera de su sitio, o abrir un script que no es el inventario | Solo se abren los tres scripts de la carpeta `Inventario`. El informe queda en `Reportes` o en `InventarioAPP` dentro de la copia. |
| Que otra página lea el comparador mientras está abierto | Escucha solo en este equipo. Cada ejecución crea una clave. Sin esa clave no responde y no autoriza a otro sitio a leer la respuesta. |
| Anotar contraseñas de las unidades de red | No se anotan. En el equipo nuevo se conectan con la cuenta de la persona. |
| Borrar el equipo antiguo | El programa solo lee y copia. |

La copia del USB tiene documentos de las personas. Se guarda con el mismo cuidado que esos documentos. No se borra hasta que cada persona haya entrado y visto sus archivos.

Una copia hecha antes de los permisos nuevos no los gana sola. Hay que volver a pulsar **Copiar carpetas** en el equipo antiguo. Lo ya copiado no se repite.
