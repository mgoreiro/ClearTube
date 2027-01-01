// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

/// Un vídeo de los resultados de búsqueda.
class SearchHit {
  SearchHit({
    required this.id,
    required this.title,
    this.channel,
    this.thumbnail,
    this.duration,
    this.info,
  });

  final String id;
  final String title;
  final String? channel;
  final String? thumbnail;

  /// Duración como la muestra YouTube ("12:34"); null en directos.
  final String? duration;

  /// "12 K visualizaciones · hace 2 días".
  final String? info;
}

/// Lectura tolerante de la respuesta de `youtubei/v1/search`.
///
/// `youtube_explode_dart` se caía con ciertas búsquedas (secciones de noticias,
/// fechas como «Streamed…»): aquí se recorre el JSON y se toman solo los
/// `videoRenderer`, ignorando todo lo que no se reconoce.
class SearchApi {
  static const url = 'https://www.youtube.com/youtubei/v1/search?prettyPrint=false';

  static Map<String, dynamic> requestBody(String query) => {
        'context': {
          'client': {
            'clientName': 'WEB',
            'clientVersion': '2.20260101.00.00',
            'hl': 'es',
            'gl': 'ES',
          },
        },
        'query': query,
      };

  static List<SearchHit> parse(Map<String, dynamic> root) {
    final hits = <SearchHit>[];
    final seen = <String>{};

    String? text(dynamic t) {
      if (t is! Map) return null;
      if (t['simpleText'] is String) return t['simpleText'] as String;
      final runs = t['runs'];
      if (runs is List) {
        return runs.map((r) => r is Map ? (r['text'] ?? '') : '').join();
      }
      return null;
    }

    String? thumb(dynamic t) {
      final list = t is Map ? t['thumbnails'] : null;
      if (list is! List || list.isEmpty) return null;
      final last = list.last;
      var u = last is Map ? last['url'] as String? : null;
      if (u != null && u.startsWith('//')) u = 'https:$u';
      return u;
    }

    void walk(dynamic n) {
      if (n is Map) {
        final v = n['videoRenderer'];
        if (v is Map && v['videoId'] is String) {
          final id = v['videoId'] as String;
          if (seen.add(id)) {
            final views = text(v['viewCountText']);
            final when = text(v['publishedTimeText']);
            hits.add(SearchHit(
              id: id,
              title: text(v['title']) ?? '',
              channel: text(v['ownerText']) ?? text(v['longBylineText']) ?? text(v['shortBylineText']),
              thumbnail: thumb(v['thumbnail']),
              duration: text(v['lengthText']) ?? (_isLive(v) ? 'directo' : null),
              info: [if (views != null) views, if (when != null) when].join(' · ').ifEmpty,
            ));
          }
          return;
        }
        for (final c in n.values) {
          walk(c);
        }
      } else if (n is List) {
        for (final c in n) {
          walk(c);
        }
      }
    }

    walk(root);
    return hits;
  }
}

bool _isLive(Map v) {
  final overlays = v['thumbnailOverlays'];
  if (overlays is! List) return false;
  return overlays.any((o) => o is Map && o['thumbnailOverlayTimeStatusRenderer']?['style'] == 'LIVE');
}

extension on String {
  String? get ifEmpty => isEmpty ? null : this;
}
