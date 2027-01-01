// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

/// Cliente HTTP que delega en el `curl` del sistema (Windows 10+, macOS y
/// Linux lo incluyen).
///
/// Motivo: YouTube reconoce la huella TLS/HTTP del cliente de `dart:io` y
/// responde "Sign in to confirm you're not a bot" aunque la petición sea
/// idéntica a una que con curl funciona (comprobado el 2026-12-31).
/// En iOS habría que usar un cliente nativo (p. ej. `cupertino_http`).
class CurlHttpClient extends http.BaseClient {
  /// Ruta de curl: primero la copia empaquetada junto al ejecutable de la app
  /// (no se depende del sistema); si no existe, la del sistema.
  /// Ojo con la VPN: ver docs/VPN-y-bloqueo-de-bots.md.
  static final String _curl = _resolveCurl();

  static String _resolveCurl() {
    final name = Platform.isWindows ? 'curl.exe' : 'curl';
    final bundled = File(
        '${File(Platform.resolvedExecutable).parent.path}${Platform.pathSeparator}$name');
    return bundled.existsSync() ? bundled.path : name;
  }

  /// Qué curl se está usando (para mostrarlo en el diagnóstico).
  static String get binaryInUse => _curl;

  /// Marca para separar el código de estado del cuerpo en la salida de curl.
  static const _marker = '\n__CURL_STATUS__:';

  static final _log = Logger('Curl');
  static bool _binaryLogged = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final sw = Stopwatch()..start();
    // Solo host y ruta: la query puede llevar firmas o claves.
    final what = '${request.method} ${request.url.host}${request.url.path}';
    if (!_binaryLogged) {
      _binaryLogged = true;
      _log.info('Binario de curl en uso: $_curl '
          '(${_curl.contains(Platform.pathSeparator) ? 'empaquetado' : 'del sistema'})');
    }
    final body = await request.finalize().toBytes();

    final args = <String>[
      '-sS', '--compressed', '--max-time', '30',
      '-X', request.method,
      for (final h in request.headers.entries) ...['-H', '${h.key}: ${h.value}'],
      if (body.isNotEmpty) ...['--data-binary', '@-'],
      '-w', '$_marker%{http_code}',
      request.url.toString(),
    ];

    final Process proc;
    try {
      proc = await Process.start(_curl, args);
    } catch (e, s) {
      _log.severe('$what → no se pudo lanzar curl ($_curl): $e', e, s);
      throw http.ClientException('No se pudo lanzar curl: $e', request.url);
    }
    if (body.isNotEmpty) proc.stdin.add(body);
    await proc.stdin.close();

    final out = BytesBuilder();
    await proc.stdout.forEach(out.add);
    final err = await proc.stderr.transform(utf8.decoder).join();
    final code = await proc.exitCode;
    if (code != 0) {
      _log.severe('$what → curl terminó con código $code · '
          '${sw.elapsedMilliseconds} ms · stderr: ${err.trim()}');
      throw http.ClientException('curl falló ($code): ${err.trim()}', request.url);
    }

    final bytes = out.takeBytes();
    // Se busca la marca desde el final: el cuerpo puede contener cualquier cosa.
    final tail = utf8.decode(bytes.sublist(bytes.length > 64 ? bytes.length - 64 : 0),
        allowMalformed: true);
    final idx = tail.lastIndexOf(_marker);
    if (idx < 0) {
      throw http.ClientException('Respuesta de curl sin código de estado', request.url);
    }
    final status = int.parse(tail.substring(idx + _marker.length).trim());
    final markerBytes = utf8.encode(tail.substring(idx)).length;
    final payload = bytes.sublist(0, bytes.length - markerBytes);

    final msg = '$what → HTTP $status · ${payload.length} B · ${sw.elapsedMilliseconds} ms';
    status >= 400 ? _log.warning(msg) : _log.info(msg);

    return http.StreamedResponse(
      Stream.value(payload),
      status,
      contentLength: payload.length,
      request: request,
      // Sin esto, http decodifica el cuerpo como latin1 y las tildes y
      // comillas tipográficas salen rotas ("youâ€™re"). YouTube responde UTF-8.
      headers: const {'content-type': 'text/plain; charset=utf-8'},
    );
  }
}
