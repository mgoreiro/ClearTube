// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'package:cleartube/search_api.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> video(String id, {String? length, String? views, bool live = false, Object? when = 'hace 1 día'}) => {
      'videoRenderer': {
        'videoId': id,
        'title': {'runs': [{'text': 'Título '}, {'text': id}]},
        'ownerText': {'runs': [{'text': 'Canal'}]},
        'thumbnail': {'thumbnails': [{'url': '//i.ytimg.com/a.jpg'}, {'url': 'https://i.ytimg.com/b.jpg'}]},
        if (length != null) 'lengthText': {'simpleText': length},
        if (views != null) 'viewCountText': {'simpleText': views},
        if (when != null) 'publishedTimeText': {'simpleText': when},
        if (live) 'thumbnailOverlays': [{'thumbnailOverlayTimeStatusRenderer': {'style': 'LIVE'}}],
      }
    };

void main() {
  test('lee vídeos aunque haya secciones desconocidas y datos que faltan', () {
    final hits = SearchApi.parse({
      'contents': [
        {
          'itemSectionRenderer': {
            'contents': [
              video('aaa', length: '3:12', views: '5 mil visualizaciones'),
              {'newsShelfRenderer': {'contents': [{'extraño': 1}]}}, // lo que rompía youtube_explode
              {'shelfRenderer': {'content': {'verticalListRenderer': {'items': [video('bbb', length: '10:00', when: null)]}}}},
              video('aaa', length: '3:12'), // repetido
              video('ccc', live: true, when: 'Streamed hace 3 meses'),
              {'videoRenderer': {'titulo': 'sin id'}},
            ]
          }
        }
      ]
    });
    expect(hits.map((h) => h.id), ['aaa', 'bbb', 'ccc']);
    expect(hits[0].title, 'Título aaa');
    expect(hits[0].info, '5 mil visualizaciones · hace 1 día');
    expect(hits[0].thumbnail, 'https://i.ytimg.com/b.jpg');
    expect(hits[1].info, isNull);
    expect(hits[2].duration, 'directo');
    expect(hits[2].info, 'Streamed hace 3 meses');
  });

  test('una respuesta vacía no da error', () {
    expect(SearchApi.parse({}), isEmpty);
  });
}
