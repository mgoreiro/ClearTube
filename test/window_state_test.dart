// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:ui';

import 'package:cleartube/window_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ida y vuelta del estado de la ventana', () {
    final p = WindowPrefs(bounds: const Rect.fromLTWH(100, 50, 1000, 700), maximized: true);
    final q = WindowPrefs.fromJson(p.toJson());
    expect(q.bounds, const Rect.fromLTWH(100, 50, 1000, 700));
    expect(q.maximized, isTrue);
  });

  test('la pantalla completa del monitor no se toma como ventana normal', () {
    const screen = Rect.fromLTWH(0, 0, 1920, 1080);
    expect(WindowPersistence.isWholeDisplay(screen, screen), isTrue);
    expect(WindowPersistence.isWholeDisplay(const Rect.fromLTWH(1, 0, 1919, 1080), screen), isTrue);
    expect(WindowPersistence.isWholeDisplay(const Rect.fromLTWH(100, 80, 1280, 720), screen), isFalse);
  });

  test('valores absurdos se ignoran', () {
    expect(WindowPrefs.fromJson({'x': 0, 'y': 0, 'width': 5, 'height': 5}).bounds, isNull);
    expect(WindowPrefs.fromJson({'x': 'a', 'y': 0, 'width': 800, 'height': 600}).bounds, isNull);
    expect(WindowPrefs.fromJson({}).maximized, isFalse);
  });

  test('una ventana fuera de todas las pantallas no es visible', () {
    const screen = Rect.fromLTWH(0, 0, 1920, 1080);
    expect(WindowPrefs.isVisibleOnSomeDisplay(const Rect.fromLTWH(100, 100, 800, 600), [screen]), isTrue);
    expect(WindowPrefs.isVisibleOnSomeDisplay(const Rect.fromLTWH(2500, 100, 800, 600), [screen]), isFalse);
    // Segundo monitor a la izquierda (coordenadas negativas).
    const left = Rect.fromLTWH(-1920, 0, 1920, 1080);
    expect(WindowPrefs.isVisibleOnSomeDisplay(const Rect.fromLTWH(-1500, 100, 800, 600), [screen, left]), isTrue);
    // Solo asoma un borde: no se puede agarrar.
    expect(WindowPrefs.isVisibleOnSomeDisplay(const Rect.fromLTWH(1900, 100, 800, 600), [screen]), isFalse);
  });
}
