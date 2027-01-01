// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

/// Un tramo del vídeo que SponsorBlock propone saltar.
class SkipSegment {
  SkipSegment(this.start, this.end, this.category);

  final Duration start;
  final Duration end;
  final String category;

  /// Nombre legible para mostrar al usuario.
  String get label => switch (category) {
        'sponsor' => 'patrocinio',
        'selfpromo' => 'autopromoción',
        'interaction' => 'petición de suscripción',
        'intro' => 'intro',
        'outro' => 'cierre',
        _ => category,
      };
}

/// Cliente de la API pública de SponsorBlock (https://sponsor.ajay.app).
///
/// Privacidad: no se envía el id del vídeo, solo los 4 primeros caracteres de
/// su hash SHA-256; el servidor devuelve los segmentos de todos los vídeos que
/// comparten ese prefijo y aquí se filtra el que interesa.
class SponsorBlock {
  SponsorBlock([http.Client? client]) : _http = client ?? http.Client();

  final http.Client _http;

  /// Categorías que se saltan solas. Intro y cierre se dejan: suelen ser contenido deseado.
  static const categories = ['sponsor', 'selfpromo', 'interaction'];

  Future<List<SkipSegment>> segments(String videoId) async {
    final prefix = sha256.convert(utf8.encode(videoId)).toString().substring(0, 4);
    final uri = Uri.https('sponsor.ajay.app', '/api/skipSegments/$prefix', {
      'categories': jsonEncode(categories),
      'actionTypes': jsonEncode(['skip']),
    });
    final r = await _http.get(uri).timeout(const Duration(seconds: 8));
    if (r.statusCode == 404) return []; // Ningún vídeo con ese prefijo.
    if (r.statusCode != 200) {
      throw http.ClientException('SponsorBlock HTTP ${r.statusCode}', uri);
    }

    final list = jsonDecode(r.body) as List;
    final entry = list.cast<Map<String, dynamic>>().where((e) => e['videoID'] == videoId);
    final result = <SkipSegment>[];
    for (final e in entry) {
      for (final s in (e['segments'] as List).cast<Map<String, dynamic>>()) {
        final range = (s['segment'] as List).cast<num>();
        result.add(SkipSegment(
          Duration(milliseconds: (range[0] * 1000).round()),
          Duration(milliseconds: (range[1] * 1000).round()),
          s['category'] as String,
        ));
      }
    }
    result.removeWhere((s) => s.end - s.start < const Duration(milliseconds: 500));
    result.sort((a, b) => a.start.compareTo(b.start));
    return result;
  }

  void dispose() => _http.close();
}
