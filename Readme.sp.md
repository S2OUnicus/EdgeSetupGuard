[English](Readme.md) | [日本語](Readme.ja.md) | [中文](Readme.zh.md) | [한국어](Readme.kr.md) | [Español](Readme.sp.md)

# Edge Setup Guard

**Nombre japonés:** Edge 自動セットアップ監視ガード  
**Versión:** 1.0.1  
**Autor:** [@S2OUnicus](https://github.com/S2OUnicus)

Utilidad PowerShell para Windows 11 que bloquea la configuración automática no deseada del navegador Edge mediante varias capas independientes y mantiene el estado seleccionado con un Watchdog. También integra inicialización, comprobación de estado, retirada selectiva, recuperación de emergencia e instalación de arranque de Chromium sin usar un navegador.

## Entorno compatible

- Windows 11
- Windows PowerShell 5.1 o posterior
- Privilegios de administrador para operaciones que cambian el sistema
- Los cmdlet de AppLocker solo son necesarios al usar esa capa
- Las capas de Firewall usan los cmdlet de Windows Defender Firewall
- Internet solo es necesario para la descarga opcional de Chromium

El script principal se guarda con UTF-8 BOM y CRLF para mejorar la compatibilidad con Windows PowerShell 5.1.

## Uso

### Antes de la primera ejecución: política de `.ps1`

Algunos sistemas bloquean los scripts PowerShell antes de que el proyecto pueda iniciarse. Es una política de ejecución del sistema operativo, no un fallo de Edge Setup Guard.

Permitir scripts solo en el proceso actual:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

Quitar la marca de bloqueo del archivo descargado:

```powershell
Unblock-File -LiteralPath ".\Edge-Install-Blocker.ps1"
```

Ejecutar una sola vez con Bypass:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\Edge-Install-Blocker.ps1"
```

Si `MachinePolicy` o `UserPolicy` está impuesto por una organización, Process puede no sustituirlo.

Si el script no tiene privilegios de administrador, muestra la ventana UAC normal y, tras la aprobación del usuario, vuelve a iniciarse con elevación. No evita UAC.

### Inicio normal

```powershell
.\Edge-Install-Blocker.ps1
```

Sin parámetros se abre el índice interactivo.

## Índice

1. Idioma
2. Inicializar
3. Bloquear todo — perfil máximo
4. Comprobar estado
5. Aplicar reglas de bloqueo
6. Retirar reglas de bloqueo
7. Explicación de reglas
8. Ayuda de comandos
9. Instalar Chromium
0. Salir

Tras completar una operación se vuelve al índice, salvo que se elija Salir.

### Idiomas

Japonés, inglés, chino, coreano, francés, alemán, español y cingalés. El idioma inicial sigue la interfaz del sistema cuando se reconoce; de lo contrario usa inglés. La selección se guarda.

## Diseño de bloqueo

### Protección base

“Aplicar reglas” y “perfil máximo” aplican primero:

- Bloqueo de la política de instalación Stable
- Bloqueo de la política de actualización Stable
- Reglas Firewall de salida para `msedge.exe`
- Cierre de procesos Edge activos

### Reglas opcionales

#### 1. AppLocker (`EnableAppLockerBlock`)

Bloquea las rutas ejecutables de Edge.

Seguridad de v1.0.1:

- No modifica automáticamente reglas AppLocker ajenas al proyecto
- Solo reconoce como propias las reglas actuales y nombres heredados conocidos
- Incluye una regla compatible que permite todas las aplicaciones empaquetadas firmadas
- Comprueba esa regla antes de aplicar la política
- Verifica previamente que `cmd.exe`, PowerShell clásico, `reg.exe` y Explorer no queden bloqueados
- Guarda una línea base del AppLocker local cuando es posible

#### 2. Bloqueo estricto del Updater compartido (`StrictSharedUpdaterBlock`)

Desactiva servicios y tareas detectados, bloquea ejecutables y destinos de actualización y detiene comprobaciones periódicas.

**Impacto:** puede afectar a WebView2 Runtime y a aplicaciones que utilicen el mismo mecanismo de actualización.

#### 3. Aceptación del impacto (`AcceptSharedUpdaterImpact`)

Guarda que el usuario acepta dicho impacto. Sin esta aceptación no se aplica el bloqueo estricto. Por sí sola no bloquea software.

#### 4. Eliminar Edge existente (`AutoRemoveEdge`)

Busca el`setup.exe`local y prueba una eliminación a nivel de sistema. No se garantiza en todas las configuraciones.

### Perfil máximo

Activa la protección base, las cuatro opciones y Watchdog. Revise antes el impacto del bloqueo estricto.

## Watchdog

Salvo que se use`-NoWatchdog`, guarda una copia del script en:

```text
C:\ProgramData\S2O\EdgeInstallBlocker\
```

y registra dos tareas SYSTEM: al arrancar Windows y cada hora. Solo reaplica los estados guardados como activos.

## Retirar reglas

1. `DisableAppLockerBlock`
2. `DisableStrictSharedUpdaterBlock`
3. `ForbidAcceptSharedUpdaterImpact`
4. `InstallEdge` — abre la pantalla de búsqueda/instalación de Edge en Store

Retirar la aceptación también elimina el bloqueo estricto si está activo. Abrir Store no instala Edge automáticamente.

## Inicialización

Retira reglas del proyecto, restaura el estado previo cuando existe línea base y elimina Watchdog y configuración actual.

**La inicialización no instala Edge automáticamente.**

Servicios o tareas del Updater creados después de la línea base tampoco se dejan deshabilitados por el proyecto: los nuevos servicios vuelven a Manual y las nuevas tareas se habilitan.

## Estado

```powershell
.\Edge-Install-Blocker.ps1 -Mode Status
```

Muestra protección base, AppLocker, bloqueo estricto, aceptación, eliminación automática y Watchdog.

## Chromium

La opción “Instalar Chromium” está destinada a equipos sin navegador utilizable.

```text
https://download-chromium.appspot.com/
```

La descarga se realiza directamente, sin abrir el navegador del sistema.

1. Descargar, extraer, crear acceso directo y ejecutar
2. Solo descargar
3. Especificar rutas
0. Volver

Por defecto usa Downloads para la descarga, Documents como base y`Documents\Chromium`como destino. Crea`Chromium.lnk`en el escritorio. Una carpeta existente se mueve antes a una copia de seguridad con fecha y hora.

La fuente proporciona una instantánea Chromium de desarrollo, no una versión estable, y puede ser inestable. Chromium no se incluye en el repositorio ni en el ZIP y conserva sus propias licencias.

## Comandos

```text
-Mode Menu|Apply|Remove|Max|Initialize|Status|Explain|Help|Enforce
-Language auto|en|ja|zh|ko|fr|de|es|si
```

Aplicación:

```text
-EnableAppLockerBlock
-StrictSharedUpdaterBlock
-AcceptSharedUpdaterImpact
-AutoRemoveEdge
-NoWatchdog
```

Retirada:

```text
-DisableAppLockerBlock
-DisableStrictSharedUpdaterBlock
-ForbidAcceptSharedUpdaterImpact
-InstallEdge
```

Ejemplos:

```powershell
.\Edge-Install-Blocker.ps1
.\Edge-Install-Blocker.ps1 -Mode Status
.\Edge-Install-Blocker.ps1 -Mode Max
.\Edge-Install-Blocker.ps1 -Mode Apply -EnableAppLockerBlock
.\Edge-Install-Blocker.ps1 -Mode Apply -StrictSharedUpdaterBlock -AcceptSharedUpdaterImpact
.\Edge-Install-Blocker.ps1 -Mode Remove -DisableAppLockerBlock
.\Edge-Install-Blocker.ps1 -Mode Initialize
```

## Datos de ejecución

```text
C:\ProgramData\S2O\EdgeInstallBlocker\
```

Contiene línea base, línea base AppLocker, configuración, copia del script Watchdog y registro.

## Emergencia

- **Una compilación antigua con AppLocker bloquea Bloc de notas, Store, Calculadora o algunas rutas de PowerShell con un mensaje del administrador del sistema:** [Emergencia 0x01](Doc/Emergence/0x01.sp.md) — [BAT de recuperación automática](Doc/Emergence/0x01-Fix.bat)

v1.0.1 rediseña la parte AppLocker para evitar este fallo.

## Historial

[Changelog.md](Changelog.md) | [Changelog.ja.md](Changelog.ja.md)

## Licencia

Los archivos creados por el proyecto se publican bajo **CC BY-SA 4.0**. Consulte [LICENSE](LICENSE) y [LICENSE.ja](LICENSE.ja).

Chromium descargado no forma parte de la distribución y no está cubierto por la licencia del proyecto.

## Autor

[@S2OUnicus](https://github.com/S2OUnicus)
