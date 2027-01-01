// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

// Genera lib/dependencies.g.dart con los paquetes Dart que se distribuyen
// (dependencias de ejecución, sin las de desarrollo), su versión, licencia y
// enlace. Se ejecuta desde la raíz del proyecto:
//
//   dart run tool/gen_dependencies.dart
//
// Hay que repetirlo cuando cambie pubspec.yaml. La licencia se deduce del
// texto del archivo LICENSE de cada paquete; si no se reconoce sale "REVISAR"
// y el test test/dependencies_test.dart falla hasta que se corrija a mano
// (en `_override`).
import 'dart:convert';
import 'dart:io';

/// Correcciones manuales: paquete → (licencia, enlace).
const _override = <String, (String, String)>{};

/// Paquetes del propio SDK de Flutter/Dart (no están en la caché de pub).
const _sdk = {
  'flutter': 'https://flutter.dev',
  'flutter_localizations': 'https://flutter.dev',
  'flutter_web_plugins': 'https://flutter.dev',
  'sky_engine': 'https://flutter.dev',
};

Future<void> main() async {
  final r = await Process.run(
    Platform.isWindows ? 'flutter.bat' : 'flutter',
    ['pub', 'deps', '--json'],
    runInShell: true,
  );
  if (r.exitCode != 0) {
    stderr.writeln(r.stderr);
    exit(1);
  }
  final out = r.stdout as String;
  final j = jsonDecode(out.substring(out.indexOf('{'))) as Map<String, dynamic>;
  final cache = Platform.environment['PUB_CACHE'] ??
      (Platform.isWindows
          ? '${Platform.environment['LOCALAPPDATA']}\\Pub\\Cache'
          : '${Platform.environment['HOME']}/.pub-cache');

  // Solo lo alcanzable desde las dependencias de ejecución del proyecto
  // (se excluyen las de desarrollo: flutter_test, lints...).
  final all = {
    for (final p in (j['packages'] as List).cast<Map<String, dynamic>>())
      p['name'] as String: p,
  };
  final root = all['cleartube']!;
  final runtime = <String>{};
  void visit(String n) {
    if (!runtime.add(n)) return;
    for (final d in (all[n]?['dependencies'] as List? ?? const [])) {
      visit(d as String);
    }
  }
  for (final d in (root['directDependencies'] as List).cast<String>()) {
    if (!(root['devDependencies'] as List).contains(d)) visit(d);
  }

  final rows = <List<String>>[];
  for (final p in all.values) {
    final name = p['name'] as String;
    if (name == 'cleartube' || !runtime.contains(name)) continue;
    final version = p['version'] as String;
    String license = 'REVISAR';
    String url = 'https://pub.dev/packages/$name';

    if (_sdk.containsKey(name)) {
      license = 'BSD-3-Clause';
      url = _sdk[name]!;
    } else {
      final dir = Directory('$cache${Platform.pathSeparator}hosted'
          '${Platform.pathSeparator}pub.dev${Platform.pathSeparator}$name-$version');
      if (dir.existsSync()) {
        final lic = dir
            .listSync()
            .whereType<File>()
            .where((f) => RegExp(r'^(LICENSE|COPYING|LICENCE)', caseSensitive: false)
                .hasMatch(f.uri.pathSegments.last))
            .firstOrNull;
        if (lic != null) license = _detect(lic.readAsStringSync());
        final pub = File('${dir.path}${Platform.pathSeparator}pubspec.yaml');
        if (pub.existsSync()) {
          final t = pub.readAsStringSync();
          final m = RegExp(r'^(repository|homepage):\s*(?:>-?\s*\n\s*)?(https?\S+)', multiLine: true)
              .firstMatch(t);
          if (m != null) url = m.group(2)!.replaceAll(RegExp('["\']'), '');
        }
      }
    }
    final o = _override[name];
    if (o != null) {
      license = o.$1;
      url = o.$2;
    }
    rows.add([name, version, license, url]);
  }
  rows.sort((a, b) => a[0].compareTo(b[0]));

  final b = StringBuffer()
    ..writeln('// GENERADO por tool/gen_dependencies.dart — no editar a mano.')
    ..writeln('// ignore_for_file: lines_longer_than_80_chars')
    ..writeln()
    ..writeln('/// Paquetes Dart distribuidos con la app: (nombre, versión, licencia, enlace).')
    ..writeln('const dartDependencies = <(String, String, String, String)>[');
  for (final r in rows) {
    b.writeln("  ('${r[0]}', '${r[1]}', '${r[2]}', '${r[3]}'),");
  }
  b.writeln('];');
  File('lib/dependencies.g.dart').writeAsStringSync(b.toString());
  final bad = rows.where((r) => r[2] == 'REVISAR').map((r) => r[0]).toList();
  stdout.writeln('${rows.length} paquetes. Sin licencia reconocida: ${bad.isEmpty ? 'ninguno' : bad.join(', ')}');
}

String _detect(String t) {
  if (t.contains('Apache License') && t.contains('Version 2.0')) return 'Apache-2.0';
  if (t.contains('Mozilla Public License')) return 'MPL-2.0';
  if (t.contains('Permission is hereby granted, free of charge')) return 'MIT';
  if (t.contains('Redistribution and use in source and binary forms')) {
    return t.contains('Neither the name') ? 'BSD-3-Clause' : 'BSD-2-Clause';
  }
  if (t.contains('Permission to use, copy, modify, and/or distribute')) return 'ISC';
  if (t.contains('zlib License') || t.contains('altered from any source distribution')) return 'Zlib';
  if (t.contains('This is free and unencumbered software')) return 'Unlicense';
  return 'REVISAR';
}
