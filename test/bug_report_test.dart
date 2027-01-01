// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'package:cleartube/bug_report.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final lines = [
    for (var i = 0; i < 500; i++) '2027-01-01T00:00:$i INFO Proxy línea $i de registro con bastante texto para ocupar espacio',
  ];

  IssueDraft make({String contact = ''}) => buildIssueDraft(
        description: 'No hay audio',
        contact: contact,
        videoId: 'JTzFdVNFcIw',
        videoTitle: 'Un vídeo',
        quality: '1080p',
        client: 'visionos',
        os: 'windows 10',
        logLines: lines,
      );

  test('el informe indica el vídeo y cabe en la dirección', () {
    final d = make();
    expect(d.body, contains('https://youtu.be/JTzFdVNFcIw'));
    expect(d.body, contains('1080p'));
    expect(d.url.length, lessThanOrEqualTo(7000));
    expect(d.body, contains('línea 499')); // lo más reciente
    expect(d.body, isNot(contains('línea 0 ')));
    expect(d.fullLog.split('\n').length, 500);
  });

  test('el contacto solo aparece si se da', () {
    expect(make().body, isNot(contains('Contacto')));
    expect(make(contact: 'mgoreiro').body, contains('- Contacto: mgoreiro'));
  });

  test('las direcciones de googlevideo se ocultan', () {
    final d = buildIssueDraft(
      description: '',
      contact: '',
      videoId: null,
      videoTitle: null,
      quality: null,
      client: 'vr',
      os: 'x',
      logLines: ['GET https://rr1---sn-x.googlevideo.com/videoplayback?expire=1&sig=SECRETO&ip=1.2.3.4'],
    );
    expect(d.body, isNot(contains('SECRETO')));
    expect(d.fullLog, isNot(contains('SECRETO')));
  });
}
