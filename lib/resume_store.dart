// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';

/// Recuerda, vídeo a vídeo, por dónde ibas para poder continuar al volver.
/// Todo queda en local (`resume.json`): solo el identificador del vídeo y el
/// minuto; nada se envía a ningún sitio.
class ResumeStore {
  ResumeStore(this._file);

  static final _log = Logger('Reanudar');

  /// Máximo de vídeos recordados; al pasarse se olvidan los más antiguos.
  static const maxEntries = 200;

  /// No se guarda hasta haber visto esto (evita recordar un clic de prueba).
  static const minPosition = Duration(seconds: 15);

  /// Si faltan menos de esto, se da por visto y se olvida.
  static const finishedMargin = Duration(seconds: 30);

  /// Los vídeos de menos de esto no se recuerdan.
  static const minDuration = Duration(seconds: 60);

  final Future<File> Function() _file;
  final _map = <String, _Entry>{};
  var _loaded = false;

  /// ¿Vale la pena recordar esta posición?
  static bool shouldRemember(Duration position, Duration duration) =>
      duration >= minDuration && position >= minPosition && duration - position > finishedMargin;

  /// ¿El vídeo está prácticamente terminado?
  static bool isFinished(Duration position, Duration duration) =>
      duration > Duration.zero && duration - position <= finishedMargin;

  Future<void> load() async {
    try {
      final f = await _file();
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString());
        if (j is Map) {
          for (final e in j.entries) {
            final v = e.value;
            if (v is Map && v['pos'] is int && v['at'] is int) {
              _map[e.key as String] = _Entry(v['pos'] as int, v['at'] as int);
            }
          }
        }
      }
    } catch (e) {
      _log.warning('No se pudo leer resume.json (se empieza de cero): $e');
    }
    _loaded = true;
  }

  /// Posición guardada de [videoId], si la hay.
  Duration? positionFor(String videoId) {
    final e = _map[videoId];
    return e == null ? null : Duration(seconds: e.pos);
  }

  /// Guarda la posición (o la olvida si no procede, por ejemplo si ya acabó).
  Future<void> update(String videoId, Duration position, Duration duration) async {
    if (!_loaded) return;
    if (isFinished(position, duration)) {
      await forget(videoId);
      return;
    }
    if (!shouldRemember(position, duration)) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final old = _map[videoId];
    // Sin cambios apreciables no se reescribe el archivo.
    if (old != null && (old.pos - position.inSeconds).abs() < 5) return;
    _map[videoId] = _Entry(position.inSeconds, now);
    _trim();
    await _save();
  }

  Future<void> forget(String videoId) async {
    if (_map.remove(videoId) != null) await _save();
  }

  void _trim() {
    if (_map.length <= maxEntries) return;
    final byAge = _map.entries.toList()..sort((a, b) => a.value.at.compareTo(b.value.at));
    for (final e in byAge.take(_map.length - maxEntries)) {
      _map.remove(e.key);
    }
  }

  Future<void> _save() async {
    try {
      final f = await _file();
      await f.parent.create(recursive: true);
      await f.writeAsString(jsonEncode({
        for (final e in _map.entries) e.key: {'pos': e.value.pos, 'at': e.value.at},
      }));
    } catch (e) {
      _log.warning('No se pudo guardar resume.json: $e');
    }
  }
}

class _Entry {
  _Entry(this.pos, this.at);
  final int pos; // segundos
  final int at; // época en ms (para olvidar lo más antiguo)
}
