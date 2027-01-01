// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Datos del equipo para elegir una calidad de vídeo por defecto razonable.
class SystemInfo {
  /// Memoria física total en bytes (solo Windows; null si no se puede saber).
  static int? totalRamBytes() {
    if (!Platform.isWindows) return null;
    final p = calloc<Uint8>(64); // MEMORYSTATUSEX
    try {
      p.cast<Uint32>().value = 64; // dwLength
      final fn = DynamicLibrary.open('kernel32.dll')
          .lookupFunction<Int32 Function(Pointer<Uint8>), int Function(Pointer<Uint8>)>('GlobalMemoryStatusEx');
      if (fn(p) == 0) return null;
      return p.cast<Uint64>()[1]; // ullTotalPhys (desplazamiento 8)
    } catch (_) {
      return null;
    } finally {
      calloc.free(p);
    }
  }

  /// Altura de vídeo por defecto según el equipo. Medido en un portátil con
  /// 4 GB de RAM: 1080p ≈ 120–145 % de un núcleo, 720p ≈ 80 %, 480p ≈ 33 %
  /// (con descodificación por hardware), y con poca RAM el sistema paginaba a
  /// disco y la reproducción se cortaba.
  ///
  /// - ≤ 2,5 GiB de RAM → 480p
  /// - ≤ 4,5 GiB de RAM, o pantalla de menos de 1080 px de alto → 720p
  /// - en otro caso, o si no se sabe nada → 1080p
  static int recommendedHeight({int? ramBytes, double? screenHeightPx}) {
    const gib = 1024 * 1024 * 1024;
    if (ramBytes != null && ramBytes <= 2.5 * gib) return 480;
    if (ramBytes != null && ramBytes <= 4.5 * gib) return 720;
    if (screenHeightPx != null && screenHeightPx < 1079) return 720;
    return 1080;
  }
}
