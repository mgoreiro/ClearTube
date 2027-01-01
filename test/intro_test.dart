// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'package:cleartube/intro.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('con la intro desactivada se muestra directamente la app', (t) async {
    await t.pumpWidget(const MaterialApp(
      home: IntroGate(enabled: false, child: Text('contenido')),
    ));
    await t.pump();
    expect(find.text('contenido'), findsOneWidget);
  });

  testWidgets('el logo se dibuja', (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: ClearTubeLogo())));
    expect(find.byType(ClearTubeLogo), findsOneWidget);
  });
}
