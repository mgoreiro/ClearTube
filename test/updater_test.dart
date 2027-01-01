// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:convert';

import 'package:cleartube/updater.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _dl = 'https://github.com/mgoreiro/ClearTube/releases/download';

Map<String, dynamic> _release(String tag, {String? digest, String? url, bool draft = false}) => {
      'tag_name': tag,
      'draft': draft,
      'prerelease': false,
      'body': 'Novedades',
      'html_url': 'https://github.com/mgoreiro/ClearTube/releases/tag/$tag',
      'assets': [
        {
          'name': 'ClearTube-${tag.substring(1)}-setup.exe',
          'browser_download_url': url ?? '$_dl/$tag/ClearTube-${tag.substring(1)}-setup.exe',
          'size': 5,
          if (digest != null) 'digest': digest,
        },
      ],
    };

void main() {
  test('isNewer compara numéricamente, no como texto', () {
    expect(Updater.isNewer('1.0.1', '1.0.0'), isTrue);
    expect(Updater.isNewer('1.10.0', '1.9.0'), isTrue);
    expect(Updater.isNewer('2.0.0', '1.99.99'), isTrue);
    expect(Updater.isNewer('1.0.0', '1.0.0'), isFalse);
    expect(Updater.isNewer('0.9.0', '1.0.0'), isFalse);
    expect(Updater.isNewer('basura', '1.0.0'), isFalse);
  });

  test('parseRelease lee versión, instalador y hash', () {
    final sha = 'a' * 64;
    final i = Updater.parseRelease(_release('v1.2.0', digest: 'sha256:${sha.toUpperCase()}'))!;
    expect(i.version, '1.2.0');
    expect(i.installerUrl, '$_dl/v1.2.0/ClearTube-1.2.0-setup.exe');
    expect(i.expectedSha256, sha);
  });

  test('parseRelease descarta borradores, tags raros y URLs ajenas', () {
    expect(Updater.parseRelease(_release('v1.2.0', draft: true)), isNull);
    expect(Updater.parseRelease(_release('nightly')), isNull);
    final ajena = Updater.parseRelease(_release('v1.2.0', url: 'https://evil.example/x.exe'))!;
    expect(ajena.installerUrl, isNull, reason: 'solo se aceptan descargas de este repositorio');
  });

  test('check devuelve null si ya se tiene la última y UpdateInfo si hay otra', () async {
    http.Client cli(String tag) => MockClient((_) async =>
        http.Response(jsonEncode(_release(tag)), 200, headers: {'content-type': 'application/json'}));
    expect(await Updater(client: cli('v1.0.0'), currentVersion: '1.0.0').check(), isNull);
    expect((await Updater(client: cli('v1.0.1'), currentVersion: '1.0.0').check())!.version, '1.0.1');
  });

  test('check lanza si GitHub falla', () async {
    final u = Updater(client: MockClient((_) async => http.Response('', 403)), currentVersion: '1.0.0');
    expect(u.check(), throwsA(isA<Exception>()));
  });

  test('download acepta un hash correcto y rechaza uno incorrecto', () async {
    final bytes = utf8.encode('instalador');
    final good = sha256.convert(bytes).toString();
    http.Client cli() => MockClient.streaming((req, _) async =>
        http.StreamedResponse(Stream.value(bytes), 200, contentLength: bytes.length));

    final ok = Updater.parseRelease(_release('v1.0.1', digest: 'sha256:$good'))!;
    final f = await Updater(client: cli(), currentVersion: '1.0.0').download(ok);
    expect(await f.readAsBytes(), bytes);
    await f.parent.delete(recursive: true);

    final bad = Updater.parseRelease(_release('v1.0.1', digest: 'sha256:${'0' * 64}'))!;
    await expectLater(
        Updater(client: cli(), currentVersion: '1.0.0').download(bad), throwsA(isA<StateError>()));
  });

  test('download se niega si no hay hash publicado', () async {
    final i = Updater.parseRelease(_release('v1.0.1'))!;
    await expectLater(Updater(currentVersion: '1.0.0').download(i), throwsA(isA<StateError>()));
  });
}
