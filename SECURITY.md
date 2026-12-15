# Seguridad

Herramienta local de Windows, para un administrador en el equipo. No tiene cuentas, base de datos ni servicio publicado en la red. William Jiménez responde por la herramienta. Aceptó la versión 2.0.8 el 11 de diciembre de 2026. La 2.0.11 rodea la lista de personas con una línea blanca. La 2.0.12 mantiene ese gris y las letras blancas mientras la copia está en marcha. La 2.0.13 muestra en verde claro las cuentas que no vienen marcadas. La 2.0.14 avisa en la ventana cuando la copia o la preparación terminó. La 2.0.15 evitaba que la ventana dejara de responder al listar carpetas. La 2.0.16 hace lo mismo al leer los datos de cada persona, antes de copiar. Esta nota no certifica la seguridad.

Nivel de referencia: los controles de OWASP ASVS pensados para una aplicación web con usuarios no se exigen aquí. Autenticación, sesiones, base de datos y API pública: no aplica, porque el programa no los tiene.

## Qué protege el código

- Las rutas de la copia se comprueban antes de leer o escribir. Un acceso a otra carpeta no se sigue.
- No se copian contraseñas ni programas.
- El inventario solo puede abrir los scripts que viajan en la carpeta `Inventario`, y los informes quedan en `Reportes` o en `InventarioAPP` dentro de la copia.
- El comparador, mientras su ventana sigue abierta, escucha solo en `localhost`. Cada ejecución crea una clave. Sin esa clave no responde. No envía permiso para que una página de otro sitio lea la respuesta.

## Revisión

La revisión del código de la versión 2.0.7 no dejó hallazgos confirmados abiertos. El comparador quedó con la clave de cada ejecución.

La migración, el disco y el inventario se probaron en la empresa, de Windows 7 a Windows 10 y a Windows 11, con más de cinco perfiles. El detalle está en `TESTING.md`.

La ventana 2.0.8 se abrió en un Windows 7 Enterprise de 32 bits y cargó la lista de personas. William Jiménez acepta esta versión y responde por la herramienta.
