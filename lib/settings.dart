// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path_provider/path_provider.dart';

import 'extractor.dart';

/// Ajustes de la app, guardados en `settings.json` (carpeta de datos de la app).
/// No contiene secretos: el token de la cuenta va aparte y cifrado.
class AppSettings {
  static final _log = Logger('Ajustes');

  /// Clientes de YouTube entre los que se puede elegir para reproducir.
  static const clients = {
    'visionos': (
      'visionOS (recomendado)',
      'El que usa yt-dlp. Es el que mejor se ha comportado en las pruebas.',
    ),
    'vr': (
      'Android VR',
      'Alternativa si visionOS deja de funcionar. En las pruebas dio más '
          'errores 403 y arranques más lentos.',
    ),
  };

  String client = 'visionos';

  /// Consultar al arrancar si hay una versión nueva (una petición a GitHub).
  bool checkUpdates = true;

  /// Al terminar un vídeo, seguir con el siguiente de la lista.
  bool autoplayNext = true;

  /// Intro con logo y voz al abrir la app.
  bool showIntro = true;

  /// Volumen del reproductor (0–100).
  double volume = 100;

  /// Altura de vídeo preferida (p. ej. 1080).
  int preferredHeight = 1080;

  /// `true` cuando el usuario eligió la calidad a mano. Mientras sea `false`,
  /// la app usa la que recomienda el equipo (RAM y pantalla).
  bool qualityChosen = false;

  /// Versión que el usuario eligió no volver a ofrecer.
  String? skippedVersion;

  Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}settings.json');
  }

  Future<void> load() async {
    try {
      final f = await _file();
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        final c = j['client'] as String?;
        if (c != null && clients.containsKey(c)) client = c;
        checkUpdates = (j['checkUpdates'] as bool?) ?? true;
        showIntro = (j['showIntro'] as bool?) ?? true;
        autoplayNext = (j['autoplayNext'] as bool?) ?? true;
        final vol = j['volume'];
        if (vol is num && vol.isFinite) volume = vol.toDouble().clamp(0, 100);
        final ph = j['preferredHeight'];
        if (ph is int && ph >= 100 && ph <= 4320) preferredHeight = ph;
        // Ajustes de la 1.2.0 sin la marca: una altura distinta de 1080 solo
        // pudo salir de una elección del usuario; 1080 era el valor de fábrica.
        qualityChosen = (j['qualityChosen'] as bool?) ?? (ph is int && ph != 1080);
        skippedVersion = j['skippedVersion'] as String?;
      }
      _log.info('Ajustes cargados: cliente=$client');
    } catch (e) {
      _log.warning('No se pudieron leer los ajustes (se usan los de fábrica): $e');
    }
    Extractor.client = client;
  }

  Future<void> save() async {
    Extractor.client = client;
    try {
      final f = await _file();
      await f.parent.create(recursive: true);
      await f.writeAsString(jsonEncode({
        'client': client,
        'checkUpdates': checkUpdates,
        'showIntro': showIntro,
        'autoplayNext': autoplayNext,
        'volume': volume,
        'preferredHeight': preferredHeight,
        'qualityChosen': qualityChosen,
        if (skippedVersion != null) 'skippedVersion': skippedVersion,
      }));
      _log.info('Ajustes guardados: cliente=$client');
    } catch (e) {
      _log.warning('No se pudieron guardar los ajustes: $e');
    }
  }
}
