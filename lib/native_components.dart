// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

/// Componentes que NO son paquetes Dart pero se distribuyen con la app.
/// (nombre, versión, licencia, enlace, para qué sirve). Los paquetes Dart están
/// en `dependencies.g.dart` (generado).
const nativeComponents = <(String, String, String, String, String)>[
  (
    'mpv (libmpv)',
    'git 652a1dd (2023-09-24)',
    'LGPL-2.1-or-later',
    'https://mpv.io',
    'Reproductor de vídeo. Compilación sin GPL (-Dgpl=false), cargada como DLL.',
  ),
  (
    'FFmpeg (libav*)',
    'incluido en libmpv',
    'LGPL-3.0-or-later',
    'https://ffmpeg.org',
    'Descodificación de vídeo y audio y red. Compilado con --disable-gpl.',
  ),
  (
    'libass y otras librerías de libmpv',
    'incluidas en libmpv',
    'ISC y otras (ver la compilación)',
    'https://github.com/media-kit/libmpv-win32-video-build',
    'Subtítulos y otras librerías enlazadas en la DLL. Código y scripts de la compilación en este enlace.',
  ),
  (
    'curl',
    '8.24.0_5 (win64-mingw)',
    'curl (tipo MIT/X)',
    'https://curl.se',
    'Todas las peticiones a YouTube y la descarga de vídeo. Se distribuye curl.exe junto a la app.',
  ),
  (
    'LibreSSL',
    '4.4.1 (dentro de curl.exe)',
    'ISC y OpenSSL/SSLeay',
    'https://www.libressl.org',
    'TLS de curl.exe.',
  ),
  (
    'ANGLE (libEGL, libGLESv2)',
    '1.0.1 (paquete de media_kit)',
    'BSD-3-Clause',
    'https://chromium.googlesource.com/angle/angle',
    'Capa gráfica OpenGL ES para dibujar el vídeo en Windows.',
  ),
  (
    'SwiftShader (vk_swiftshader) y cargador Vulkan',
    'incluidos con ANGLE',
    'Apache-2.0',
    'https://github.com/google/swiftshader',
    'Respaldo gráfico por software.',
  ),
  (
    'zlib',
    'incluido con ANGLE',
    'Zlib',
    'https://zlib.net',
    'Compresión.',
  ),
  (
    'Microsoft D3DCompiler',
    '47',
    'Redistribuible de Microsoft (no es de código abierto)',
    'https://learn.microsoft.com/windows/win32/direct3dtools/d3dcompiler',
    'Compilador de shaders de DirectX, redistribuible junto a la app.',
  ),
  (
    'Runtime de Microsoft Visual C++ (msvcp140, vcruntime140…)',
    '14.44 (Visual Studio 2022)',
    'Redistribuible de Microsoft (no es de código abierto)',
    'https://learn.microsoft.com/cpp/windows/redistributing-visual-cpp-files',
    'Biblioteca de ejecución de C++, desplegada junto a la app por el instalador.',
  ),
  (
    'Motor y framework de Flutter',
    '3.50.4',
    'BSD-3-Clause',
    'https://flutter.dev',
    'Interfaz de la aplicación.',
  ),
  (
    'Dart SDK',
    '3.14.4',
    'BSD-3-Clause',
    'https://dart.dev',
    'Lenguaje y entorno de ejecución.',
  ),
];

/// Servicios externos que usa la app (no se distribuyen con ella).
const externalServices = <(String, String, String)>[
  (
    'SponsorBlock',
    'https://sponsor.ajay.app',
    'Los datos de tramos patrocinados son de la comunidad de SponsorBlock, '
        'bajo licencia CC BY-NC-SA 4.0 (uso no comercial, con atribución).',
  ),
  (
    'YouTube',
    'https://www.youtube.com',
    'ClearTube no está afiliado ni respaldado por YouTube ni Google. YouTube es '
        'una marca de Google LLC. Úsalo respetando sus condiciones de servicio.',
  ),
];
