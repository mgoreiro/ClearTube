// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:logging/logging.dart';

import 'curl_client.dart';

/// Proxy HTTP local (127.0.0.1) que descarga los vídeos con curl y **por
/// trozos** y se los sirve a mpv como si fuera un único fichero.
///
/// Por qué existe (2026-12-31): googlevideo rechaza con `403` ~25 % de las
/// peticiones con rango abierto (`Range: bytes=0-`, lo que hace mpv/ffmpeg) y
/// acepta las de rango acotado (`bytes=0-1023`) sobre la MISMA URL, de forma
/// intermitente. No dependía del User-Agent, de las cabeceras, de IPv4/IPv6 ni
/// de quién hiciera la petición (curl también lo sufre). yt-dlp evita el
/// problema pidiendo trozos de 10 MiB (`http_chunk_size`); aquí se hace igual.
///
/// Las URLs reales no salen de este proceso ni se escriben en el log.
class MediaProxy {
  static final _log = Logger('Proxy');

  /// Tamaño de cada petición real a googlevideo.
  static const chunkSize = 1024 * 1024;
  static const _maxRetries = 8;

  /// Pedir los trozos con el cliente HTTP de Dart (reutiliza la conexión, sin
  /// lanzar un `curl` por trozo: menos CPU, sobre todo por el escaneo del
  /// antivirus a cada proceso) y caer a curl, trozo a trozo, si no responde
  /// 206. Medido 2027-01-01: 6 min, 128 MB, 1 respaldo, 0 reintentos.
  static bool useHttpClient = true;
  static HttpClient? _dart;

  HttpServer? _server;
  final _urls = <String, String>{};
  final _primary = <String, String>{}; // URL original (nodo principal) por id
  final _kinds = <String, String>{}; // 'video' | 'audio' por id

  /// Pide a la app URLs nuevas del vídeo que suena (clave `video` y, si lo hay,
  /// `audio`). Se usa cuando googlevideo sigue dando 403 con las actuales: una
  /// URL caducada o invalidada no se arregla reintentando. Null si no puede.
  Future<Map<String, String>?> Function()? refreshUrls;

  /// Tras cuántos reintentos con 403 seguidos se intenta renovar las URLs.
  static const renewAfterRetries = 3;

  /// Mínimo entre renovaciones y máximo por ventana, para no entrar en bucle.
  static Duration minRenewGap = const Duration(seconds: 15);
  static const _maxRenewals = 6;
  static const _renewWindow = Duration(minutes: 10);
  final _renewTimes = <DateTime>[];
  Future<bool>? _renewing;
  var _generation = 0; // sube con cada renovación correcta
  var _next = 0;

  // Contadores para el diagnóstico (se vuelcan al log cada 15 s si hubo tráfico).
  static var _statBytes = 0;
  static var _statCurls = 0;
  static var _statRequests = 0;
  static var _statRetries = 0;
  static var _statDart = 0;
  static var _statFallbacks = 0;
  static var _active = 0;
  Timer? _statsTimer;

  Future<void> start() async {
    if (_server != null) return;
    // Solo escucha en loopback: nadie de fuera puede usarlo.
    final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = s;
    s.listen(_handle, onError: (Object e, StackTrace st) {
      _log.severe('Error en el servidor del proxy', e, st);
    });
    _log.info('Proxy local escuchando en 127.0.0.1:${s.port}');
    _statsTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_statCurls == 0 && _statRequests == 0 && _active == 0) return;
      _log.info('Tráfico 15 s: ${(_statBytes / 1048576).toStringAsFixed(1)} MB · '
          '$_statCurls curl · $_statRequests peticiones de mpv · $_statRetries reintentos · '
          '$_active abiertas${useHttpClient ? ' · $_statDart por HTTP propio ($_statFallbacks con curl de respaldo)' : ''}');
      _statBytes = _statCurls = _statRequests = _statRetries = _statDart = _statFallbacks = 0;
    });
  }

  /// Devuelve la URL local equivalente a [realUrl].
  String register(String realUrl, {String kind = 'video'}) {
    final id = '${_next++}';
    _urls[id] = realUrl;
    _kinds[id] = kind;
    return 'http://127.0.0.1:${_server!.port}/m/$id';
  }

  Future<void> stop() async {
    _statsTimer?.cancel();
    _statsTimer = null;
    _dart?.close(force: true);
    _dart = null;
    await _server?.close(force: true);
    _server = null;
    _urls.clear();
    _primary.clear();
    _kinds.clear();
  }

  /// Renueva las URLs de todas las peticiones (una sola renovación a la vez;
  /// las demás esperan a la misma). True si hay URLs nuevas.
  Future<bool> _renewUrls() {
    final running = _renewing;
    if (running != null) return running;
    final f = _doRenew().whenComplete(() => _renewing = null);
    return _renewing = f;
  }

  Future<bool> _doRenew() async {
    final refresh = refreshUrls;
    if (refresh == null) return false;
    final now = DateTime.now();
    _renewTimes.removeWhere((t) => now.difference(t) > _renewWindow);
    if (_renewTimes.length >= _maxRenewals ||
        (_renewTimes.isNotEmpty && now.difference(_renewTimes.last) < minRenewGap)) {
      _log.info('Renovación de URLs omitida (demasiado reciente o demasiadas seguidas)');
      return false;
    }
    _renewTimes.add(now);
    try {
      final fresh = await refresh().timeout(const Duration(seconds: 25));
      if (fresh == null || fresh['video'] == null) {
        _log.warning('No se pudieron obtener URLs nuevas');
        return false;
      }
      var n = 0;
      for (final id in _urls.keys.toList()) {
        final url = fresh[_kinds[id] ?? 'video'];
        if (url == null) continue;
        _urls[id] = url;
        _primary[id] = url;
        n++;
      }
      _generation++;
      _log.info('URLs renovadas ($n flujos) tras 403 persistentes');
      return n > 0;
    } catch (e) {
      _log.warning('Fallo al renovar las URLs: $e');
      return false;
    }
  }

  /// Interpreta `bytes=a-b` / `bytes=a-`. Devuelve (inicio, fin o null).
  static (int, int?) _parseRange(String? header) {
    final m = RegExp(r'bytes=(\d+)-(\d*)').firstMatch(header ?? '');
    if (m == null) return (0, null);
    return (int.parse(m.group(1)!), m.group(2)!.isEmpty ? null : int.parse(m.group(2)!));
  }

  Future<void> _handle(HttpRequest req) async {
    final id = req.uri.pathSegments.isEmpty ? '' : req.uri.pathSegments.last;
    final found = _urls[id];
    final res = req.response;
    if (found == null) {
      res.statusCode = HttpStatus.notFound;
      await res.close();
      return;
    }
    var real = found;

    final rangeHeader = req.headers.value(HttpHeaders.rangeHeader);
    var (pos, wantedEnd) = _parseRange(rangeHeader);
    final sw = Stopwatch()..start();
    var sent = 0;
    var chunks = 0;
    var headersSent = false;
    var outcome = 'completa';
    _active++;
    _statRequests++;
    void Function()? cancel;
    try {
      int? total;
      while (total == null || pos < total && (wantedEnd == null || pos <= wantedEnd)) {
        int endFor(int size) {
          var e = pos + size - 1;
          if (wantedEnd != null && e > wantedEnd) e = wantedEnd;
          if (total != null && e > total - 1) e = total - 1;
          return e;
        }

        final end = endFor(chunkSize);
        // googlevideo devuelve 403 de forma aleatoria (en rachas) incluso con
        // URLs válidas, en cualquiera de sus nodos (observado 2026-12-31). Se
        // reintenta con espera creciente, alternando el nodo principal y el
        // alternativo de la lista `mn` de la URL.
        var primary = _primary.putIfAbsent(id, () => real);
        var alt = _alternativeNodeUrl(primary);
        var gen = _generation;
        var chunk = await _fetchChunk(real, pos, end);
        for (var retry = 1; chunk.status == 403 && retry <= _maxRetries; retry++) {
          chunk.cancel();
          _statRetries++;
          if (gen != _generation) {
            // Otra petición ya renovó las URLs: se usa la nueva sin más espera.
            gen = _generation;
            real = primary = _urls[id] ?? real;
            alt = _alternativeNodeUrl(primary);
            _log.info('403 en el trozo $pos-$end → se usa la URL renovada');
            chunk = await _fetchChunk(real, pos, end);
            continue;
          }
          if (alt != null) real = identical(real, primary) || real == primary ? alt : primary;
          _urls[id] = real;
          final wait = Duration(milliseconds: 300 * retry);
          _log.info('403 en el trozo $pos-$end → reintento $retry/$_maxRetries '
              '(${real == primary ? 'nodo principal' : 'nodo alternativo'}, espera ${wait.inMilliseconds} ms)');
          await Future<void>.delayed(wait);
          if (retry == renewAfterRetries && await _renewUrls()) {
            gen = _generation;
            real = primary = _urls[id] ?? real;
            alt = _alternativeNodeUrl(primary);
          }
          chunk = await _fetchChunk(real, pos, end);
        }
        cancel = chunk.cancel;
        chunks++;
        if (chunk.status != 206 && chunk.status != 200) {
          _log.warning('googlevideo respondió ${chunk.status} al trozo $pos-$end');
          if (!headersSent) {
            res.statusCode = chunk.status == 0 ? HttpStatus.badGateway : chunk.status;
            await res.close();
            headersSent = true;
          }
          break;
        }
        total ??= chunk.total;
        if (total == null) throw StateError('googlevideo no indicó el tamaño total');
        if (!headersSent) {
          final last = wantedEnd == null ? total - 1 : wantedEnd.clamp(0, total - 1);
          res.statusCode = rangeHeader == null ? HttpStatus.ok : HttpStatus.partialContent;
          if (chunk.contentType != null) res.headers.set('content-type', chunk.contentType!);
          res.headers.set('accept-ranges', 'bytes');
          res.headers.set('content-length', '${last - pos + 1}');
          if (rangeHeader != null) {
            res.headers.set('content-range', 'bytes $pos-$last/$total');
          }
          res.headers.chunkedTransferEncoding = false;
          wantedEnd = last;
          headersSent = true;
        }
        if (chunk.firstBody.isNotEmpty) {
          res.add(chunk.firstBody);
          pos += chunk.firstBody.length;
          sent += chunk.firstBody.length;
          _statBytes += chunk.firstBody.length;
        }
        await res.addStream(chunk.rest.map((b) {
          pos += b.length;
          sent += b.length;
          _statBytes += b.length;
          return b;
        }));
        cancel();
        cancel = null;
      }
      if (headersSent) await res.close();
    } on SocketException {
      // El cliente (mpv) cerró: normal en los seeks.
      outcome = 'cerrada por mpv';
    } on HttpException {
      // Idem.
      outcome = 'cerrada por mpv';
    } catch (e, st) {
      outcome = 'error';
      _log.warning('Error sirviendo ${rangeHeader ?? 'sin rango'}: $e', null, st);
      try {
        await res.close();
      } catch (_) {}
    } finally {
      cancel?.call();
      _active--;
      _log.info('GET /m/$id ${rangeHeader ?? 'sin rango'} → $chunks trozos · $sent B · '
          '${sw.elapsedMilliseconds} ms · $outcome');
    }
  }

  /// Misma URL pero apuntando al segundo nodo de `mn` (googlevideo redirige a
  /// un nodo distinto del principal). Null si la URL no lo trae.
  static String? _alternativeNodeUrl(String url) {
    final u = Uri.parse(url);
    final nodes = (u.queryParameters['mn'] ?? '').split(',');
    if (nodes.length < 2 || nodes[1].isEmpty) return null;
    return u.replace(host: 'rr1---${nodes[1]}.googlevideo.com').toString();
  }

  /// Pide `bytes=[from]-[to]` con curl. Devuelve el estado, cabeceras útiles y
  /// el cuerpo como flujo (el primer fragmento ya leído junto a las cabeceras).
  static Future<_Chunk> _fetchChunk(String url, int from, int to) async {
    if (useHttpClient) {
      try {
        final c = await _fetchChunkDart(url, from, to);
        if (c.status == 206 || c.status == 200) {
          _statDart++;
          return c;
        }
        c.cancel();
      } catch (_) {
        // Se cae a curl abajo.
      }
      _statFallbacks++;
    }
    return _fetchChunkCurl(url, from, to);
  }

  /// Igual que [_fetchChunkCurl] pero con `dart:io`, manteniendo la conexión.
  static Future<_Chunk> _fetchChunkDart(String url, int from, int to) async {
    final client = _dart ??= (HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..idleTimeout = const Duration(seconds: 30)
      ..autoUncompress = false);
    final req = await client.getUrl(Uri.parse(url));
    req.followRedirects = true;
    req.maxRedirects = 5;
    req.headers.set(HttpHeaders.rangeHeader, 'bytes=$from-$to');
    final resp = await req.close();
    int? total;
    final cr = resp.headers.value(HttpHeaders.contentRangeHeader);
    if (cr != null) total = int.tryParse(cr.split('/').last);
    return _Chunk(() {
      try {
        req.abort();
      } catch (_) {}
    }, resp.statusCode, resp.headers.contentType?.toString(), total, const [], resp);
  }

  static Future<_Chunk> _fetchChunkCurl(String url, int from, int to) async {
    _statCurls++;
    final proc = await Process.start(CurlHttpClient.binaryInUse, [
      '-sS', '-i', '-L', '--connect-timeout', '15',
      '-H', 'Range: bytes=$from-$to',
      url,
    ]);
    final it = StreamIterator<List<int>>(proc.stdout);
    var head = BytesBuilder();
    while (await it.moveNext()) {
      head.add(it.current);
      var b = head.toBytes();
      var end = _indexOfHeaderEnd(b);
      // Con -L curl imprime antes las cabeceras de cada redirección (3xx).
      while (end >= 0 && utf8.decode(b.sublist(0, end), allowMalformed: true).startsWith(RegExp(r'HTTP/\S+ 3'))) {
        b = b.sublist(end + 4);
        head = BytesBuilder()..add(b);
        end = _indexOfHeaderEnd(b);
      }
      if (end < 0) continue;
      final lines = utf8.decode(b.sublist(0, end), allowMalformed: true).split('\r\n');
      final status = int.tryParse(lines.first.split(' ').elementAtOrNull(1) ?? '') ?? 0;
      String? contentType;
      int? total;
      for (final l in lines.skip(1)) {
        final i = l.indexOf(':');
        if (i <= 0) continue;
        final name = l.substring(0, i).trim().toLowerCase();
        final value = l.substring(i + 1).trim();
        if (name == 'content-type') contentType = value;
        if (name == 'content-range') {
          total = int.tryParse(value.split('/').last);
        }
      }
      Stream<List<int>> rest() async* {
        while (await it.moveNext()) {
          yield it.current;
        }
      }

      return _Chunk(proc.kill, status, contentType, total, b.sublist(end + 4), rest());
    }
    return _Chunk(proc.kill, 0, null, null, const [], const Stream.empty());
  }

  static int _indexOfHeaderEnd(List<int> b) {
    for (var i = 0; i + 3 < b.length; i++) {
      if (b[i] == 13 && b[i + 1] == 10 && b[i + 2] == 13 && b[i + 3] == 10) return i;
    }
    return -1;
  }
}

class _Chunk {
  _Chunk(this.cancel, this.status, this.contentType, this.total, this.firstBody, this.rest);

  final void Function() cancel;
  final int status;
  final String? contentType;
  final int? total;
  final List<int> firstBody;
  final Stream<List<int>> rest;
}
