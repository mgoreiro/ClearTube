// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'package:cleartube/about.dart';
import 'package:cleartube/app_info.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(void Function(BuildContext) onTap) => MaterialApp(
      home: Builder(
        builder: (c) => Scaffold(
          body: Center(child: ElevatedButton(onPressed: () => onTap(c), child: const Text('abrir'))),
        ),
      ),
    );

void main() {
  testWidgets('Acerca de muestra versión, desarrollador, repositorio y licencia', (t) async {
    await t.binding.setSurfaceSize(const Size(1200, 900));
    await t.pumpWidget(_app(showAboutClearTube));
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    expect(find.text('Versión ${AppInfo.version}'), findsOneWidget);
    expect(find.text(AppInfo.developer), findsOneWidget);
    expect(find.text(AppInfo.repoUrl), findsOneWidget);
    expect(find.text(AppInfo.license), findsOneWidget);
    expect(find.textContaining('SIN GARANTÍA'), findsOneWidget);
    expect(find.textContaining('no está afiliado'), findsOneWidget);
  });

  testWidgets('Dependencias lista componentes nativos y paquetes Dart con su licencia', (t) async {
    await t.binding.setSurfaceSize(const Size(1200, 900));
    await t.pumpWidget(_app(showAboutClearTube));
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dependencias y licencias'));
    await t.pumpAndSettle();
    expect(find.text('Dependencias y licencias'), findsWidgets);
    // La lista es perezosa: se recorre entera acumulando lo que se va viendo.
    final seen = <String>{};
    for (var i = 0; i < 60; i++) {
      for (final w in t.widgetList<Text>(find.byType(Text))) {
        if (w.data != null) seen.add(w.data!);
      }
      await t.drag(find.byType(ListView), const Offset(0, -500));
      await t.pump();
    }
    final all = seen.join('\n');
    for (final s in ['curl · 8.24.0_5', 'mpv (libmpv)', 'FFmpeg', 'media_kit 1.2.6', 'youtube_explode_dart 3.1.0']) {
      expect(all, contains(s), reason: s);
    }
    // Cada paquete Dart aparece con su licencia en la lista.
    expect(all, contains('BSD-3-Clause'));
    expect(all, contains('LGPL-3.0-or-later'));
  });

  testWidgets('Ayuda se abre sin errores de layout', (t) async {
    await t.binding.setSurfaceSize(const Size(1200, 900));
    await t.pumpWidget(_app(showHelpClearTube));
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    expect(find.text('Ayuda'), findsOneWidget);
    expect(find.text('Si no reproduce'), findsOneWidget);
    expect(find.text('Comunicar un error'), findsOneWidget);
  });
}
