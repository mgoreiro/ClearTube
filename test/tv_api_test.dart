// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'package:cleartube/tv_api.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _shortcut(String name, String id, [String? params]) => {
      'tileRenderer': {
        'header': {
          'tileHeaderRenderer': {
            'thumbnailOverlays': [
              {
                'tileMetadataRenderer': {'title': {'simpleText': name}},
              },
            ],
          },
        },
        'onSelectCommand': {
          'browseEndpoint': {'browseId': id, if (params != null) 'params': params},
        },
        'contentId': id,
        'contentType': 'TILE_CONTENT_TYPE_CHANNEL',
      },
    };

void main() {
  test('los accesos directos de la Biblioteca conservan nombre y destino', () {
    final page = TvApi.parseForTest({
      'items': [
        _shortcut('Historial', 'FEhistory'),
        _shortcut('Ver más tarde', 'FEmy_youtube', 'cAc%3D'),
      ],
    });
    expect(page.videos.map((v) => v.title), ['Historial', 'Ver más tarde']);
    expect(page.videos.every((v) => v.kind == 'shortcut'), isTrue);
    expect(page.videos[1].id, 'FEmy_youtube');
    expect(page.videos[1].params, 'cAc=', reason: 'los params llegan codificados como URL');
    expect(page.videos[0].params, isNull);
  });

  test('un canal de verdad sigue siendo un canal', () {
    final page = TvApi.parseForTest({
      'items': [
        {
          'tileRenderer': {
            'metadata': {
              'tileMetadataRenderer': {'title': {'simpleText': 'Mi canal'}},
            },
            'contentId': 'UCabcdefghijklmnopqrstuv',
            'contentType': 'TILE_CONTENT_TYPE_CHANNEL',
          },
        },
      ],
    });
    expect(page.videos.single.kind, 'channel');
    expect(page.videos.single.title, 'Mi canal');
  });

  test('pestaña de canal sin title usa la etiqueta de accesibilidad', () {
    final page = TvApi.parseForTest({
      'tabs': [
        {
          'tabRenderer': {
            'thumbnail': {'thumbnails': [{'url': 'https://x/a.jpg'}]},
            'accessibility': {'accessibilityData': {'label': 'Canal Ejemplo'}},
          }
        }
      ]
    });
    expect(page.tabs.single.title, 'Canal Ejemplo');
  });
}
