// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:io';
import '../lib/extractor.dart';

Future<int> range(HttpClient c, String url) async {
  final req = await c.getUrl(Uri.parse(url));
  req.headers.set('Range', 'bytes=0-1023');
  final res = await req.close();
  await res.drain<void>();
  return res.statusCode;
}

Future<void> main() async {
  final e = Extractor();
  final http = HttpClient();
  for (final id in ['dQw4w9WgXcQ', '5SZYz7lZRRI']) {
    final set = await e.fetch(id);
    stdout.writeln('$id alturas: ${set.heights}');
    for (final want in [2160, 1080, 480, 100]) {
      final s = set.pick(want);
      final st = await range(http, s.videoUrl);
      stdout.writeln('  pedido<=$want -> ${s.label} HTTP $st');
    }
  }
  http.close();
  e.dispose();
  exit(0);
}
