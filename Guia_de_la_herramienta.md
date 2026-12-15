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

Además, si la persona tiene archivados de Notes, se copian solo estas dos carpetas: `AppData\Local\HCL\Notes\Data\archive` y `AppData\Local\IBM\Notes\Data\archive`. En el equipo nuevo quedan en el escritorio, dentro de una carpeta llamada `Archivados_HCLNotes`. Si existen las dos, cada una queda en su propia carpeta ahí dentro, para que un archivo no tape al otro. El resto de AppData no se copia.

También se anotan las unidades de red que esa persona dejó conectadas, por ejemplo la letra Z hacia una carpeta del servidor. No se anota ninguna contraseña. En el equipo nuevo, las unidades se guardan en su perfil y, al entrar, el programa las conecta con la cuenta de esa persona. Si una unidad estaba guardada con la contraseña de otra cuenta, esa contraseña no viaja.

Del escritorio no se copian los iconos. Esos son los accesos directos del equipo antiguo y en el equipo nuevo no sirven. Los archivos que estén en el escritorio, como una foto o un PDF, sí se copian.

## Qué se queda donde está

Los programas instalados y las contraseñas siguen a cargo de la otra herramienta. En el equipo antiguo los archivos quedan intactos: este programa solo lee y copia.

Tampoco se lleva el Windows 7 por dentro, ni la forma en que el Explorador estaba ordenado en el equipo antiguo. El equipo nuevo arma su propio Explorador. Solo llegan los archivos de esas carpetas, los archivados de Notes y las unidades de red.

## Cómo se usa en el equipo antiguo

1. Copia la carpeta del programa al equipo, o ábrela desde el disco externo.
2. Clic derecho en `Iniciar.vbs` y elige **Ejecutar como administrador**. No abre consola.
3. Deja marcada la opción **Equipo Antiguo**. Si quieres saber qué programas tiene el equipo, pulsa **Inventariar este equipo**. El programa elige solo la versión de Windows 7 o la de Windows 10/11. El informe queda en la carpeta `Reportes`, junto al programa. En el equipo nuevo, **Comparar** abre la comparación en el navegador y deja una ventana propia: ciérrala cuando termines. Carga el CSV del equipo retirado. Si la copia va a tardar, marca **Evitar suspensión**. Mientras esa casilla esté marcada y la ventana siga abierta, Windows no suspende el equipo por inactividad y no apaga la pantalla. Al quitar la marca o cerrar la ventana, el equipo y la pantalla vuelven a su plan de energía. Cerrar la tapa puede suspenderlo igual, según cómo esté configurado Windows.
4. Aparecen las personas del equipo. Las cuentas del dominio vienen marcadas. Quita la marca a quien no quieras llevar. Si aparecen `MCVDOMAIN\help desk`, `MCVDOMAIN\epoadmin`, `MCVDOMAIN\Administrador` o el usuario local `mcvadmin` (el nombre del equipo seguido de `\mcvadmin`), salen en verde claro y sin marca. Puedes marcarlas a mano si de verdad quieres llevarlas. Si a una persona la columna Carpetas le sale vacía, selecciónala y pulsa **Buscar carpetas**, a la derecha de la línea de Disco Local D. Elige la carpeta del otro disco donde están Escritorio, Documentos y las demás. Solo se copian esas seis carpetas, no el resto de esa ruta. En el equipo nuevo quedan dentro de su perfil en Usuarios y se le deja el permiso para abrirlas. Si también copias el Disco Local D, esos mismos archivos van otra vez en esa copia del disco.
5. En **Guardar la copia en**, elige el USB. Puede ser el disco mismo, por ejemplo `E:\`, o una carpeta dentro de él. El programa crea ahí una carpeta con el nombre del equipo. No sirve el disco donde está Windows.
6. Pulsa **Copiar carpetas** y confirma.
7. Espera a que termine. Primero el estado dice **Revisando**: todavía no copia, está mirando las carpetas, y la ventana sigue respondiendo. Después empieza la copia. Al acabar, la barra verde se queda llena, el estado dice **Copia terminada** y se abre un aviso. Si hubo archivos que no se pudieron leer, el aviso lo dice y pide revisar el recuadro de abajo. Si se detuvo, el aviso dice que lo ya copiado se queda. Suena un aviso de Windows. La barra verde es el avance de toda la copia. Si elegiste varias personas, se reparte entre todas: al terminar la primera de dos va por la mitad, y al terminar la primera de diez va por el diez por ciento. La barra roja es el archivo que va en ese momento. Un video grande puede quedarse un rato en el mismo nombre: si la barra roja avanza, sigue copiando. Si dice «comprobando», ya lo escribió y lo está revisando. Si necesitas parar un momento, pulsa **Pausar**, a la izquierda de **Detener**. La copia se queda quieta y el botón pasa a **Continuar**. **Detener** pregunta antes de cortar. Si confirmas, lo ya copiado se queda y puedes continuar después. Una ruta muy larga también se copia. La ventana de la consola no se queda a la vista: solo se ve la herramienta.
8. En el disco queda una carpeta con el nombre del equipo. Ahí está la copia, un archivo `LEEME.txt` y un `Resultado.html` que puedes abrir para ver cómo salió.

Si alguien tenía un archivo abierto, ese archivo puede quedar pendiente. El resto sí se copia. Se puede volver a ejecutar: lo que ya estaba bien no se repite, y lo pendiente se intenta de nuevo.

En el equipo antiguo Windows a veces solo deja abrir la carpeta a su dueño, sobre todo cuando hay varias personas. Esta versión lo lee con el permiso de administrador. Si hace falta, le pone permiso de lectura al administrador en esa carpeta y en el archivo, y deja a la persona como dueña, con permiso para abrirlo. Si el archivo quedó copiado, la ventana no lo marca como pendiente. El aviso que hablaba del dueño ya no sale. Hay que volver a pulsar **Copiar carpetas** con esta versión. Lo ya copiado no se repite. Si al empezar sale que Windows no activó el permiso de administrador, ciérralo y ábrelo otra vez con **Ejecutar como administrador**.

Si la copia se hizo con una versión anterior y faltan fotos, PDF o archivos de texto, hay que volver a copiar en el equipo antiguo con esta versión. La copia vieja no los tiene. Después, en el equipo nuevo, se vuelve a pulsar **Poner en los perfiles**.

Si en el equipo nuevo no aparecieron las unidades y la copia del equipo antiguo ya las trae, no hace falta repetir esa copia. Copia esta versión del programa al equipo nuevo, deja a la persona fuera y vuelve a pulsar **Poner en los perfiles**. Al entrar, espera cerca de un minuto: se conectan con su cuenta. Si en el equipo antiguo la ventana dijo que no encontró ninguna, ahí sí hay que entrar, dejar las unidades marcadas para reconectar y pulsar otra vez **Copiar carpetas**.

Si quieres el inventario de aplicaciones al terminar, marca **Inventariar aplicaciones**. Está en la misma línea que **Copiar Disco Local D**. Cuando la copia acaba, y no la detuviste, el programa abre el inventario de este equipo. En el equipo antiguo el informe queda dentro de la carpeta de la copia, en `InventarioAPP`. Si detienes la copia, el inventario no arranca. También puedes inventariar antes, con el botón de la parte superior: ese informe queda en `Reportes`, junto al programa.

Si además quieres llevar el disco D, marca **Copiar Disco Local D** y elige la fuente, por ejemplo `D:\`. Si al mismo tiempo copias personas, no eliges destino: el disco queda dentro de la carpeta del equipo, en `Disco Local D`. Si solo copias el disco, eliges la ruta y el programa crea ahí `Disco Local D`. En el equipo nuevo eliges como fuente esa carpeta y como destino el disco donde debe quedar, por ejemplo el disco D del equipo nuevo. No se borra la fuente. No se copia Windows ni un acceso que apunte a otra carpeta. Si un archivo ya está en el destino y el tamaño es distinto, se deja el que ya estaba.

## Cómo se usa en el equipo nuevo

1. El Windows 11 ya está instalado y el equipo está en el dominio.
2. Entra solo con una cuenta de administrador. Las demás personas todavía no entran.
3. Abre `Iniciar.vbs` como administrador.
4. Marca **Equipo Nuevo**.
5. Elige la carpeta de la copia, la que tiene el nombre del equipo antiguo.
6. Revisa la lista y pulsa **Poner en los perfiles**. Si también vas a devolver el disco D, marca **Copiar Disco Local D**, elige como fuente la carpeta `Disco Local D` y como destino el disco donde debe quedar.
7. Confirma y espera. Al acabar, la barra se queda llena, el estado dice **Preparación terminada** y se abre un aviso. Si alguien no quedó preparado, el aviso lo dice. Suena un aviso de Windows. La barra verde es todo el trabajo y la barra roja es el archivo que se está pasando.
8. Si antes ya se intentó y Windows no crea la carpeta, marca a la persona y pulsa **Quitar restos**. Eso borra su carpeta en Usuarios, la copia escondida y la nota de Windows. La cuenta del dominio no se borra. La sesión de esa persona tiene que estar cerrada. Después vuelve a pulsar **Poner en los perfiles**.
9. Al terminar, en Usuarios aparece la carpeta de la persona, con Escritorio, Documentos y el resto. Durante la copia esa carpeta la usa el administrador, para poder meter los archivos. Al terminar queda de la persona. El Explorador lo crea Windows al entrar. No se trae el del equipo antiguo. Si en la copia del equipo antiguo los archivos quedaron solo para su dueño, el programa igual los lee. No hace falta volver a copiar en Windows 7.

Si al entrar el escritorio se ve vacío un momento, hay que esperar: los archivos vuelven a aparecer solos. El Explorador es el de Windows 11, no el del equipo antiguo.

Si la persona ya entró alguna vez, su carpeta ya está en Usuarios y el programa copia los archivos ahí. Si una preparación anterior dejó esa carpeta con el nombre `anterior`, esta versión la devuelve a su sitio. No hace falta repetir el equipo antiguo. Cierra la sesión de esa persona por completo antes de preparar.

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
6. En el equipo antiguo anota quién es la persona y sus unidades de red. No anota contraseñas. No copia la lista vieja de permisos de Windows 7, ni la configuración del Explorador.
7. En el equipo nuevo crea la carpeta de la persona en Usuarios. El Explorador lo deja para que Windows lo cree al entrar.
8. Copia los archivos en esa carpeta, con permiso de administrador. Al terminar se los deja a la persona. También guarda una copia de respaldo, por si al primer ingreso falta algo: en ese caso los vuelve a colocar a los pocos segundos.
9. Escribe un resultado para que se vea quién quedó listo y quién tuvo algún archivo pendiente.

La ventana solo pide la carpeta y las personas. La copia de verdad pide confirmación. Sin esa confirmación, el programa no escribe nada.

## Qué se comprobó

En este equipo se hicieron 181 comprobaciones, con archivos reales, y todas salieron bien:

- Las carpetas se copian y los archivos originales siguen en su sitio.
- El archivo de Notes queda en el escritorio, en Archivados_HCLNotes. Lo demás de AppData no se copia.
- Se puede volver a anotar las unidades aunque el archivo de la copia de respaldo estuviera bloqueado.
- Lo que está fuera de esas seis carpetas no se copia.
- No se trae la configuración del Explorador del equipo antiguo.
- Un acceso hacia otra carpeta no se sigue.
- Si un archivo de la copia fue modificado, no se pasa al perfil.
- Si en el destino ya hay un archivo distinto con el mismo nombre, no se reemplaza.
- Un archivo de control manipulado, que pide copiar fuera de las carpetas permitidas, es rechazado.
- La lista de personas de este equipo no incluye las cuentas internas de Windows.
- MCVDOMAIN\help desk, MCVDOMAIN\epoadmin, MCVDOMAIN\Administrador y el usuario local del equipo `\mcvadmin` salen en verde claro y sin marca. El resto de cuentas del dominio sigue marcado.
- Si Escritorio y Documentos están en otro disco, se pueden elegir y en el equipo nuevo quedan dentro del perfil. No se lleva el resto de esa carpeta, ni el disco de Windows, ni una ruta de red.
- La ventana abre maximizada. El fondo verde (barra, cabecera y pie) es la imagen `Fondo2`. La cabecera ya no lleva una foto a la derecha. La lista de personas, la ruta, el disco, las barras y el estado van en gris `#606060`, con letras blancas. Las cajas de la ruta, la fuente y el destino van en el gris oscuro de las barras, `#303030`. El recuadro de avisos, abajo, usa ese mismo gris y un borde arena para que se distinga del fondo. La lista de personas queda rodeada por una línea blanca. Los botones van redondeados. **Evitar suspensión** queda debajo de **Comparar**, con el mismo ancho. Abajo a la izquierda, **Notas de la versión** abre los cambios de cada versión. Entre el logo y **Equipo Antiguo**, el icono de inicio vuelve a la copia. Esas notas se leen de `Notas_de_version.md`: cada versión nueva se anota ahí y aparece al abrirlas. Muestra a las personas y el botón de copiar. La barra lima es el total y la de archivo va aparte. Con varias personas, la barra del total se reparte entre todas. El logo queda en la barra, con las puntas redondeadas.
- La opción Evitar suspensión se puede marcar y quitar. No cambia la configuración de energía de Windows: mientras la ventana sigue abierta pide que no suspenda el equipo y que no apague la pantalla.
- Inventariar este equipo elige el inventario según el Windows y guarda el informe en Reportes, dentro de la carpeta del programa. Comparar abre el comparador con esa misma carpeta. Un archivo ajeno al inventario no se abre.
- La opción Inventariar aplicaciones queda en la misma línea que Copiar Disco Local D. Si está marcada, el inventario arranca al terminar la copia y, en el equipo antiguo, el informe queda en InventarioAPP dentro de la carpeta de la copia. Si la copia se detiene, no arranca.
- Una ruta de más de 260 caracteres que está dentro de Escritorio, Documentos, Descargas, Imágenes, Música o Vídeos se copia. Antes podía aparecer como si estuviera fuera de las carpetas permitidas.
- Durante la copia, Pausar queda en la misma línea y antes de Detener. Pausar deja la copia quieta hasta pulsar Continuar. Detener pregunta antes de cortar. Si se confirma, lo ya copiado se queda.
- No se usa la carpeta de otra persona si ya pertenece a otra cuenta.
- La copia de respaldo solo se guarda en su lugar, y un identificador inválido no pone archivos en otra carpeta.
- Una unidad de red se anota, y una ruta que no es de red se rechaza. No se anotan unidades fuera del perfil.
- Una copia antigua que todavía menciona impresoras sigue trayendo solo las unidades de red.
- Un archivo que solo podía abrir su dueño también se copia, y el original sigue pudiendo abrirse.
- Si el archivo ya quedó copiado, no sale un aviso. El programa ya no muestra el aviso del dueño.
- Al terminar, cada archivo queda con su nombre. No se deja el nombre temporal.
- Si se copian personas y el Disco Local D, el disco entra en la carpeta del equipo, dentro de Disco Local D. Si solo se copia el disco, se elige la ruta y el programa crea esa carpeta. No se copia Windows ni un acceso a otra carpeta. Un archivo que ya está en el destino con otro tamaño no se reemplaza.

En los equipos de la empresa, con la versión traída del trabajo, se probó la migración de Windows 7 a Windows 10 y a Windows 11. Se copiaron más de cinco perfiles a la vez, el disco y el inventario, en el equipo antiguo y en el equipo nuevo. No se anotan aquí nombres de personas ni documentos.

En esta carpeta, sobre Windows 11, se hicieron 181 comprobaciones y salieron bien. El 11 de diciembre de 2026 la ventana 2.0.8 se abrió en un Windows 7 Enterprise de 32 bits, el tipo de equipo que se migra a Windows 11, y cargó la lista de personas. No hace falta repetir la copia de esos perfiles. Ese mismo día William Jiménez acepta la versión 2.0.8 y responde por la herramienta.

## Cuidados

- El disco de la copia contiene documentos personales. Guárdalo como guardarías esos documentos.
- No borres la copia hasta que cada persona haya entrado y visto sus archivos.
- Para volver a una versión anterior del programa, conserva la carpeta previa fuera de este proyecto. Los archivos comprimidos de respaldo no van aquí.
- Los iconos del escritorio no se copian. En el equipo nuevo se pueden volver a crear los que hagan falta.
- Copia la carpeta completa del programa. Hacen falta `Iniciar.vbs`, `Iniciar.bat`, `MigracionPerfiles.ps1`, `Completar-PrimerIngreso.ps1`, `Notas_de_version.md`, `Logo_MCV.png`, la carpeta `lib` y la carpeta `Inventario`.
- La carpeta `.mcv` no se publica. Si va junto al programa, la barra, la cabecera y el pie usan la foto `Fondo2.jpeg`. Sin esa carpeta, esas zonas quedan en verde noche y la copia sigue igual. El logo está en `Logo_MCV.png`, fuera de `.mcv`.

En la misma carpeta está `Probar-Herramienta.ps1`. No hace falta para migrar. Sirve para repetir la comprobación. Si se abre como administrador, crea una persona temporal solo para la prueba y la borra al terminar.
