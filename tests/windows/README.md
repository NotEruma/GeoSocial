# Pruebas de GeoSocial para Windows

Estas pruebas están separadas de los datos de la aplicación. No importan información censal/EIC ni eliminan la base de datos.

## 1. Validar el paquete antes de instalar

Desde PowerShell, en la raíz del proyecto:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\tests\windows\Validar-Paquete.ps1
```

El validador es de solo lectura. Comprueba archivos del runtime, sintaxis de los scripts PowerShell mediante el parser de Windows, ausencia de secretos locales y una prueba de importación del Python incluido.

Para omitir únicamente la prueba de importación Python:

```powershell
.\tests\windows\Validar-Paquete.ps1 -OmitirPruebaPython
```

## 2. Verificar una instalación ya realizada

```powershell
.\tests\windows\Verificar-Instalacion.ps1
```

Comprueba el marcador, estado `DatabaseReady`, clúster PostgreSQL, archivos necesarios y tareas programadas. No muestra el contenido de `.env` ni del respaldo de credenciales.

## 3. Prueba opcional de inicio, conexión y detención

```powershell
.\tests\windows\Verificar-Instalacion.ps1 -ProbarInicioYDetencion
```

Esta modalidad pide escribir `PROBAR INICIO Y DETENCION`, inicia temporalmente GeoSocial, comprueba HTTP y PostGIS con el usuario de aplicación, y solicita la detención de ambos servicios. No borra ni importa datos.

## 4. Pruebas estáticas portables

Con Python 3.10 o posterior:

```powershell
python -m unittest discover -s tests -v
```

Estas pruebas verifican contratos básicos del paquete y no sustituyen la prueba de ejecución en Windows.
