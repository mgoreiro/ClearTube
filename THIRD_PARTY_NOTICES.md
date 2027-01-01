# Avisos de terceros

ClearTube es `GPL-3.0-or-later` (ver [LICENSE](LICENSE)). Este archivo lista lo que
se distribuye junto a él, con su licencia y enlace. Se regenera desde
`lib/native_components.dart` y `lib/dependencies.g.dart`; la misma información
está en la app (Acerca de → Dependencias y licencias). Análisis de
compatibilidad en [docs/LICENCIAS.md](docs/LICENCIAS.md).

## Componentes nativos

| Componente | Versión | Licencia | Enlace | Para qué |
|---|---|---|---|---|
| mpv (libmpv) | git 652a1dd (2023-09-24) | LGPL-2.1-or-later | <https://mpv.io> | Reproductor de vídeo. Compilación sin GPL (-Dgpl=false), cargada como DLL. |
| FFmpeg (libav*) | incluido en libmpv | LGPL-3.0-or-later | <https://ffmpeg.org> | Descodificación de vídeo y audio y red. Compilado con --disable-gpl. |
| libass y otras librerías de libmpv | incluidas en libmpv | ISC y otras (ver la compilación) | <https://github.com/media-kit/libmpv-win32-video-build> | Subtítulos y otras librerías enlazadas en la DLL. Código y scripts de la compilación en este enlace. |
| curl | 8.24.0_5 (win64-mingw) | curl (tipo MIT/X) | <https://curl.se> | Todas las peticiones a YouTube y la descarga de vídeo. Se distribuye curl.exe junto a la app. |
| LibreSSL | 4.4.1 (dentro de curl.exe) | ISC y OpenSSL/SSLeay | <https://www.libressl.org> | TLS de curl.exe. |
| ANGLE (libEGL, libGLESv2) | 1.0.1 (paquete de media_kit) | BSD-3-Clause | <https://chromium.googlesource.com/angle/angle> | Capa gráfica OpenGL ES para dibujar el vídeo en Windows. |
| SwiftShader (vk_swiftshader) y cargador Vulkan | incluidos con ANGLE | Apache-2.0 | <https://github.com/google/swiftshader> | Respaldo gráfico por software. |
| zlib | incluido con ANGLE | Zlib | <https://zlib.net> | Compresión. |
| Microsoft D3DCompiler | 47 | Redistribuible de Microsoft (no es de código abierto) | <https://learn.microsoft.com/windows/win32/direct3dtools/d3dcompiler> | Compilador de shaders de DirectX, redistribuible junto a la app. |
| Runtime de Microsoft Visual C++ (msvcp140, vcruntime140…) | 14.44 (Visual Studio 2022) | Redistribuible de Microsoft (no es de código abierto) | <https://learn.microsoft.com/cpp/windows/redistributing-visual-cpp-files> | Biblioteca de ejecución de C++, desplegada junto a la app por el instalador. |
| Motor y framework de Flutter | 3.50.4 | BSD-3-Clause | <https://flutter.dev> | Interfaz de la aplicación. |
| Dart SDK | 3.14.4 | BSD-3-Clause | <https://dart.dev> | Lenguaje y entorno de ejecución. |

Textos completos: `LICENSE` (GPL-3.0), `third_party/licenses/LGPL-2.1.txt`,
`third_party/licenses/LGPL-3.0.txt`, `third_party/licenses/LibreSSL-COPYING.txt`,
`third_party/curl/COPYING.txt`.

**Código fuente de libmpv/FFmpeg (LGPL):** la DLL se obtiene sin modificar de
<https://github.com/media-kit/libmpv-win32-video-build> (release `2023-09-24`);
mpv: <https://github.com/mpv-player/mpv>; FFmpeg: <https://ffmpeg.org/download.html>.
Para usar otra versión basta con sustituir `libmpv-2.dll` en la carpeta de
instalación.

## Recursos incluidos

- **Voz de la intro** (`assets/intro.wav`): sintetizada con [Piper](https://github.com/rhasspy/piper) (MIT) y la voz `en_US-ljspeech-high`, entrenada con el conjunto LJ Speech (<https://keithito.com/LJ-Speech-Dataset/>), de dominio público. Solo se distribuye el audio resultante.

## Servicios externos (no se distribuyen)

- **SponsorBlock** (<https://sponsor.ajay.app>): datos CC BY-NC-SA 4.0, uso no comercial con atribución.
- **YouTube** (<https://www.youtube.com>): marca de Google LLC; ClearTube no está afiliado ni respaldado por YouTube o Google.

## Paquetes Dart (87)

| Paquete | Versión | Licencia | Enlace |
|---|---|---|---|
| archive | 4.8.3 | MIT | <https://github.com/brendan-duncan/archive> |
| args | 2.7.0 | BSD-3-Clause | <https://github.com/dart-lang/core/tree/main/pkgs/args> |
| async | 2.13.1 | BSD-3-Clause | <https://github.com/dart-lang/core/tree/main/pkgs/async> |
| characters | 1.4.1 | BSD-3-Clause | <https://github.com/dart-lang/core/tree/main/pkgs/characters> |
| cli_util | 0.6.2 | BSD-3-Clause | <https://github.com/dart-lang/tools/tree/main/pkgs/cli_util> |
| clock | 1.1.3 | Apache-2.0 | <https://github.com/dart-lang/tools/tree/main/pkgs/clock> |
| code_assets | 2.2.0 | BSD-3-Clause | <https://github.com/dart-lang/native/tree/main/pkgs/code_assets> |
| collection | 1.19.1 | BSD-3-Clause | <https://github.com/dart-lang/core/tree/main/pkgs/collection> |
| crypto | 3.0.8 | BSD-3-Clause | <https://github.com/dart-lang/core/tree/main/pkgs/crypto> |
| csslib | 1.0.2 | BSD-3-Clause | <https://github.com/dart-lang/tools/tree/main/pkgs/csslib> |
| cupertino_icons | 1.0.9 | MIT | <https://github.com/flutter/packages/tree/main/third_party/packages/cupertino_icons> |
| cupertino_ui | 1.1.8 | BSD-3-Clause | <https://github.com/flutter/packages/tree/main/packages/cupertino_ui> |
| dbus | 0.8.1 | MPL-2.0 | <https://github.com/canonical/dbus.dart> |
| ffi | 2.2.0 | BSD-3-Clause | <https://github.com/dart-lang/native/tree/main/pkgs/ffi> |
| ffi_leak_tracker | 0.1.2 | BSD-3-Clause | <https://github.com/halildurmus/win32/tree/main/packages/ffi_leak_tracker> |
| fixnum | 1.1.1 | BSD-3-Clause | <https://github.com/dart-lang/core/tree/main/pkgs/fixnum> |
| flutter | 0.0.0 | BSD-3-Clause | <https://flutter.dev> |
| flutter_localizations | 0.0.0 | BSD-3-Clause | <https://flutter.dev> |
| flutter_web_plugins | 0.0.0 | BSD-3-Clause | <https://flutter.dev> |
| freezed_annotation | 3.1.0 | MIT | <https://github.com/rrousselGit/freezed> |
| hooks | 2.2.0 | BSD-3-Clause | <https://github.com/dart-lang/native/tree/main/pkgs/hooks> |
| html | 0.15.8 | MIT | <https://github.com/dart-lang/tools/tree/main/pkgs/html> |
| http | 1.7.0 | BSD-3-Clause | <https://github.com/dart-lang/http/tree/master/pkgs/http> |
| http_parser | 4.1.3 | BSD-3-Clause | <https://github.com/dart-lang/http/tree/master/pkgs/http_parser> |
| image | 4.15.1 | MIT | <https://github.com/brendan-duncan/image> |
| intl | 0.20.3 | BSD-3-Clause | <https://github.com/dart-lang/i18n/tree/main/pkgs/intl> |
| jni | 1.3.0 | BSD-3-Clause | <https://github.com/dart-lang/native/tree/main/pkgs/jni> |
| jni_flutter | 1.1.1 | BSD-3-Clause | <https://github.com/dart-lang/native/tree/main/pkgs/jni_flutter> |
| jni_util | 1.0.1 | BSD-3-Clause | <https://github.com/dart-lang/native/tree/main/pkgs/jni_util> |
| json_annotation | 4.12.0 | BSD-3-Clause | <https://github.com/google/json_serializable.dart/tree/master/json_annotation> |
| listen | 1.0.1 | BSD-3-Clause | <https://github.com/flutter/core-packages/tree/main/packages/listen> |
| logging | 1.3.0 | BSD-3-Clause | <https://github.com/dart-lang/core/tree/main/pkgs/logging> |
| material_color_utilities | 0.13.0 | Apache-2.0 | <https://github.com/material-foundation/material-color-utilities/tree/main/dart> |
| material_ui | 1.14.0 | BSD-3-Clause | <https://github.com/flutter/packages/tree/main/packages/material_ui> |
| media_kit | 1.2.6 | MIT | <https://github.com/media-kit/media-kit> |
| media_kit_libs_android_video | 1.3.8 | MIT | <https://github.com/media-kit/media-kit.git> |
| media_kit_libs_ios_video | 1.1.4 | MIT | <https://github.com/media-kit/media-kit.git> |
| media_kit_libs_linux | 1.2.1 | MIT | <https://github.com/media-kit/media-kit.git> |
| media_kit_libs_macos_video | 1.1.4 | MIT | <https://github.com/media-kit/media-kit.git> |
| media_kit_libs_video | 1.0.7 | MIT | <https://github.com/media-kit/media-kit.git> |
| media_kit_libs_windows_video | 1.0.11 | MIT | <https://github.com/media-kit/media-kit.git> |
| media_kit_video | 2.0.1 | MIT | <https://github.com/media-kit/media-kit> |
| meta | 1.19.0 | BSD-3-Clause | <https://github.com/dart-lang/sdk/tree/main/pkg/meta> |
| objective_c | 9.6.4 | BSD-3-Clause | <https://github.com/dart-lang/native/tree/main/pkgs/objective_c> |
| package_config | 3.0.0 | BSD-3-Clause | <https://github.com/dart-lang/tools/tree/main/pkgs/package_config> |
| package_info_plus | 10.2.2 | BSD-3-Clause | <https://github.com/fluttercommunity/plus_plugins> |
| package_info_plus_platform_interface | 4.1.0 | BSD-3-Clause | <https://github.com/fluttercommunity/plus_plugins> |
| path | 1.9.1 | BSD-3-Clause | <https://github.com/dart-lang/core/tree/main/pkgs/path> |
| path_provider | 2.1.7 | BSD-3-Clause | <https://github.com/flutter/packages/tree/main/packages/path_provider/path_provider> |
| path_provider_android | 2.3.2 | BSD-3-Clause | <https://github.com/flutter/packages/tree/main/packages/path_provider/path_provider_android> |
| path_provider_foundation | 2.6.1 | BSD-3-Clause | <https://github.com/flutter/packages/tree/main/packages/path_provider/path_provider_foundation> |
| path_provider_linux | 2.2.3 | BSD-3-Clause | <https://github.com/flutter/packages/tree/main/packages/path_provider/path_provider_linux> |
| path_provider_platform_interface | 2.1.3 | BSD-3-Clause | <https://github.com/flutter/packages/tree/main/packages/path_provider/path_provider_platform_interface> |
| path_provider_windows | 2.3.1 | BSD-3-Clause | <https://github.com/flutter/packages/tree/main/packages/path_provider/path_provider_windows> |
| petitparser | 7.4.0 | MIT | <https://petitparser.github.io> |
| platform | 3.2.0 | BSD-3-Clause | <https://github.com/dart-lang/core/tree/main/pkgs/platform> |
| plugin_platform_interface | 2.1.8 | BSD-3-Clause | <https://github.com/flutter/packages/tree/main/packages/plugin_platform_interface> |
| posix | 6.5.4 | MIT | <https://github.com/onepub-dev/dart_posix> |
| pub_semver | 2.2.1 | BSD-3-Clause | <https://github.com/dart-lang/tools/tree/main/pkgs/pub_semver> |
| record_use | 1.1.1 | BSD-3-Clause | <https://github.com/dart-lang/native/tree/main/pkgs/record_use> |
| safe_local_storage | 2.0.9 | MIT | <https://github.com/alexmercerind/safe_local_storage.git> |
| screen_retriever | 0.2.2 | MIT | <https://github.com/leanflutter/screen_retriever> |
| screen_retriever_linux | 0.2.2 | MIT | <https://github.com/leanflutter/screen_retriever/tree/main/packages/screen_retriever_linux> |
| screen_retriever_macos | 0.2.2 | MIT | <https://github.com/leanflutter/screen_retriever/tree/main/packages/screen_retriever_macos> |
| screen_retriever_platform_interface | 0.2.2 | MIT | <https://github.com/leanflutter/screen_retriever/blob/main/packages/screen_retriever_platform_interface> |
| screen_retriever_windows | 0.2.2 | MIT | <https://github.com/leanflutter/screen_retriever/tree/main/packages/screen_retriever_windows> |
| simple_sparse_list | 0.1.4 | BSD-3-Clause | <https://github.com/mezoni/simple_sparse_list> |
| sky_engine | 0.0.0 | BSD-3-Clause | <https://flutter.dev> |
| source_span | 1.10.2 | BSD-3-Clause | <https://github.com/dart-lang/tools/tree/main/pkgs/source_span> |
| string_scanner | 1.4.1 | BSD-3-Clause | <https://github.com/dart-lang/tools/tree/main/pkgs/string_scanner> |
| synchronized | 3.6.1+3 | MIT | <https://github.com/tekartik/synchronized.dart/tree/master/synchronized> |
| term_glyph | 1.2.2 | BSD-3-Clause | <https://github.com/dart-lang/tools/tree/main/pkgs/term_glyph> |
| typed_data | 1.4.0 | BSD-3-Clause | <https://github.com/dart-lang/core/tree/main/pkgs/typed_data> |
| unicode | 1.1.9 | BSD-3-Clause | <https://github.com/mezoni/unicode> |
| universal_platform | 1.1.0 | MIT | <https://github.com/gskinnerTeam/flutter-universal-platform> |
| uri_parser | 3.0.2 | MIT | <https://github.com/alexmercerind/uri_parser> |
| uuid | 4.7.0 | MIT | <https://github.com/Daegalus/dart-uuid> |
| vector_math | 2.4.3 | BSD-3-Clause | <https://github.com/flutter/core-packages/tree/main/packages/vector_math> |
| wakelock_plus | 1.8.2 | BSD-3-Clause | <https://github.com/fluttercommunity/wakelock_plus/tree/main/wakelock_plus> |
| wakelock_plus_platform_interface | 1.7.0 | BSD-3-Clause | <https://pub.dev/packages/wakelock_plus_platform_interface> |
| web | 1.1.2 | BSD-3-Clause | <https://github.com/dart-lang/web> |
| win32 | 6.4.0 | BSD-3-Clause | <https://win32.pub> |
| window_manager | 0.5.2 | MIT | <https://leanflutter.dev> |
| xdg_directories | 1.1.0 | BSD-3-Clause | <https://github.com/flutter/packages/tree/main/packages/xdg_directories> |
| xml | 6.6.1 | MIT | <https://github.com/renggli/dart-xml> |
| yaml | 3.1.4 | MIT | <https://github.com/dart-lang/tools/tree/main/pkgs/yaml> |
| youtube_explode_dart | 3.1.0 | BSD-3-Clause | <https://github.com/Hexer10/youtube_explode_dart> |
