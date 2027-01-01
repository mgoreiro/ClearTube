// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'package:logging/logging.dart';

// Utilidades de log SIN dependencias de Flutter, para poder usarlas también
// desde scripts de tool/ con `dart run`.

/// Quita datos sensibles de un texto antes de escribirlo en el log.
///
/// Es el ÚNICO punto por el que pasa todo lo que se escribe: si se añade un
/// dato sensible nuevo (cookies, otro token...), se añade aquí, con su test en
/// test/redact_test.dart. Los tokens de login ya existen o existirán pronto.
String redact(String s) {
  var t = s;

  // Cabeceras HTTP completas.
  t = t.replaceAllMapped(
    RegExp(
        r'(Authorization|Cookie|Set-Cookie|X-Goog-Visitor-Id|X-Goog-AuthUser|X-Goog-PageId)\s*:\s*[^\r\n]*',
        caseSensitive: false),
    (m) => '${m[1]}: ***',
  );

  // "Bearer <token>" suelto.
  t = t.replaceAllMapped(
    RegExp(r'Bearer\s+[A-Za-z0-9._\-~+/=]+'),
    (_) => 'Bearer ***',
  );

  // Campos JSON con credenciales.
  t = t.replaceAllMapped(
    RegExp(
        r'"(access_token|refresh_token|id_token|client_secret|device_code|code|cookie|authorization|poToken|po_token)"\s*:\s*"[^"]*"',
        caseSensitive: false),
    (m) => '"${m[1]}":"***"',
  );

  // visitorData identifica al visitante: se deja solo el principio.
  t = t.replaceAllMapped(
    RegExp(r'"visitorData"\s*:\s*"([^"]{6})[^"]*"'),
    (m) => '"visitorData":"${m[1]}…"',
  );

  // URLs de vídeo: la query lleva firma, IP y caducidad. Se quita entera.
  t = t.replaceAllMapped(
    RegExp(r'(https?://[^\s"\x27/]*googlevideo\.com/[^\s"\x27?]*)\?[^\s"\x27]*'),
    (m) => '${m[1]}?<redactado>',
  );

  // Parámetros sensibles en cualquier otra URL.
  t = t.replaceAllMapped(
    RegExp(
        r'([?&])(sig|lsig|signature|pot|key|api_key|access_token|refresh_token|client_secret|code)=[^&\s"\x27]*',
        caseSensitive: false),
    (m) => '${m[1]}${m[2]}=***',
  );

  return t;
}

/// Traza de métodos: entrada, salida con duración y error con su traza.
extension TracedLogger on Logger {
  Future<T> traced<T>(
    String method,
    Future<T> Function() body, {
    String? detail,
  }) async {
    final sw = Stopwatch()..start();
    info('→ $method${detail == null ? '' : ' ($detail)'}');
    try {
      final result = await body();
      info('← $method ok · ${sw.elapsedMilliseconds} ms');
      return result;
    } catch (e, s) {
      severe('✗ $method falló · ${sw.elapsedMilliseconds} ms · $e', e, s);
      rethrow;
    }
  }
}
