# Notas de versión

Versión actual del programa: **2.0.16**

La ventana lee este archivo con el botón **Notas de la versión**, abajo a la izquierda. Cada cambio se anota aquí. Para una versión nueva:

1. Sube el número en el programa.
2. Agrega al final una sección `## número — fecha`.
3. Escribe un cambio por viñeta, con `- `.

La última sección numerada es la que se muestra primero. Una sección sin número no entra en la ventana.

## Cómo está armado el historial

- La única versión guardada en git es la **1.0.8**, del 28 de noviembre de 2026.
- Las versiones **1.0.9 a 1.0.35** se numeraron en el equipo de trabajo. Esta carpeta no conserva una nota por cada número, así que no se inventan.
- Lo que llegó de ese equipo está reunido en la **1.0.36**.
- La línea 1 termina en la **1.0.37**: consola oculta, el 11 de diciembre de 2026.
- La identidad visual abre la línea 2. Lo que antes se había anotado como 1.0.38 pasa a ser la **2.0.1**, y desde ahí sigue hasta la **2.0.16**.

La herramienta sigue siendo una ventana de Windows (WinForms), en español, sin instalaciones ni descargas, para Windows 7 y Windows 11.

## 1.0.8 — 28 de noviembre de 2026

Publicación de la herramienta de migración de perfiles, sin registros de copias reales.

Qué hace:

- Copia Escritorio, Documentos, Descargas, Imágenes, Música y Vídeos de cada persona del dominio.
- No copia los accesos directos del escritorio. Sí copia los archivos que estén ahí, como una foto o un PDF.
- No sigue un acceso que apunte a otra carpeta.
- No trae la configuración del Explorador del equipo antiguo.
- Comprueba que cada archivo copiado quedó igual que el original.
- Si alguien cambia un archivo de la copia, ese archivo no entra al equipo nuevo.
- Si en el destino ya hay un archivo distinto con el mismo nombre, no lo reemplaza.
- Un archivo abierto puede quedar pendiente. El resto de la persona sí se copia. Al repetir, lo que ya estaba bien no se vuelve a copiar.
- En el equipo nuevo crea la carpeta de la persona en Usuarios. El Explorador lo crea Windows al entrar.
- Guarda una copia de respaldo por si al primer ingreso falta algo.
- La copia pide confirmación. Sin esa confirmación no escribe nada.
- El arranque de la ventana es `Iniciar.vbs`, para no dejar la consola a la vista.
- Al crear el perfil, el búfer de la ruta es de 260 caracteres. Con un búfer mayor, Windows responde código 1783 y la carpeta de la persona no se crea.
- La copia puede quedar legible para el administrador que la hace y, si la cuenta existe, para `mcvadmin`.

Comprobaciones de esa publicación: 69, en Windows 11. Quedó pendiente un equipo real con Windows 7 y preparar un perfil nuevo con la sesión abierta como administrador.

## 1.0.36 — versión traída del equipo de trabajo

Revisada el 11 de diciembre de 2026. Junta la migración de perfiles con el inventario de aplicaciones. En esa revisión pasaron 153 comprobaciones.

Respecto a la 1.0.8, el programa ya hacía esto:

- **Inventariar este equipo.** Elige solo el inventario de Windows 7 o el de Windows 10/11. El informe queda en `Reportes`, junto al programa.
- **Inventariar aplicaciones** al terminar una copia que no se detuvo. En el equipo antiguo ese informe queda dentro de la carpeta de la copia, en `InventarioAPP`. Si la copia se detiene, el inventario no arranca.
- **Comparar** abre la comparación de programas. No copia los programas: solo los anota. Un archivo ajeno al inventario no se abre.
- **Copiar Disco Local D.** Si también se copian personas, el disco queda dentro de la carpeta del equipo, en `Disco Local D`. Si solo se copia el disco, se elige la ruta y el programa crea esa carpeta. No se copia Windows, ni la papelera, ni un acceso que apunte a otra carpeta. Un archivo que ya está en el destino con otro tamaño no se reemplaza.
- **Buscar carpetas**, a la derecha de la línea del disco. Sirve cuando Escritorio y Documentos de una persona están en otro disco. En el equipo nuevo esas carpetas quedan dentro de su perfil. En el equipo nuevo ese botón no aparece.
- **Pausar** deja la copia quieta hasta pulsar Continuar. **Detener** pregunta antes de cortar. Lo ya copiado se queda.
- La barra lima es el avance de toda la copia y se reparte entre las personas elegidas. La otra barra es el archivo que va en ese momento.
- **Evitar suspensión.** Mientras la casilla está marcada y la ventana sigue abierta, Windows no suspende el equipo por inactividad y no apaga la pantalla. No cambia el plan de energía. Cerrar la tapa puede suspenderlo igual.
- Archivados de Notes, solo estas dos carpetas: `AppData\Local\HCL\Notes\Data\archive` y `AppData\Local\IBM\Notes\Data\archive`. En el equipo nuevo quedan en el escritorio, dentro de `Archivados_HCLNotes`. El resto de AppData no se copia.
- Unidades de red que la persona dejó conectadas. No se anota ninguna contraseña. En el equipo nuevo se conectan al entrar, con la cuenta de esa persona.
- Cuentas que salen en rojo y sin marca: `MCVDOMAIN\help desk`, `MCVDOMAIN\epoadmin`, `MCVDOMAIN\Administrador` y el usuario local `mcvadmin`. Se pueden marcar a mano.
- Una ruta de más de 260 caracteres que está dentro de las seis carpetas también se copia.
- Si una preparación anterior dejó la carpeta de la persona con el nombre `anterior`, el programa la devuelve a su sitio.
- **Quitar restos** borra la carpeta en Usuarios, la copia escondida y la nota de Windows. No borra la cuenta del dominio. La sesión de esa persona tiene que estar cerrada.

Correcciones que cubre esta línea, a partir del registro del 27 de noviembre de 2026 (cuenta `MCVDOMAIN\wjimenez`, equipo `MPC7-5113`):

- El código 1783 al crear el perfil queda resuelto con el búfer de 260 caracteres. Ya estaba así en la 1.0.8 y se mantiene.
- Si el identificador de la persona (`Sid`) viaja dos veces hacia el primer ingreso, el programa no aborta a esa persona.
- Un archivo que no se puede leer queda pendiente. No detiene al resto de la persona. Antes, un acceso denegado en el disco de la copia cortaba toda la cuenta.
- En el equipo antiguo, Windows a veces solo deja abrir la carpeta a su dueño. El programa la lee con el permiso de administrador, sin quitarle la propiedad a la persona. Si hace falta, deja lectura al administrador que ejecuta la copia, al grupo Administradores y a `mcvadmin` cuando esa cuenta existe en el equipo. La contraseña de `mcvadmin` no se usa. El permiso con nombre de `mcvadmin` del Windows 7 no coincide con el `mcvadmin` del Windows 11, porque es otra cuenta local. El permiso del grupo Administradores sí sirve en el equipo nuevo.
- Una copia hecha antes de estos permisos, por ejemplo en `F:\BKP_USERS`, no los gana sola. Hay que volver a pulsar **Copiar carpetas** en el equipo antiguo. Lo ya copiado no se repite.
- Si el archivo ya quedó copiado, la ventana no lo marca como pendiente y ya no muestra el aviso del dueño.

## 1.0.37 — 11 de diciembre de 2026

El funcionamiento de la 1.0.36 se mantuvo. Lo que se veía improvisado era la consola.

- El inicio sigue siendo `Iniciar.vbs`, con clic derecho y **Ejecutar como administrador**. No aparece la ventana de comandos, ni el destello breve al abrir.
- `Iniciar.bat` solo llama a ese archivo. No se queda esperando una tecla.
- **Inventariar este equipo** trabaja oculto. Al terminar se abre el informe, sin consola de por medio.
- **Comparar** abre el navegador y una ventana propia, del mismo estilo que el programa. Ya no hay que dejar abierta una ventana negra.
- El pie aclara que el inventario solo anota los programas: no los copia.

Para usarla en el equipo de trabajo hace falta copiar también `Iniciar.vbs`. Sin ese archivo, el arranque vuelve a pasar por la consola.

Aquí termina la línea 1.

## 2.0.1 — 11 de diciembre de 2026

Ventana con la identidad de la empresa, compatible con Windows 7. No se pasó a otro tipo de ventana: en varios Windows 7 del trabajo .NET 3.5 o 4 no está activo, y entonces esa otra forma no arranca.

- Barra a la izquierda, con el logo de Monómeros arriba y las puntas del logo redondeadas.
- Colores de la marca: verde noche `#19341A`, lima `#80BC00`, hoja `#007D32` y arena `#D6D1CA`.
- Tipografía Futura cuando el equipo la tiene. Si no, Calibri, Arial o Microsoft Sans Serif.
- La zona de trabajo seguía clara.
- La cabecera llevaba, a la derecha, un recorte de `Fondo1`.
- **Inventariar este equipo** en verde hoja, **Comparar** en arena.
- **Evitar suspensión** estaba al pie de la barra, separada de Comparar.
- Comprobaciones: 156.

## 2.0.2 — 11 de diciembre de 2026

- La zona clara pasó al mismo verde noche del resto de la ventana.
- Todos los botones quedaron redondeados, en forma de píldora.
- **Evitar suspensión** subió y quedó debajo de **Comparar**, con el mismo ancho y el texto centrado.
- Comprobaciones: 159.

El verde noche de la lista, la ruta, el disco, las barras y el estado duró solo esta versión. La siguiente lo cambió.

## 2.0.3 — 11 de diciembre de 2026

La lista de personas, la fila de la ruta, la fila del disco, las barras y el estado pasaron al gris `#606060`, con letras blancas.

- El carril vacío de las barras es un gris más oscuro, `#303030`, para que se distinga del fondo. El relleno del total sigue en lima y el del archivo en ladrillo.
- El botón **Limpiar** pasó a verde noche con letras blancas, para que no desaparezca sobre el gris.
- La barra izquierda, la cabecera y el pie siguieron en verde noche, con la foto de `Fondo1` en la esquina superior derecha.
- Comprobaciones: 159.

## 2.0.4 — 11 de diciembre de 2026

- El fondo verde (barra izquierda, cabecera y pie) es la foto `.mcv\Fondo2.jpeg`. El archivo de la carpeta es jpeg. El programa también acepta el nombre `Fondo2.jpg` si más adelante se deja con esa extensión.
- La foto cubre esas zonas de un extremo al otro. El título queda en blanco y el subtítulo en lima, encima de la misma foto.
- Se quitó la imagen suelta de la esquina superior derecha.
- La zona gris `#606060` de la lista, la ruta, el disco, las barras y el estado se mantiene, con letras blancas.
- Los botones siguen redondeados y **Evitar suspensión** sigue debajo de **Comparar**.
- Comprobaciones: 158, 0 fallos.

## 2.0.5 — 11 de diciembre de 2026

- Abajo a la izquierda está el botón **Notas de la versión**.
- Muestra la lista de versiones y, al elegir una, sus cambios. **Más reciente** y **Más antigua** pasan a la vecina.
- Volver a pulsar el botón regresa a la copia. Se puede abrir durante una copia: no la detiene.
- De aquí en adelante cada versión se registra en este archivo. La ventana lo lee al abrir las notas.

## 2.0.6 — 11 de diciembre de 2026

- Al abrir, la ventana termina de armarse antes de mostrarse. Así no parpadea el fondo mientras carga.
- Entrar y salir de **Notas de la versión** ya no vuelve a pintar toda la ventana.
- Entre el logo y **Equipo Antiguo** hay un icono de inicio. Desde las notas, vuelve a la copia.

## 2.0.7 — 11 de diciembre de 2026

- El comparador, mientras está abierto, solo responde en este equipo y solo si la petición trae la clave de esa ejecución.
- Ya no autoriza a una página de otro sitio a leer esa respuesta.

## 2.0.8 — 11 de diciembre de 2026

- Queda anotada la prueba de la empresa: de Windows 7 a Windows 10 y a Windows 11, con más de cinco perfiles a la vez, el disco y el inventario, en el equipo antiguo y en el nuevo.
- Quedan escritas la arquitectura, las amenazas, las dependencias y cómo volver a la versión anterior.
- El 11 de diciembre de 2026 esta ventana se abrió en un Windows 7 Enterprise de 32 bits, el tipo de equipo que se migra a Windows 11, y cargó la lista de personas.
- William Jiménez acepta esta versión el 11 de diciembre de 2026 y responde por la herramienta.
- Los archivos comprimidos de respaldo quedan fuera de esta carpeta y no se suben con el proyecto.
- La carpeta `.mcv` no se sube. Solo aporta la foto de fondo. Sin ella, la barra, la cabecera y el pie quedan en verde noche. El logo sigue en `Logo_MCV.png`.

## 2.0.9 — 11 de diciembre de 2026

- Las cajas de la ruta, la fuente y el destino del disco pasan al gris oscuro de las barras, `#303030`. Así se distinguen del fondo gris. Las letras siguen en blanco.

## 2.0.10 — 11 de diciembre de 2026

- El recuadro de avisos, donde se ve la copia y los errores, queda delimitado: fondo del mismo gris oscuro de las barras y un borde arena.

## 2.0.11 — 11 de diciembre de 2026

- La lista de personas queda rodeada por una línea blanca, para separar las cuentas del fondo gris.

## 2.0.12 — 14 de diciembre de 2026

- Al empezar la copia, la lista de personas sigue en gris con letras blancas. Antes Windows la ponía en blanco y el texto dejaba de verse.
- Mientras la copia sigue, las marcas de esa lista no se pueden cambiar.

## 2.0.13 — 14 de diciembre de 2026

- Las cuentas que no vienen marcadas se leen en verde claro, del mismo verde del botón Elegir carpeta, aclarado para el fondo gris. El resto de la lista sigue en blanco.

## 2.0.14 — 14 de diciembre de 2026

- Al terminar, en el equipo antiguo y en el nuevo, la barra se queda llena y el estado dice si la copia o la preparación terminó, terminó con avisos o se detuvo.
- Se abre un aviso con el resultado y suena un aviso de Windows. El inventario, si está marcado, empieza después de cerrar ese aviso.
- Antes de copiar, el estado dice «Revisando».

## 2.0.15 — 14 de diciembre de 2026

- Al pulsar copiar en el equipo antiguo, el estado pasa a «Revisando» y la ventana sigue respondiendo. Antes se quedaba en «No responde» y no empezaba a copiar.
- Revisar una carpeta grande ya no llama de vuelta al programa desde el listado. Por eso la ventana no se traba al empezar.
- El color de la lista, al iniciar la copia, ya no vuelve a disparar las casillas.

## 2.0.16 — 14 de diciembre de 2026 — versión actual

- Al empezar la copia, leer los datos de cada persona ya no deja la ventana en «No responde». Esa lectura sigue en segundo plano y la ventana atiende mientras tanto.
- Si se pulsa Detener durante esa lectura, la copia se corta.
- Ábrela con Iniciar.bat. El programa ya no vuelve a lanzar otra ventana de PowerShell escondida: el antivirus del equipo bloqueaba ese archivo y la herramienta no podía arrancar.

## Lo que conviene tener presente al revisar

- El encabezado de columnas de la lista (Persona, Estado, Carpetas) puede seguir con el color de Windows. En Windows 7, pintarlo a mano rompe las casillas de la lista.
- Las casillas de la lista también siguen el dibujo de Windows.
- La migración ya se probó en la empresa. La ventana 2.0.8 ya abrió en un Windows 7 Enterprise de 32 bits.
- Una copia anterior no recibe sola los permisos nuevos ni los archivos que aquella pasada no pudo leer.
- William Jiménez acepta la versión 2.0.8 y responde por la herramienta.

## Cómo anotar la siguiente versión

El número del programa y la última sección de este archivo tienen que ser el mismo. La ventana no guarda las notas en otro sitio: si el cambio no está escrito aquí, no aparece en **Notas de la versión**.
