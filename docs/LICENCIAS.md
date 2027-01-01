# Licencias: por qué GPL-3.0-or-later y qué implica

Análisis hecho el 2026-12-31 sobre la compilación real que se distribuye. No es
asesoramiento jurídico; es el razonamiento técnico detrás de la decisión.

## Decisión

ClearTube se publica bajo **GNU GPL 3.0 o posterior** (`GPL-3.0-or-later`).
Texto en [`LICENSE`](../LICENSE). El copyright del código propio es de su autor
(Miguel González Oreiro).

## ¿Se incumple algo con GPL? No

### 1. Componentes que se distribuyen y su compatibilidad

| Componente | Licencia | ¿Compatible con GPL-3.0+? |
|---|---|---|
| **libmpv** (mpv) | LGPL-2.1+ — la DLL se compiló con `-Dgpl=false` (verificado en la cadena de compilación incrustada en `libmpv-2.dll`) | Sí |
| **FFmpeg** (dentro de libmpv) | LGPL-3.0+ — compilado con `--enable-version3 --disable-gpl` (la DLL lo declara: «libavcodec license: LGPL version 3 or later») | Sí. LGPL-3 se puede combinar con GPL-3 |
| curl | licencia curl (tipo MIT/X) | Sí |
| LibreSSL (dentro de `curl.exe`) | ISC + OpenSSL/SSLeay | Sí (es un programa aparte que se ejecuta como proceso) |
| ANGLE, SwiftShader, Vulkan loader, zlib | BSD-3 / Apache-2.0 / Zlib | Sí (Apache-2.0 es compatible con GPL **v3**, no con GPL v2) |
| Flutter / Dart | BSD-3-Clause | Sí |
| 87 paquetes Dart (`media_kit`, `youtube_explode_dart`, `http`…) | 56 BSD-3, 28 MIT, 2 Apache-2.0, 1 MPL-2.0 | Sí. El MPL-2.0 (`dbus`, solo Linux) es compatible por su sección 3.3 |
| Voz de la intro (`assets/intro.wav`) | Sintetizada con Piper (MIT) y la voz `en_US-ljspeech-high`, entrenada con LJ Speech (dominio público). Solo se distribuye el audio | Sí. Se descartó la voz de Windows (Zira): no hay permiso claro para redistribuir su audio |
| Logotipo e icono | Obra propia del autor, bajo la misma licencia que el código | Sí |
| Microsoft D3DCompiler 47 | Redistribuible de Microsoft (no libre) | Se distribuye como DLL de sistema/redistribuible, no forma parte del código. Es lo único no libre del paquete |

La lista exacta de paquetes se genera con `dart run tool/gen_dependencies.dart`
y la comprueba un test.

### 2. SmartTube

SmartTube es GPL-3. **No se ha copiado código suyo.** Se leyó para entender qué
peticiones hace a YouTube (nombres de endpoints, forma de las respuestas); el
código de ClearTube (parser, cliente, interfaz) es propio y está escrito en otro
lenguaje (Dart frente a Java/Kotlin). Los identificadores públicos del cliente
OAuth «TV» que aparecen en `lib/auth.dart` son valores publicados por YouTube
para sus apps de televisión y los usa cualquier cliente compatible. Aun en el
peor caso, partir de una GPL-3 y publicar bajo GPL-3 no genera conflicto: es otra
razón para elegir esta licencia.

### 3. Obligaciones que se cumplen (LGPL de libmpv/FFmpeg)

- **Enlace dinámico y sustituible:** libmpv va como DLL independiente
  (`libmpv-2.dll`); el usuario puede reemplazarla por otra versión compatible.
- **Textos de licencia:** LGPL-2.1 y LGPL-3.0 se incluyen en la app
  (`third_party/licenses/`) y en el instalador.
- **Código fuente de la DLL:** la compilación procede de
  <https://github.com/media-kit/libmpv-win32-video-build> (release
  `2023-09-24`, mpv `652a1dd`). Ahí están los scripts y las versiones exactas de
  mpv, FFmpeg y el resto. Código de mpv: <https://github.com/mpv-player/mpv>;
  FFmpeg: <https://ffmpeg.org/download.html>. Si algún día desapareciera ese
  repositorio, quien distribuya ClearTube debe poder ofrecer el código
  correspondiente: no se modifican esas librerías.
- **curl.exe:** binario sin modificar de <https://curl.se/windows/>
  (8.24.0_5); código en <https://curl.se/download.html>.

## Límites y avisos

1. **iOS / App Store de Apple.** Las condiciones de la App Store son
   incompatibles con la GPL (caso VLC, 2011): añaden restricciones que la GPL no
   permite. Con GPL-3 el port de iOS tendría que repartirse fuera de la App
   Store (AltStore, sideload, TestFlight no cuenta como solución general).
   Si algún día se quiere la App Store, las opciones son: (a) relicenciar el
   código propio (solo es posible si **todo** el código es del autor: por eso no
   hay que aceptar contribuciones ajenas sin un acuerdo de cesión o CLA) y
   revisar libmpv (LGPL + App Store es discutible); o (b) mantener GPL y no
   publicar en la App Store.
2. **Copyleft:** quien redistribuya ClearTube modificado debe hacerlo bajo
   GPL-3.0+ y ofrecer su código fuente. No es un defecto; es lo que se pretende.
3. **SponsorBlock.** Los datos de segmentos son CC BY-NC-SA 4.0: uso no
   comercial y con atribución (aparece en «Acerca de»). Vender ClearTube
   incumpliría esa condición de los datos, aunque la GPL lo permita para el
   código.
4. **YouTube.** Esto es aparte de la licencia de software: las condiciones de
   servicio de YouTube restringen acceder a sus vídeos por medios no
   autorizados y evitar la publicidad. ClearTube no está afiliado ni respaldado
   por YouTube/Google y el uso es responsabilidad de quien lo use. YouTube es una
   marca de Google LLC.
5. **Informes de problemas.** La ventana «Informar de un problema» solo abre
   el navegador con un texto preparado (texto del log sin tokens ni
   direcciones firmadas); no hay cuenta ni clave de GitHub en la app. El
   contenido publicado en una incidencia es público y queda bajo las
   condiciones de GitHub.
6. **Sin garantía.** La GPL ya lo declara; se repite en «Acerca de».

## Si se añade una dependencia

1. `flutter pub add ...` y `dart run tool/gen_dependencies.dart`.
2. Si sale `REVISAR`, mira su licencia a mano y añade el caso en `_override` del
   generador.
3. Comprueba la compatibilidad con GPL-3.0+ (evita GPL-2.0-only, licencias con
   cláusula de publicidad, «non-commercial», etc.).
4. Si no es un paquete Dart, añádelo a `lib/native_components.dart` y a
   `THIRD_PARTY_NOTICES.md`.
