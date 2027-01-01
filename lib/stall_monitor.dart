// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

/// Detecta cortes repetidos de reproducción (mpv entra en «buffering» una y
/// otra vez) para decidir si conviene bajar la calidad.
///
/// Lógica pura, sin dependencias de Flutter, para poder probarla.
class StallMonitor {
  StallMonitor({
    this.window = const Duration(seconds: 60),
    this.threshold = 3,
  });

  /// Ventana en la que se cuentan los cortes.
  final Duration window;

  /// Cortes dentro de la ventana a partir de los cuales se recomienda bajar.
  final int threshold;

  final _times = <DateTime>[];
  DateTime? _quietUntil;

  /// Ignora los cortes hasta dentro de [d]: tras abrir un vídeo, un salto de
  /// posición, reanudar o cambiar de calidad, mpv se para a cargar y es normal.
  void quiet(DateTime now, Duration d) {
    final until = now.add(d);
    if (_quietUntil == null || until.isAfter(_quietUntil!)) _quietUntil = until;
    _times.clear();
  }

  /// Se llama cada vez que mpv empieza a cargar («buffering = true»).
  /// Devuelve `true` si hay que bajar la calidad.
  bool onBuffering(DateTime now, {required bool playing}) {
    if (!playing) return false;
    if (_quietUntil != null && now.isBefore(_quietUntil!)) return false;
    _times
      ..add(now)
      ..removeWhere((t) => now.difference(t) > window);
    if (_times.length < threshold) return false;
    _times.clear();
    return true;
  }

  /// Siguiente calidad por debajo de [current] entre [available], sin bajar de
  /// [floor]. Null si no hay una mejor opción.
  static int? nextLower(int current, Iterable<int> available, {int floor = 360}) {
    final lower = available.where((h) => h < current && h >= floor).toList()..sort();
    return lower.isEmpty ? null : lower.last;
  }
}
