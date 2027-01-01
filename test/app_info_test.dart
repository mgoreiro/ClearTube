// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:io';

import 'package:cleartube/app_info.dart';
import 'package:cleartube/dependencies.g.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('la versión de AppInfo coincide con pubspec.yaml', () {
    final y = File('pubspec.yaml').readAsStringSync();
    final v = RegExp(r'^version:\s*(\d+\.\d+\.\d+)', multiLine: true).firstMatch(y)!.group(1);
    expect(AppInfo.version, v);
  });

  test('todas las dependencias tienen licencia reconocida y enlace', () {
    for (final (name, _, license, url) in dartDependencies) {
      expect(license, isNot('REVISAR'), reason: name);
      expect(url, startsWith('http'), reason: name);
    }
  });

  test('los recursos de licencia declarados existen', () {
    for (final f in [
      'LICENSE',
      'third_party/licenses/LGPL-2.1.txt',
      'third_party/licenses/LGPL-3.0.txt',
      'third_party/licenses/LibreSSL-COPYING.txt',
      'third_party/curl/COPYING.txt',
    ]) {
      expect(File(f).existsSync(), isTrue, reason: f);
    }
  });
}
