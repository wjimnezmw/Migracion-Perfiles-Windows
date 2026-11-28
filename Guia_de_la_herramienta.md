# La herramienta para pasar las carpetas al equipo nuevo

Cuando se cambia un equipo con Windows 7, usado por varias personas, por uno nuevo con Windows 11, este programa lleva las carpetas de cada persona. Al preparar el equipo nuevo, la carpeta de la persona aparece en Usuarios y ahí quedan sus archivos. El Explorador lo crea Windows, igual que si no se hubiera pasado nada.

Las cuentas son las mismas del dominio. El equipo nuevo tiene que estar unido al dominio antes de preparar los perfiles. Las personas no necesitan haber entrado antes.

## Qué se lleva

De cada persona se copian solo estas carpetas, las que Windows crea en su lugar habitual:

- Escritorio
- Documentos
- Descargas
- Imágenes
- Música
- Vídeos

Si dentro hay más carpetas, también se llevan. Por ejemplo, una carpeta de trabajo dentro de Documentos. Entran todos los archivos: fotos, PDF, texto y el resto, aunque el nombre sea largo. Si en el equipo antiguo esas carpetas se llaman Documentos, Imágenes o Escritorio, también se llevan.

Del escritorio no se copian los iconos. Esos son los accesos directos del equipo antiguo y en el equipo nuevo no sirven. Los archivos que estén en el escritorio, como una foto o un PDF, sí se copian.

## Qué se queda donde está

Los programas instalados y las contraseñas siguen a cargo de la otra herramienta. En el equipo antiguo los archivos quedan intactos: este programa solo lee y copia.

Tampoco se lleva el Windows 7 por dentro, ni la forma en que el Explorador estaba ordenado en el equipo antiguo. El equipo nuevo arma su propio Explorador. Solo llegan los archivos de esas carpetas.

## Cómo se usa en el equipo antiguo

1. Copia la carpeta del programa al equipo, o ábrela desde el disco externo.
2. Clic derecho en `Iniciar.vbs` y elige **Ejecutar como administrador**. No uses `Iniciar.bat` para abrir la ventana: un bat siempre muestra una consola un instante.
3. Deja marcada la opción **Este es el equipo antiguo**.
4. Aparecen las personas del equipo. Las cuentas del dominio vienen marcadas. Quita la marca a quien no quieras llevar.
5. En **Guardar la copia en**, elige una carpeta del disco externo.
6. Pulsa **Copiar carpetas** y confirma.
7. Espera a que termine. Solo queda abierta la ventana del programa.
8. En el disco queda una carpeta con el nombre del equipo. Ahí está la copia, un archivo `LEEME.txt` y un `Resultado.html` que puedes abrir para ver cómo salió.

Si alguien tenía un archivo abierto, ese archivo puede quedar pendiente. El resto sí se copia. Se puede volver a ejecutar: lo que ya estaba bien no se repite, y lo pendiente se intenta de nuevo.

Si la copia se hizo con una versión anterior y faltan fotos, PDF o archivos de texto, hay que volver a copiar en el equipo antiguo con esta versión. La copia vieja no los tiene. Después, en el equipo nuevo, se vuelve a pulsar **Poner en los perfiles**.

## Cómo se usa en el equipo nuevo

1. El Windows 11 ya está instalado y el equipo está en el dominio.
2. Entra solo con una cuenta de administrador. Las demás personas todavía no entran.
3. Abre `Iniciar.vbs` como administrador.
4. Marca **Este es el equipo nuevo**.
5. Elige la carpeta de la copia, la que tiene el nombre del equipo antiguo.
6. Revisa la lista y pulsa **Poner en los perfiles**.
7. Confirma y espera.
8. Al terminar, en Usuarios aparece la carpeta de la persona, con Escritorio, Documentos y el resto. El Explorador lo crea Windows al entrar. No se trae el del equipo antiguo.

Si al entrar el escritorio se ve vacío un momento, hay que esperar: los archivos vuelven a aparecer solos. El Explorador es el de Windows 11, no el del equipo antiguo.

Si ya se había preparado el equipo con una versión anterior y el Explorador quedó inservible, cierra esa entrada por completo, hasta volver a la pantalla de inicio, y vuelve a pulsar **Poner en los perfiles** con esta versión y con la misma copia. El programa aparta ese perfil dañado y el siguiente ingreso es uno nuevo, como si la persona no hubiera entrado nunca. No hace falta repetir el equipo antiguo. Los archivos de la persona no se borran: quedan apartados y también se vuelven a colocar al entrar.

Si una persona ya había entrado y creó un archivo con el mismo nombre, ese archivo del equipo nuevo se conserva y el programa lo avisa. No lo pisa.

## Cómo está hecha

Está hecha con lo que Windows ya trae, para que funcione en el equipo con Windows 7 y en el equipo con Windows 11 sin instalar ni descargar nada.

No se conecta a internet. No envía datos a ningún lado. No trae funciones escondidas. Se puede leer lo que hace: son archivos de texto junto al programa.

Trabaja así:

1. Mira quién tiene perfil en el equipo y separa las cuentas del dominio de las cuentas internas de Windows.
2. Entra solo a las seis carpetas de cada persona.
3. Si una carpeta es un acceso hacia otro lugar, no lo sigue. Así no se lleva, por accidente, archivos que están fuera.
4. Copia archivo por archivo y comprueba que la copia quedó igual que el original.
5. Anota en un archivo de control qué se copió. Si después alguien cambia un archivo de la copia, ese archivo no entra al equipo nuevo.
6. En el equipo antiguo anota quién es la persona. No copia la lista vieja de permisos de Windows 7, ni la configuración del Explorador.
7. En el equipo nuevo crea la carpeta de la persona en Usuarios. El Explorador lo deja para que Windows lo cree al entrar.
8. Copia los archivos en esa carpeta. También guarda una copia de respaldo, por si al primer ingreso falta algo: en ese caso los vuelve a colocar a los pocos segundos.
9. Escribe un resultado para que se vea quién quedó listo y quién tuvo algún archivo pendiente.

La ventana solo pide la carpeta y las personas. La copia de verdad pide confirmación. Sin esa confirmación, el programa no escribe nada.

## Qué se comprobó

En este equipo se hicieron 69 comprobaciones, con archivos reales, y todas salieron bien:

- Las carpetas se copian y los archivos originales siguen en su sitio.
- Lo que está fuera de esas seis carpetas no se copia.
- No se trae la configuración del Explorador del equipo antiguo.
- Un acceso hacia otra carpeta no se sigue.
- Si un archivo de la copia fue modificado, no se pasa al perfil.
- Si en el destino ya hay un archivo distinto con el mismo nombre, no se reemplaza.
- Un archivo de control manipulado, que pide copiar fuera de las carpetas permitidas, es rechazado.
- La lista de personas de este equipo no incluye las cuentas internas de Windows.
- La ventana abre, muestra a las personas y el botón de copiar.
- No se usa la carpeta de otra persona si ya pertenece a otra cuenta.
- La copia de respaldo solo se guarda en su lugar, y un identificador inválido no pone archivos en otra carpeta.

Quedó pendiente de probar en un equipo real con Windows 7, porque aquí el sistema es Windows 11. También quedó pendiente preparar un perfil de una cuenta recién creada: esta sesión no se abrió como administrador, y ese paso solo puede hacerlo un administrador en el equipo nuevo. El resto del recorrido, el de leer, copiar, comprobar y colocar los archivos en la carpeta de la persona, sí se probó.

## Cuidados

- El disco de la copia contiene documentos personales. Guárdalo como guardarías esos documentos.
- No borres la copia hasta que cada persona haya entrado y visto sus archivos.
- Los iconos del escritorio no se copian. En el equipo nuevo se pueden volver a crear los que hagan falta.
- Copia la carpeta completa del programa. Hacen falta `Iniciar.vbs`, `Iniciar.bat`, `MigracionPerfiles.ps1`, `Completar-PrimerIngreso.ps1` y la carpeta `lib`.

En la misma carpeta está `Probar-Herramienta.ps1`. No hace falta para migrar. Sirve para repetir la comprobación. Si se abre como administrador, crea una persona temporal solo para la prueba y la borra al terminar.
