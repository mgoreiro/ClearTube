// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'package:cleartube/app_log.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('redact', () {
    test('cabecera Authorization', () {
      final r = redact('POST x\nAuthorization: Bearer ya29.A0AbCdEf-123\nOtra: ok');
      expect(r, isNot(contains('ya29')));
      expect(r, contains('Authorization: ***'));
      expect(r, contains('Otra: ok'));
    });

    test('Bearer suelto', () {
      expect(redact('token Bearer abc.def-123_xyz fin'), 'token Bearer *** fin');
    });

    test('campos JSON de credenciales', () {
      final r = redact(
          '{"access_token":"SECRETO1","refresh_token":"SECRETO2","expires_in":3599,'
          '"client_secret":"SECRETO3","device_code":"SECRETO4"}');
      expect(r, isNot(contains('SECRETO')));
      expect(r, contains('"expires_in":3599'));
    });

    test('cookies y visitor id en cabeceras', () {
      final r = redact('Cookie: SID=abc; HSID=def\nX-Goog-Visitor-Id: CgtABCDEFG');
      expect(r, isNot(contains('SID=abc')));
      expect(r, isNot(contains('CgtABCDEFG')));
    });

    test('visitorData conserva solo el principio', () {
      final r = redact('{"visitorData":"CgtKcUV3aEXTRA_LARGO"}');
      expect(r, contains('"visitorData":"CgtKcU…"'));
      expect(r, isNot(contains('LARGO')));
    });

    test('URL de googlevideo pierde la query completa', () {
      final r = redact(
          'GET https://rr3---sn-abc.googlevideo.com/videoplayback?expire=1&ip=1.2.3.4&sig=XYZ&pot=P fin');
      expect(r, contains('googlevideo.com/videoplayback?<redactado>'));
      expect(r, isNot(contains('1.2.3.4')));
      expect(r, isNot(contains('XYZ')));
      expect(r, endsWith('fin'));
    });

    test('parámetros sensibles en otras URLs', () {
      final r = redact('https://x.test/a?id=5&key=SECRETO&sig=ABC&otro=1');
      expect(r, isNot(contains('SECRETO')));
      expect(r, isNot(contains('ABC')));
      expect(r, contains('id=5'));
      expect(r, contains('otro=1'));
    });

    test('texto normal no cambia', () {
      const s = '→ Extractor.fetch (dQw4w9WgXcQ) · 1080p · 12 tramos';
      expect(redact(s), s);
    });
  });
}
