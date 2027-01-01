// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import 'auth.dart';
import 'log_util.dart';

/// Un vídeo de una lista (inicio, suscripciones, historial...).
class VideoItem {
  VideoItem({
    this.kind = 'video',
    required this.id,
    required this.title,
    this.channel,
    this.info,
    this.thumbnail,
    this.duration,
    this.watchedPercent,
    this.params,
  });

  /// 'video', 'playlist', 'channel' o 'shortcut' (acceso directo a una sección de
  /// la cuenta, como Historial o Ver más tarde). En listas y canales, [id] es el de la
  /// lista o el del canal, no el de un vídeo.
  final String kind;
  final String id;
  final String title;
  final String? channel;

  /// Línea de visitas y antigüedad ("12 K visualizaciones · hace 2 días").
  final String? info;
  final String? thumbnail;
  final String? duration;

  /// Porcentaje ya visto (0-100), si YouTube lo indica.
  final int? watchedPercent;

  /// Parámetros extra del destino (p. ej. «Ver más tarde» es `FEmy_youtube` + params).
  final String? params;
}

/// Una pestaña de la navegación: en Suscripciones, cada canal es una pestaña.
class TvTab {
  TvTab({required this.title, required this.selected, this.continuation, this.thumbnail});

  final String title;
  final bool selected;
  final String? continuation;
  final String? thumbnail;
}

/// Una página de resultados: vídeos y el token para pedir la siguiente.
class TvPage {
  TvPage(this.videos, this.next, [this.tabs = const []]);

  final List<VideoItem> videos;
  final String? next;
  final List<TvTab> tabs;
}

/// Nombre y foto de una cuenta de YouTube.
class AccountProfile {
  AccountProfile({required this.name, this.byline, this.avatar});
  final String name;
  final String? byline;
  final String? avatar;
}

/// Consultas a YouTube con la sesión iniciada, como cliente "TV" (el único
/// que acepta el token del login por código; ver docs). Es lo mismo que hace
/// SmartTube en MediaServiceCore. La reproducción NO pasa por aquí: va por el
/// cliente anónimo del extractor.
class TvApi {
  TvApi(this._auth, this._http);

  static final _log = Logger('TvApi');

  final YtAuth _auth;
  final http.Client _http;

  static const _version = '7.20240724.13.00';
  static const _ua = 'Mozilla/5.0 (ChromiumStylePlatform) Cobalt/Version';
  static String _endpoint(String name) => 'https://www.youtube.com/youtubei/v1/$name?prettyPrint=false';

  // Identificadores de lo que se puede abrir.
  static const home = 'FEwhat_to_watch';
  static const subscriptions = 'FEsubscriptions';
  static const history = 'FEhistory';
  static const library = 'FElibrary';

  Future<Map<String, dynamic>> _post(Map<String, dynamic> extra, String what,
          {String endpoint = 'browse'}) =>
      _log.traced(endpoint, () async {
        final token = await _auth.accessToken();
        if (token == null) throw StateError('No has iniciado sesión');
        final r = await _http.post(
          Uri.parse(_endpoint(endpoint)),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
            'User-Agent': _ua,
            'X-Youtube-Client-Name': '7',
            'X-Youtube-Client-Version': _version,
          },
          body: jsonEncode({
            'context': {
              'client': {
                'clientName': 'TVHTML5',
                'clientVersion': _version,
                'hl': 'es',
                'gl': 'ES',
                'userAgent': _ua,
              },
            },
            ...extra,
          }),
        );
        if (r.statusCode != 200) {
          throw StateError('YouTube respondió ${r.statusCode} al pedir $what');
        }
        return jsonDecode(r.body) as Map<String, dynamic>;
      }, detail: what);

  /// Nombre y foto de la cuenta en uso (cuenta personal o canal de marca).
  /// Null si no se pudo averiguar: la app muestra entonces «Cuenta N».
  Future<AccountProfile?> accountProfile() async {
    Map<String, dynamic> root;
    try {
      root = await _post({
        'accountReadMask': {'returnOwner': true, 'returnBrandAccounts': true, 'returnPersonaAccounts': false},
      }, 'cuenta', endpoint: 'account/accounts_list');
    } catch (_) {
      // Por si el servidor no admite la máscara: se repite sin ella.
      try {
        root = await _post({}, 'cuenta', endpoint: 'account/accounts_list');
      } catch (e) {
        _log.warning('No se pudo pedir el perfil de la cuenta: $e');
        return null;
      }
    }
    final p = parseAccountProfile(root);
    if (p == null) {
      // Solo los nombres de los campos: el contenido lleva datos personales.
      _log.warning('No se reconoció la respuesta de cuentas; campos: ${_keyShape(root, 4)}');
    }
    return p;
  }

  /// Interpreta la respuesta de `account/accounts_list`: toma la cuenta marcada
  /// como seleccionada o, si ninguna lo está, la primera.
  static AccountProfile? parseAccountProfile(Map<String, dynamic> root) {
    final items = <Map>[];
    void walk(dynamic n) {
      if (n is Map) {
        final it = n['accountItem'];
        if (it is Map) items.add(it);
        n.values.forEach(walk);
      } else if (n is List) {
        n.forEach(walk);
      }
    }

    walk(root);
    if (items.isEmpty) return null;
    final chosen = items.firstWhere((i) => i['isSelected'] == true, orElse: () => items.first);
    final name = _text(chosen['accountName']);
    if (name == null || name.trim().isEmpty) return null;
    return AccountProfile(
      name: name.trim(),
      byline: _text(chosen['accountByline']),
      avatar: _lastThumb(chosen['accountPhoto']),
    );
  }

  /// Estructura (solo claves) de un JSON, hasta [depth] niveles; para el log.
  static String _keyShape(dynamic n, int depth) {
    if (depth == 0) return '…';
    if (n is Map) {
      return '{${n.entries.take(8).map((e) => '${e.key}:${_keyShape(e.value, depth - 1)}').join(',')}}';
    }
    if (n is List) return n.isEmpty ? '[]' : '[${_keyShape(n.first, depth - 1)}]';
    return '';
  }

  /// Primera página de una sección (Inicio, Historial...).
  Future<TvPage> section(String browseId, {String? params}) async =>
      _parse(await _post({'browseId': browseId, if (params != null) 'params': params}, browseId));

  /// Siguiente página, o contenido de una pestaña, a partir de su token.
  Future<TvPage> next(String continuation) async =>
      _parse(await _post({'continuation': continuation}, 'continuación'));

  // --- Parser --------------------------------------------------------------

  /// Solo para pruebas.
  static TvPage parseForTest(Map<String, dynamic> root) => _parse(root);

  static TvPage _parse(Map<String, dynamic> root) {
    final videos = <VideoItem>[];
    final tabs = <TvTab>[];
    String? next;

    void walk(dynamic n) {
      if (n is Map) {
        final tile = n['tileRenderer'];
        if (tile is Map) {
          final v = _tile(tile);
          if (v != null) videos.add(v);
          return; // dentro de un tile no hay más tiles
        }
        final tab = n['tabRenderer'];
        if (tab is Map) {
          var tabTitle = _text(tab['title']) ?? '';
          if (tabTitle.trim().isEmpty) tabTitle = _tabLabel(tab) ?? '';
          if (tabTitle.trim().isEmpty) {
            final raw = jsonEncode(tab);
            _log.info('Pestaña sin título: ${raw.length > 1200 ? raw.substring(0, 1200) : raw}');
          }
          tabs.add(TvTab(
            title: tabTitle,
            selected: tab['selected'] == true,
            continuation: _continuation(tab),
            thumbnail: _lastThumb(tab['thumbnail']),
          ));
          return;
        }
        final nc = n['nextContinuationData'];
        if (nc is Map && nc['continuation'] is String) next ??= nc['continuation'] as String;
        for (final v in n.values) {
          walk(v);
        }
      } else if (n is List) {
        for (final v in n) {
          walk(v);
        }
      }
    }

    walk(root);
    // En las listas con pestañas, el token de "siguiente" es el de la propia
    // pestaña; solo valen los nextContinuationData fuera de ellas.
    return TvPage(videos, next, tabs);
  }

  /// Nombre de una pestaña sin `title`: etiqueta de accesibilidad o cualquier
  /// texto/etiqueta que contenga (los canales suscritos solo llevan avatar).
  static String? _tabLabel(Map tab) {
    String? found;
    void walk(dynamic n) {
      if (found != null) return;
      if (n is Map) {
        for (final k in ['label', 'accessibilityText', 'contentDescription']) {
          final v = n[k];
          if (v is String && v.trim().isNotEmpty) {
            found = v.trim();
            return;
          }
        }
        for (final k in ['simpleText', 'runs']) {
          final t = _text({k: n[k]});
          if (t != null && t.trim().isNotEmpty) {
            found = t.trim();
            return;
          }
        }
        for (final e in n.entries) {
          if (e.key == 'endpoint' || e.key == 'reloadContinuationData') continue;
          walk(e.value);
        }
      } else if (n is List) {
        for (final v in n) {
          walk(v);
        }
      }
    }
    walk(tab);
    return found;
  }

  static String? _continuation(Map tab) {
    String? found;
    void walk(dynamic n) {
      if (found != null) return;
      if (n is Map) {
        final c = n['reloadContinuationData'] ?? n['nextContinuationData'];
        if (c is Map && c['continuation'] is String) {
          found = c['continuation'] as String;
          return;
        }
        n.values.forEach(walk);
      } else if (n is List) {
        n.forEach(walk);
      }
    }

    walk(tab['content']);
    return found;
  }

  static VideoItem? _tile(Map tile) {
    final type = '${tile['contentType'] ?? ''}';
    // En la Biblioteca, YouTube marca como «canal» los accesos directos a
    // secciones de la cuenta (Historial, Música...): su id es un browseId «FE…».
    final contentId = tile['contentId'] as String?;
    final kind = type.contains('PLAYLIST') || type.contains('MIX')
        ? 'playlist'
        : type.contains('CHANNEL')
            ? (contentId != null && contentId.startsWith('FE') ? 'shortcut' : 'channel')
            : (type.contains('VIDEO') || type.contains('SHORT'))
                ? 'video'
                : null;
    if (kind == null) {
      _log.fine('Tipo de elemento ignorado: $type');
      return null;
    }
    final id = tile['contentId'] as String? ??
        tile['onSelectCommand']?['watchEndpoint']?['videoId'] as String? ??
        tile['onSelectCommand']?['reelWatchEndpoint']?['videoId'] as String?;
    if (id == null) return null;

    final meta = tile['metadata']?['tileMetadataRenderer'];
    final header = tile['header']?['tileHeaderRenderer'];
    var title = _text(meta?['title']) ?? '';
    if (title.isEmpty) {
      // Accesos directos: el nombre va en una capa de la cabecera.
      for (final o in (header?['thumbnailOverlays'] as List? ?? const [])) {
        final t = _text(o['tileMetadataRenderer']?['title']);
        if (t != null && t.isNotEmpty) title = t;
      }
    }
    if (title.isEmpty) {
      var raw = jsonEncode(tile);
      if (raw.length > 1500) raw = raw.substring(0, 1500);
      _log.info('Elemento sin título ($type): $raw');
    }
    final lines = <String>[];
    for (final l in (meta?['lines'] as List? ?? const [])) {
      final items = l['lineRenderer']?['items'] as List? ?? const [];
      final parts = [
        for (final it in items)
          if (_text(it['lineItemRenderer']?['text']) != null) _text(it['lineItemRenderer']['text'])!,
      ];
      if (parts.isNotEmpty) lines.add(parts.join(' · '));
    }

    String? duration;
    int? watched;
    for (final o in (header?['thumbnailOverlays'] as List? ?? const [])) {
      final t = o['thumbnailOverlayTimeStatusRenderer'];
      if (t != null) duration = _text(t['text']);
      final p = o['thumbnailOverlayResumePlaybackRenderer'];
      if (p != null) watched = (p['percentDurationWatched'] as num?)?.toInt();
    }
    return VideoItem(
      kind: kind,
      id: id,
      title: title,
      channel: lines.isNotEmpty ? lines.first : null,
      info: lines.length > 1 ? lines[1] : null,
      thumbnail: _lastThumb(header?['thumbnail']),
      duration: duration,
      watchedPercent: watched,
      params: _decodeParams(tile['onSelectCommand']?['browseEndpoint']?['params']),
    );
  }

  static String? _decodeParams(dynamic p) {
    if (p is! String || p.isEmpty) return null;
    try {
      return Uri.decodeComponent(p);
    } catch (_) {
      return p;
    }
  }

  static String? _text(dynamic t) {
    if (t is! Map) return null;
    if (t['simpleText'] is String) return t['simpleText'] as String;
    final runs = t['runs'];
    if (runs is List) return runs.map((r) => r['text'] ?? '').join();
    return null;
  }

  static String? _lastThumb(dynamic t) {
    final list = t is Map ? t['thumbnails'] : null;
    if (list is List && list.isNotEmpty) {
      final u = list.last['url'] as String?;
      // YouTube devuelve a veces URLs sin esquema ("//yt3.ggpht.com/...").
      return u != null && u.startsWith('//') ? 'https:$u' : u;
    }
    return null;
  }
}
