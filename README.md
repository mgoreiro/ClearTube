# ClearTube

Cliente de YouTube sin anuncios para escritorio (Flutter + libmpv), pensado para
poder portarse a iOS más adelante.

Funciona obteniendo directamente las URLs de vídeo y audio, sin pasar por el
reproductor de YouTube, así que los anuncios nunca llegan a pedirse.

## Estado

**Versión 2.0.0.** Funciona en Windows (hay instalador). Linux, macOS e iOS están
configurados en el proyecto pero no se han compilado ni probado: las versiones
de macOS y Linux llegarán más adelante.

- Buscar o pegar un enlace (`watch`, `youtu.be`, `shorts`, `embed`, `music.`)
- Reproducción con libmpv, vídeo y audio separados, hasta 2160p
- Calidad por defecto según el equipo (720p con 4 GB de RAM o menos, o pantalla de menos de 1080 px; 480p con 2,5 GB o menos; 1080p en el resto) hasta que elijas una.
- Atajos de teclado en toda la ventana (espacio, J/L, flechas, M, F, N/P), reanudar donde lo dejaste y cola de reproducción: al terminar sigue con el siguiente de la lista.
- Si la reproducción se corta varias veces seguidas, baja sola un escalón de calidad (y lo avisa); al minimizar la ventana se detiene la descodificación del vídeo y el audio sigue.
- Selector de calidad que conserva la posición; pista de audio original
- SponsorBlock: salta patrocinios, autopromoción y peticiones de suscripción
- Inicio de sesión (código de dispositivo): Inicio, Suscripciones, Historial,
  Biblioteca, listas y canales. La reproducción es siempre anónima.
- Ventanas de Configuración (cliente de YouTube, intro, actualizaciones), Ayuda y
  Acerca de (con todas las dependencias, sus enlaces y licencias)
- La app recuerda entre ejecuciones el volumen, la calidad elegida y la ventana
  (tamaño, posición y si estaba maximizada)
- Abre en Inicio cuando hay sesión iniciada; intro con logo y una frase hablada
  (desactivable en Configuración)
- Botón del bicho → *Informar de un problema…*: prepara una incidencia en GitHub
  con el vídeo en reproducción y las últimas líneas del log (ver más abajo)

Limitaciones conocidas: las cuentas de marca (canales con cuenta propia) no están
implementadas, solo la cuenta personal; a veces el servidor de vídeo rechaza una petición y el
arranque tarda 10–20 s (ver el documento de VPN); el almacén seguro del token
solo está hecho para Windows.

## Instalación (Windows)

Descarga `ClearTube-2.0.0-setup.exe` desde la sección
[Releases](https://github.com/mgoreiro/ClearTube/releases) y ejecútalo. No
necesita permisos de administrador. Windows puede mostrar el aviso de
SmartScreen porque el instalador no está firmado: «Más información» → «Ejecutar
de todas formas».

## ⚠️ VPN

**Con una VPN activa YouTube bloquea las peticiones** ("Sign in to confirm
you're not a bot"). Hay que excluir de la VPN `cleartube.exe` y `curl.exe`.
Detalles, pruebas y qué no está comprobado en
[docs/VPN-y-bloqueo-de-bots.md](docs/VPN-y-bloqueo-de-bots.md).

## Desarrollo (Windows)

Requisitos: Flutter estable y Visual Studio Build Tools 2022 con la carga
"Desarrollo para el escritorio con C++". Activar el *Modo de desarrollador* de
Windows (los plugins usan enlaces simbólicos).

```powershell
flutter run -d windows
```

Si `flutter run` falla con errores de `notifyListeners`/`Matrix4` dentro del SDK,
es una caché corrupta: `flutter clean` y recompilar.

## Log y diagnóstico

La app escribe un log con acciones del usuario, clases, métodos (entrada, salida
y duración), llamadas de red, mensajes de mpv y errores con su traza:

```
%APPDATA%\dev.cleartube\cleartube\logs\cleartube.log     (rota a 3 archivos de 1 MB)
```

Desde la app: icono del bicho → *Informar de un problema…* / *Copiar diagnóstico* /
*Abrir carpeta de logs*.

**Informar de un problema.** Muestra qué se va a enviar y pide una descripción y,
opcionalmente, un contacto. Con **Enviar** abre en tu navegador el formulario de
«nueva incidencia» de este repositorio ya relleno (vídeo en reproducción, versión,
sistema, cliente de YouTube y las últimas líneas del log) y copia el log
completo al portapapeles; la incidencia la confirmas tú en GitHub con tu cuenta.
ClearTube **no envía nada por su cuenta** ni lleva ninguna clave de GitHub. Lo
que publiques en una incidencia es público, también el contacto.

- **Privacidad:** nunca se escriben tokens, cabeceras `Authorization`, cookies ni
  la query de las URLs de vídeo (lleva firma e IP). Todo pasa por `redact()` en
  `lib/log_util.dart`, con tests en `test/redact_test.dart`. Si añades un dato
  sensible nuevo, añádelo ahí.
- **Qué hay al arrancar:** sistema, ruta del ejecutable, qué `curl` se usa y qué
  adaptadores de red hay activos (para detectar una VPN).

### Autoprueba sin tocar la interfaz

```powershell
cleartube.exe --play=<id o enlace> --mpv-log=trace --quit-after=25
```

| Opción | Qué hace |
|---|---|
| `--play=` | Reproduce al arrancar. |
| `--mpv-log=` | `error`, `warn`, `info` (por defecto), `v`, `debug`, `trace`. En `trace` se ven las cabeceras HTTP que manda mpv. |
| `--quit-after=` | Cierra la app pasados N segundos. |
| `--client=` | `visionos` (por defecto) o `vr` (Android VR), para comparar cómo se comporta YouTube. |
| `--no-proxy` | mpv descarga directamente, sin el proxy local. |

Después se lee el log. Es la forma rápida de reproducir un fallo.

## Estructura

| Archivo | Qué hace |
|---|---|
| `lib/extractor.dart` | Pide a YouTube las URLs de vídeo (cliente `visionos` de yt-dlp + `visitorData`). Lo más frágil del proyecto. |
| `lib/search_api.dart` | Búsqueda propia (InnerTube `search`) con lectura tolerante del resultado. |
| `lib/curl_client.dart` | Cliente HTTP basado en `curl`; YouTube bloquea el de `dart:io`. |
| `lib/sponsorblock.dart` | API de SponsorBlock (solo envía un prefijo del hash del id). |
| `lib/main.dart` | Interfaz, reproductor y opciones de línea de comandos. |
| `lib/intro.dart` | Logotipo (dibujado en código) e intro al abrir; el audio está en `assets/intro.wav`. |
| `lib/bug_report.dart` | Ventana «Informar de un problema» y construcción del texto de la incidencia (con `redact()`). |
| `lib/window_state.dart` | Guarda y restaura tamaño, posición y maximizado de la ventana (`window.json`). |
| `lib/changelog.dart` | Lee `CHANGELOG.md` (incluido en la app) y muestra el «Registro de cambios» de «Acerca de». |
| `lib/resume_store.dart` | Recuerda por dónde ibas en cada vídeo (`resume.json`, solo en local). |
| `lib/play_queue.dart` | Cola de reproducción: la lista de la que se eligió el vídeo. |
| `lib/stall_monitor.dart` | Detecta cortes repetidos y elige la calidad inferior. |
| `lib/system_info.dart` | RAM del equipo y calidad de vídeo recomendada. |
| `lib/settings.dart` | Ajustes (`settings.json`): cliente, actualizaciones, intro, volumen y calidad preferida. |
| `lib/updater.dart`, `lib/update_ui.dart` | Actualización desde las Releases de GitHub (ver más abajo). |
| `lib/auth.dart`, `lib/secure_token_store.dart` | Login por código de dispositivo (como SmartTube). El token se guarda cifrado con DPAPI en Windows; en macOS/Linux/iOS está **pendiente** el almacén seguro (hoy sin cifrar). Cerrar sesión revoca el token en Google. |
| `lib/tv_api.dart` | Inicio, Suscripciones (cada canal es una pestaña), Historial y Biblioteca con la sesión iniciada, con paginación. Solo datos de la cuenta: **la reproducción sigue siendo anónima**. |
| `lib/media_proxy.dart` | Proxy local con curl para la descarga (ver docs/VPN-y-bloqueo-de-bots.md). |
| `lib/app_log.dart`, `lib/log_util.dart` | Log a archivo; `log_util` es Dart puro (usable desde `tool/` con `dart run`). |
| `third_party/curl/` | `curl` empaquetado y su licencia. |

## Cuando deja de funcionar

1. Descarta la VPN (ver documento anterior).
2. Compara con yt-dlp: `yt-dlp -v -F <url>` indica qué cliente usa.
3. Copia la definición de ese cliente desde
   `yt_dlp/extractor/youtube/_base.py` a `lib/extractor.dart`.

## Datos que guarda la app

En `%APPDATA%\dev.cleartube\cleartube\` (Windows): `settings.json` (ajustes,
volumen y calidad), `window.json` (ventana), `resume.json` (por dónde ibas en cada vídeo: solo
el identificador y el minuto, nunca sale del equipo), `session.bin` (permiso de la cuenta,
cifrado con DPAPI) y la carpeta `logs`. Desinstalar ofrece borrarlos.

## Actualizaciones

ClearTube (Windows) consulta al arrancar la última Release de este repositorio
(`api.github.com`; esa petición muestra tu IP a GitHub, como cualquier visita web)
y, si hay una versión nueva, ofrece instalarla. Antes de ejecutar el instalador
descargado se comprueba su SHA-256 contra el que publica GitHub y solo se aceptan
descargas de `github.com/mgoreiro/ClearTube`. Limitación: el instalador no está
firmado con certificado, así que esa comprobación protege de descargas corruptas,
no de alguien que controlara la cuenta de GitHub.

Se desactiva en **Configuración → Buscar actualizaciones al iniciar**; también
puedes buscar a mano en **Acerca de → Buscar actualizaciones**, o arrancar con
`--no-update-check`.

## Licencia

ClearTube es software libre bajo la **GNU GPL 3.0 o posterior**
(`GPL-3.0-or-later`): texto completo en [LICENSE](LICENSE). Por qué esa licencia
es compatible con todo lo que se distribuye, y sus límites (App Store de iOS),
en [docs/LICENCIAS.md](docs/LICENCIAS.md).

Los componentes de terceros (libmpv/FFmpeg, curl, LibreSSL, ANGLE, Flutter y los
87 paquetes Dart) mantienen sus propias licencias; la lista completa con
enlaces está en [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) y dentro de la
app (Acerca de → Dependencias y licencias).

No se ha copiado código de SmartTube (GPL-3): solo se estudió cómo funciona la
API de YouTube. ClearTube no está afiliado ni respaldado por YouTube ni Google.
