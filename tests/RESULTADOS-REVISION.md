# Revisión del paquete GeoSocial

## Alcance

Revisión realizada sobre el paquete `GeoSocial-main.zip` recibido el 7 de diciembre de 2026. Los cambios se aplicaron a una copia aislada del contenido; no se modificó la carpeta de trabajo del usuario ni se ejecutó el instalador en el equipo del usuario.

## Comprobaciones realizadas

- Integridad CRC del ZIP original: correcta.
- 39 archivos Python del proyecto: compilación y análisis AST correctos.
- Pruebas portables del contrato del paquete: 9/9 correctas.
- Archivos esenciales de Python, PostgreSQL 17 y PostGIS: presentes en el ZIP.
- No se encontró `.env`, respaldo de credenciales ni clúster de datos PostgreSQL inicializado dentro del paquete.
- El instalador no importa automáticamente los conjuntos censales/EIC y no utiliza `Robocopy /MIR`.

## Correcciones incluidas

- Si `initdb` excede el tiempo, se solicita detener su tarea. El archivo temporal de contraseña solo se elimina cuando se confirma que la tarea y el proceso `initdb` correspondiente ya no están activos; si no puede comprobarse, se conserva protegido.
- Los scripts de inicio, detención y desinstalación distinguen los códigos de estado de `pg_ctl` y no interpretan cualquier error como «PostgreSQL detenido».
- El desinstalador exige el marcador `.geosocial-package` y cancela si no puede verificar el estado del clúster.
- El desinstalador solo elimina la regla de firewall cuando existe el marcador que acredita que GeoSocial la creó.
- El instalador no sobrescribe accesos directos existentes; el desinstalador comprueba que los accesos directos sean los de GeoSocial antes de retirarlos.
- La detención valida que el PID corresponda al Python incluido y a `uvicorn app.main:app`; si hay un listener sin PID, no detiene PostgreSQL a ciegas.
- Se añadieron pruebas de validación previa del paquete y de verificación posterior a la instalación, incluida una prueba opcional y confirmada de inicio, HTTP, PostGIS y detención.

## Pendiente de ejecutar en Windows

Este entorno de revisión no dispone de Windows PowerShell ni puede ejecutar los binarios `.exe` de Windows incluidos en el runtime. Por tanto, aún no se ha confirmado el análisis sintáctico de PowerShell mediante el parser de Windows, ni una instalación real de PostgreSQL/PostGIS, ni el inicio/detención/desinstalación del producto.

Primero ejecutar `tests\\windows\\Validar-Paquete.ps1`. Solo si termina sin errores, realizar la instalación limpia autorizada. Después ejecutar `tests\\windows\\Verificar-Instalacion.ps1` y, con confirmación explícita, `tests\\windows\\Verificar-Instalacion.ps1 -ProbarInicioYDetencion`.
