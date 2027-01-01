// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:convert';

import 'dart:io' show Platform;

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import 'log_util.dart';
import 'curl_client.dart';
import 'search_api.dart';

/// Capa de extracción: aislada del resto de la app para poder sustituirla
/// (p. ej. por un núcleo Rust) cuando YouTube cambie sus defensas.
class ResolvedStream {
  ResolvedStream({
    required this.videoUrl,
    this.audioUrl,
    required this.label,
    this.height = 0,
  });

  final String videoUrl;

  /// Null si el stream es "muxed" (vídeo + audio juntos).
  final String? audioUrl;
  final String label;
  final int height;
}

/// Calidades disponibles de un vídeo.
class StreamSet {
  StreamSet({
    required this.videoByHeight,
    this.audioUrl,
    this.muxedUrl,
    this.muxedHeight = 0,
    this.channelId,
    this.channelName,
  });

  /// Canal del vídeo (de `videoDetails`), para enlazar a su página.
  final String? channelId;
  final String? channelName;

  final Map<int, String> videoByHeight;
  final String? audioUrl;

  /// Stream con vídeo y audio juntos (calidad baja); último recurso.
  final String? muxedUrl;
  final int muxedHeight;

  /// Alturas disponibles, de mayor a menor.
  List<int> get heights {
    final h = videoByHeight.keys.toList()..sort((a, b) => b.compareTo(a));
    return h.isEmpty && muxedUrl != null ? [muxedHeight] : h;
  }

  /// La mayor altura <= [maxHeight]; si no hay ninguna, la menor disponible.
  ResolvedStream pick(int maxHeight) {
    if (videoByHeight.isEmpty) {
      return ResolvedStream(
          videoUrl: muxedUrl!, label: '${muxedHeight}p', height: muxedHeight);
    }
    final hs = heights;
    final h = hs.firstWhere((x) => x <= maxHeight, orElse: () => hs.last);
    return ResolvedStream(
      videoUrl: videoByHeight[h]!,
      audioUrl: audioUrl,
      label: '${h}p',
      height: h,
    );
  }
}

class Extractor {
  static final _log = Logger('Extractor');

  final YoutubeExplode _yt = YoutubeExplode();

  /// En escritorio se usa curl (ver [CurlHttpClient]); en otras plataformas,
  /// el cliente por defecto.
  final http.Client _http =
      (Platform.isWindows || Platform.isLinux || Platform.isMacOS)
          ? CurlHttpClient()
          : http.Client();

  /// Identificador de visitante. Sin él YouTube trata la petición como un bot
  /// ("Sign in to confirm you're not a bot"); con él, no.
  String? _visitorData;

  /// Devuelve el id si [text] es un enlace de YouTube (watch, youtu.be,
  /// shorts, embed, live, music.youtube.com…); null si no lo es.
  String? videoIdFromLink(String text) {
    final t = text.trim();
    if (!t.contains('youtu')) return null;
    return VideoId.parseVideoId(t);
  }

  Future<List<SearchHit>> search(String query) => _log.traced('search', () async {
        // El texto buscado es personal: solo se anota en modo depuración.
        _log.fine('búsqueda: "$query"');
        final r = await _http.post(
          Uri.parse(SearchApi.url),
          headers: {
            'Content-Type': 'application/json',
            'User-Agent': _ua,
            'Origin': 'https://www.youtube.com',
            'Accept-Language': 'es-ES,es;q=0.9',
          },
          body: jsonEncode(SearchApi.requestBody(query)),
        );
        if (r.statusCode != 200) {
          throw StateError('YouTube respondió ${r.statusCode} a la búsqueda');
        }
        final results = SearchApi.parse(jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>);
        _log.info('search: ${results.length} resultados');
        return results;
      }, detail: '${query.length} caracteres');

  // --- Cliente "visionOS" -------------------------------------------------
  // Es el que usa yt-dlp (2026-12): devuelve URLs directas, sin descifrar
  // firmas, sin PO token y sin motor JS. Definición tomada de
  // yt_dlp/extractor/youtube/_base.py. Es lo más probable que se rompa:
  // si deja de funcionar, mirar primero qué cliente usa yt-dlp en ese momento.
  static const _ua =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 '
      '(KHTML, like Gecko) Version/26.0 Safari/605.1.15';
  static const _playerUrl =
      'https://www.youtube.com/youtubei/v1/player?prettyPrint=false';

  /// Diagnóstico: pide el primer KB de [url] con el mismo transporte (curl) que
  /// usamos para extraer y devuelve el código HTTP (o -1 si falla). Sirve para
  /// saber si un 403 de mpv es de la URL (curl también lo recibe) o de mpv.
  Future<int> probeUrl(String url) async {
    try {
      final r = await _http.get(Uri.parse(url), headers: {'Range': 'bytes=0-1023'});
      return r.statusCode;
    } catch (e) {
      _log.warning('probeUrl falló: $e');
      return -1;
    }
  }

  Future<String?> _fetchVisitorData(String videoId) async {
    final r = await _http.get(
      Uri.parse('https://www.youtube.com/watch?v=$videoId'),
      headers: {'User-Agent': _ua, 'Accept-Language': 'en-US,en'},
    );
    final v = RegExp(r'"VISITOR_DATA":"([^"]+)"').firstMatch(r.body)?.group(1);
    // Si sale null, YouTube sirvió otra página (consentimiento, bloqueo...).
    _log.info('visitorData: ${v == null ? 'NO encontrado' : 'obtenido'} '
        '(página de ${r.body.length} caracteres, HTTP ${r.statusCode})');
    return v;
  }

  /// Cliente de InnerTube a usar: 'visionos' (el de yt-dlp) o 'vr' (Android VR).
  /// Se puede cambiar con `--client=` para comparar (ver README).
  static String client = 'visionos';

  static const _vrUa = 'com.google.android.apps.youtube.vr.oculus/1.65.10 '
      '(Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip';

  Future<Map<String, dynamic>> _player(String videoId) async {
    final visitor = _visitorData ??= await _fetchVisitorData(videoId);
    final vr = client == 'vr';
    final ua = vr ? _vrUa : _ua;
    final r = await _http.post(
      Uri.parse(_playerUrl),
      headers: {
        'Content-Type': 'application/json',
        'User-Agent': ua,
        if (!vr) 'Origin': 'https://www.youtube.com',
        'X-YouTube-Client-Name': vr ? '28' : '101',
        'X-YouTube-Client-Version': vr ? '1.65.10' : '1.02',
        if (visitor != null) 'X-Goog-Visitor-Id': visitor,
      },
      body: jsonEncode({
        'context': {
          'client': vr
              ? {
                  'clientName': 'ANDROID_VR',
                  'clientVersion': '1.65.10',
                  'deviceMake': 'Oculus',
                  'deviceModel': 'Quest 3',
                  'androidSdkVersion': 32,
                  'userAgent': ua,
                  'osName': 'Android',
                  'osVersion': '12L',
                  'hl': 'en',
                  'timeZone': 'UTC',
                  'utcOffsetMinutes': 0,
                  if (visitor != null) 'visitorData': visitor,
                }
              : {
                  'clientName': 'VISIONOS',
                  'clientVersion': '1.02',
                  'deviceMake': 'Apple',
                  'deviceModel': 'RealityDevice17,1',
                  'userAgent': ua,
                  'osName': 'visionOS',
                  'osVersion': '26.5.23O471',
                  'hl': 'en',
                  'gl': 'US',
                  if (visitor != null) 'visitorData': visitor,
                },
        },
        'videoId': videoId,
        'contentCheckOk': true,
        'racyCheckOk': true,
      }),
    );
    try {
      return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      // No era JSON: se guarda el comienzo para ver qué devolvió YouTube.
      _log.severe('Respuesta del player no es JSON (HTTP ${r.statusCode}): '
          '${r.body.substring(0, r.body.length.clamp(0, 300))}');
      rethrow;
    }
  }

  /// Obtiene todas las calidades disponibles de un vídeo (una sola llamada a
  /// YouTube). Las URLs caducan al cabo de unas horas.
  Future<StreamSet> fetch(String videoId) =>
      _log.traced('fetch', () => _fetchImpl(videoId), detail: videoId);

  Future<StreamSet> _fetchImpl(String videoId) async {
    var j = await _player(videoId);
    _log.info('playabilityStatus: ${j['playabilityStatus']?['status']} (cliente $client)');
    // Si el visitorData caducó o fue rechazado, se renueva una vez.
    if (j['playabilityStatus']?['status'] != 'OK') {
      _log.warning('Reintento con visitorData nuevo: '
          '${j['playabilityStatus']?['status']} · ${j['playabilityStatus']?['reason']}');
      _visitorData = null;
      j = await _player(videoId);
    }
    final status = j['playabilityStatus']?['status'];
    if (status != 'OK') {
      final reason = j['playabilityStatus']?['reason'] ?? 'sin motivo';
      _log.severe('YouTube rechaza el vídeo: $status · $reason');
      // LOGIN_REQUIRED + "bot" casi siempre es una VPN, no el vídeo.
      final hint = status == 'LOGIN_REQUIRED'
          ? '\nSi usas una VPN, excluye ClearTube y curl de ella '
              '(ver docs/VPN-y-bloqueo-de-bots.md).'
          : '';
      throw StateError('YouTube no permite reproducirlo ($status): $reason$hint');
    }

    List<Map<String, dynamic>> formats(String key) =>
        ((j['streamingData']?[key] as List?) ?? [])
            .cast<Map<String, dynamic>>()
            .where((f) => f['url'] != null)
            .toList();
    int intOf(Map f, String k) => (f[k] as num?)?.toInt() ?? 0;

    final adaptive = formats('adaptiveFormats');

    // Para cada altura: el códec más barato de decodificar (H.264 tiene
    // aceleración por hardware en casi cualquier equipo; AV1 suele
    // decodificarse por CPU y dispara el consumo) y, a igualdad, mayor bitrate.
    int codecRank(String mime) {
      if (mime.contains('avc1')) return 0;
      if (mime.contains('vp09') || mime.contains('vp9')) return 1;
      return 2; // av01 y desconocidos
    }

    final videoByHeight = <int, String>{};
    final best = <int, (int, int)>{}; // altura → (rank, bitrate)
    final codecByHeight = <int, String>{};
    for (final f in adaptive) {
      final mime = f['mimeType'] as String;
      if (!mime.startsWith('video/')) continue;
      final h = intOf(f, 'height');
      final br = intOf(f, 'bitrate');
      final rank = codecRank(mime);
      final cur = best[h];
      if (h > 0 && (cur == null || rank < cur.$1 || (rank == cur.$1 && br >= cur.$2))) {
        best[h] = (rank, br);
        videoByHeight[h] = f['url'] as String;
        codecByHeight[h] = mime.contains('codecs="') ? mime.split('codecs="')[1].split('.').first : mime;
      }
    }
    _log.info('Códec elegido por altura: '
        '${(codecByHeight.keys.toList()..sort()).reversed.map((h) => '${h}p=${codecByHeight[h]}').join(' ')}');

    // YouTube ofrece una pista de audio por idioma (doblajes). Hay que quedarse
    // con la original (`audioIsDefault`) y, entre las de ese idioma, la de
    // mayor bitrate; si no, sonaría un doblaje aleatorio.
    bool isDefault(Map f) => f['audioTrack']?['audioIsDefault'] == true;
    final audios = adaptive
        .where((f) => (f['mimeType'] as String).startsWith('audio/'))
        .toList()
      ..sort((a, b) {
        final d = (isDefault(b) ? 1 : 0) - (isDefault(a) ? 1 : 0);
        return d != 0 ? d : intOf(b, 'bitrate').compareTo(intOf(a, 'bitrate'));
      });
    if (audios.isNotEmpty) {
      final t = audios.first['audioTrack'];
      _log.info('Audio elegido: ${t?['displayName'] ?? 'sin etiqueta de idioma'} '
          '(original=${isDefault(audios.first)}, itag ${audios.first['itag']})');
    }

    final muxed = formats('formats')
      ..sort((a, b) => intOf(b, 'height').compareTo(intOf(a, 'height')));

    _log.info('Streams: vídeo ${(videoByHeight.keys.toList()..sort()).reversed.toList()} · '
        'audio ${audios.length} · muxed ${muxed.length}');
    if ((videoByHeight.isEmpty || audios.isEmpty) && muxed.isEmpty) {
      _log.severe('Sin streams con URL directa (¿firma cifrada o formato nuevo?)');
      throw StateError('No hay streams reproducibles');
    }
    return StreamSet(
      videoByHeight: audios.isEmpty ? {} : videoByHeight,
      audioUrl: audios.isEmpty ? null : audios.first['url'] as String,
      muxedUrl: muxed.isEmpty ? null : muxed.first['url'] as String,
      muxedHeight: muxed.isEmpty ? 0 : intOf(muxed.first, 'height'),
      channelId: j['videoDetails']?['channelId'] as String?,
      channelName: j['videoDetails']?['author'] as String?,
    );
  }

  /// Atajo: la mejor calidad hasta [maxHeight].
  Future<ResolvedStream> resolve(String videoId, {int maxHeight = 1080}) async =>
      (await fetch(videoId)).pick(maxHeight);

  void dispose() {
    _yt.close();
    _http.close();
  }
}
