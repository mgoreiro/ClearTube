# VPN y bloqueo de bots de YouTube

> Léelo antes de depurar "no reproduce". Casi todos los fallos de extracción
> que hemos tenido fueron esto, y el síntoma engaña.

## Síntoma

La búsqueda funciona, pero al abrir un vídeo la barra de estado dice:

```
Error al reproducir: Bad state: YouTube no permite reproducirlo (LOGIN_REQUIRED):
Sign in to confirm you're not a bot
```

También puede verse como 403 al descargar el vídeo, o pantalla negra.

## Regla práctica

**Con una VPN activa, ClearTube no funciona salvo que excluyas de la VPN los
programas de la app.** No es un fallo del código: con la VPN activa, yt-dlp
(la referencia de la comunidad) falla exactamente igual.

## Qué hay que excluir de la VPN

Excluir **por aplicación** (*split tunneling* por programa) estos ejecutables:

| Programa | Por qué |
|---|---|
| `cleartube.exe` | Descarga el vídeo (libmpv). |
| `curl.exe` (el que va junto a `cleartube.exe`; en desarrollo también `C:\Windows\System32\curl.exe`) | Pide a YouTube la URL del vídeo. |
| `yt-dlp.exe` | Solo en desarrollo, para comparar. No hace falta a un usuario final. |

> **Ojo: la exclusión es por ruta.** La app usa el `curl.exe` que lleva junto a
> su ejecutable, así que cada copia distinta de la app necesita su propia
> excepción. En desarrollo, la compilación de depuración está en
> `...\ClearTube\build\windows\x64\runner\Debug\` (`cleartube.exe` y `curl.exe`);
> si mueves o recompilas en otra carpeta, hay que volver a añadirlos.
> Para un distribuible esto es una carga para el usuario; ver "Ideas" abajo.

**Los dos primeros tienen que salir por la misma ruta de red.** YouTube ata cada
URL de vídeo a la IP que la pidió (parámetro `ip=` de googlevideo). Si `curl`
la pide fuera de la VPN y `cleartube.exe` la descarga dentro, o al revés, el
servidor responde **403**.

Si tu VPN solo permite excepciones por dominio y no por programa, hay que
excluir como mínimo `youtube.com` y `googlevideo.com`. **No está verificado**
que eso baste; la vía comprobada es la exclusión por programa.

## Por qué ocurre

Hay tres causas distintas que producen el mismo mensaje. Conviene no
confundirlas:

1. **IP de VPN marcada como sospechosa.** Las IP de VPN las comparte mucha gente
   y YouTube las trata como bots. Confirmado: con la VPN apagada, yt-dlp
   resolvió 6/6 vídeos; con ella activa, 1/6 (solo Rick Astley, que está muy
   cacheado y suele pasar).
2. **Huella del cliente HTTP.** YouTube distingue el cliente por su TLS/HTTP.
   La misma petición, con los mismos datos, funcionó con `curl` y dio bloqueo
   con el cliente HTTP de Dart (`dart:io`). Por eso la app usa `curl` en
   escritorio (`lib/curl_client.dart`). Comprobado 2026-12-31.
3. **Falta de `visitorData`.** Sin ese identificador de visitante, el cliente
   `visionos` recibe el bloqueo aunque la IP sea buena. La app lo extrae de la
   página del vídeo (`lib/extractor.dart`).

## Qué se probó y el resultado (2026-12-31)

| Prueba | Resultado |
|---|---|
| yt-dlp con VPN activa | 1/6 vídeos |
| yt-dlp sin VPN | 6/6 |
| Extractor Dart (`dart:io`) sin VPN, sin `visitorData` | falla (bloqueo y 403) |
| Misma petición con `curl` del sistema | OK |
| Misma petición con `curl` 8.24.0 empaquetado (LibreSSL), con excepción de VPN | 4/4 OK |
| Mismo `curl` empaquetado, **sin** excepción de VPN | 0/3 (`LOGIN_REQUIRED`) |
| App con excepciones de VPN para `cleartube.exe` y `curl.exe` | 4/4 resuelven |

La penúltima fila es la clave: **el mismo binario pasa o falla según salga o no
por la VPN**, así que el motor TLS (LibreSSL frente a Schannel de Windows) no
era el problema.

## Cómo comprobar rápido si es la VPN

1. Con la VPN activa, ejecuta:
   ```powershell
   yt-dlp.exe -F "https://www.youtube.com/watch?v=<id>"
   ```
   (solo en la máquina de desarrollo). Si yt-dlp también dice "Sign in to
   confirm you're not a bot", no es un fallo de ClearTube.
2. Apaga la VPN y repítelo. Si ahora funciona, es la VPN.
3. Si funciona sin VPN pero la app falla, entonces sí hay que mirar el código:
   compara con lo que usa yt-dlp en ese momento (ver abajo).

## Cómo leer un fallo en el log

El log (ver README) separa las dos mitades, y eso es lo que permite distinguir
las causas:

| Qué ves en el log | Significado |
|---|---|
| `playabilityStatus: LOGIN_REQUIRED` o `YouTube rechaza el vídeo` | La petición de la URL fue bloqueada: VPN o huella del cliente. |
| `playabilityStatus: OK` y `Streams: vídeo [...]`, pero luego `[ffmpeg] https: HTTP error 403 Forbidden` | La URL se obtuvo bien y **mpv la descarga desde otra IP**: típico de VPN con `curl` excluido y `cleartube.exe` no (o al revés). Mira la línea `Red · Adaptadores activos (tras error de mpv)`. |
| `Failed to open ... googlevideo.com/videoplayback?<redactado>` | Lo mismo que lo anterior, visto desde mpv. |

Descartado con pruebas (2026-12-31), para no repetirlo: el `User-Agent` de mpv,
el tipo de rango (`bytes=0-` abierto) y IPv4/IPv6 (en la máquina de desarrollo no
hay IPv6). Con la VPN desconectada, mpv recibió `206 Partial Content` y reprodujo
a 1080p con audio.

## 403 intermitente de googlevideo (sin VPN) — MITIGADO, NO ELIMINADO

2026-12-31, VPN apagada, `playabilityStatus: OK`: googlevideo responde 403 a
parte de las descargas, en rachas de minutos. Son respuestas explícitas del
servidor (`Server: gvs 1.0`), no cortes de red.

Medido (mismo vídeo, ejecuciones sin interfaz con `--play`):

| Configuración | Reproducen | A la primera |
|---|---|---|
| mpv directo, HTTP/1.1 | ~70-85 % | — |
| Proxy con curl, `--http1.1`, trozos y reintentos | 15/20 | — |
| **Proxy con curl en HTTP/2 + `visionos` (actual)** | **15/15** | 10/15 |
| Proxy en HTTP/2 + `android_vr` (`--client=vr`) | 15/15 | 0/15 (más 403) |

Lo que se ha descartado: User-Agent, cabeceras, `Icy-MetaData`, rango abierto o
acotado, IPv4/IPv6, URL nueva, esperar. Lo que parece pesar: **HTTP/1.1 recibe
más 403 que HTTP/2** (la sonda de diagnóstico, en HTTP/2, recibía siempre 206).
No está demostrado como causa: las tandas son pequeñas.

Qué hay montado: `lib/media_proxy.dart` (proxy local con curl, trozos de 1 MiB,
reintentos con espera creciente alternando el nodo principal y el de `mn`) y,
encima, el reintento de `_openWithRetry` con URL nueva. Con eso, arrancar un
vídeo tarda a veces 10-20 s.

Ideas sin probar: que mpv use HTTP/2 sin proxy (su ffmpeg no lo soporta), otra
red, probar a distintas horas, más muestras para confirmar lo de HTTP/2.

## Trampas al depurar

- **Las sondas de desarrollo se contradicen entre sí.** Un script ejecutado con
  `dart.exe` sale por la VPN (no está en la excepción) mientras que `curl.exe`
  sale por fuera. Resultado: la URL se resuelve bien y la descarga de prueba da
  403. Es un artefacto de la sonda, no de la app.
- **El problema es intermitente.** Que funcione una vez no demuestra nada; prueba
  varios vídeos distintos. Un día, con el cliente de Dart, los primeros vídeos
  de cada ejecución pasaban y los siguientes fallaban. Se resolvió cambiando a
  `curl` (causa 2), pero no se llegó a demostrar si influyó también el volumen
  de peticiones; por prudencia, espacia las pruebas automáticas.
- **No es sustituible por login.** El inicio de sesión estilo TV
  (`lib/auth.dart`) cambió el error pero no consiguió reproducir los vídeos
  bloqueados.

## Qué NO está comprobado

- Que la exclusión **por dominio** (`youtube.com` + `googlevideo.com`) funcione.
- Cómo se comporta con otras VPN distintas de Avast SecureLine (la usada aquí).
- macOS y Linux: no se ha compilado ni probado allí.
- iOS: no se puede lanzar `curl`; habrá que usar un cliente nativo
  (`cupertino_http`). Sin probar.

## Si deja de funcionar sin VPN

El cliente `visionos` está copiado de yt-dlp y es lo más probable que se rompa.
Mira qué cliente usa yt-dlp hoy (`yt-dlp -v -F <url>` imprime
`Downloading <cliente> player API JSON`) y busca su definición en
`yt_dlp/extractor/youtube/_base.py`.

## Ideas para que el usuario final no tenga que configurar nada

Sin implementar, de menos a más trabajo:

1. **Detectar la VPN y avisar** en la propia app (ya se muestra un aviso cuando
   YouTube responde `LOGIN_REQUIRED`).
2. **Hacer todo el tráfico desde un solo proceso** (`cleartube.exe`) para que
   solo haya una excepción que añadir: enlazar libcurl por FFI en vez de lanzar
   `curl.exe`. Quita también la dependencia de un binario aparte.
3. **Documentar las excepciones por dominio** si se llega a verificar que
   `youtube.com` + `googlevideo.com` bastan.
