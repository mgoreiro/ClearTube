import 'package:cleartube/about.dart';
import 'package:cleartube/app_info.dart';
import 'package:cleartube/changelog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // rootBundle guarda en caché lo ya leído: cada prueba empieza limpia.
  setUp(() => rootBundle.evict('CHANGELOG.md'));

  test('parseChangelog: versiones, subtítulos y puntos', () {
    final r = parseChangelog('''# Cambios

## 2.0.0

- **Uno:** algo con `código`.
- Dos.

### Detalle

- Tres,
  que sigue en otra línea.

## 1.0.0

- Primera.
''');
    expect(r.map((e) => e.version), ['2.0.0', '1.0.0']);
    expect(r[0].entries.map((e) => e.text), [
      '**Uno:** algo con `código`.',
      'Dos.',
      'Detalle',
      'Tres, que sigue en otra línea.',
    ]);
    expect(r[0].entries[2].isHeading, isTrue);
    expect(r[1].entries.single.text, 'Primera.');
  });

  test('parseChangelog: sin versiones no devuelve nada', () {
    expect(parseChangelog('# Cambios\n\nnada'), isEmpty);
    expect(parseChangelog(''), isEmpty);
  });

  test('inlineSpans: negrita y código', () {
    const base = TextStyle();
    final spans = inlineSpans('a **b** c `d` e', base).cast<TextSpan>();
    expect(spans.map((s) => s.text), ['a ', 'b', ' c ', 'd', ' e']);
    expect(spans[1].style!.fontWeight, FontWeight.bold);
    expect(spans[3].style!.fontFamily, 'Consolas');
  });

  testWidgets('el CHANGELOG real incluido en la app se lee y muestra la versión actual', (t) async {
    await t.binding.setSurfaceSize(const Size(1000, 900));
    await t.pumpWidget(const MaterialApp(home: ChangelogPage()));
    await t.pumpAndSettle();
    expect(find.text('Versión ${AppInfo.version} (la que usas)'), findsOneWidget);
  });

  testWidgets('Acerca de tiene el botón «Registro de cambios» que abre la página', (t) async {
    await t.binding.setSurfaceSize(const Size(1200, 900));
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => Scaffold(
          body: ElevatedButton(onPressed: () => showAboutClearTube(c), child: const Text('abrir')),
        ),
      ),
    ));
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    await t.tap(find.text('Registro de cambios'));
    // El asset se lee con E/S real: se deja avanzar el reloj a pasos hasta que se muestra.
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 400));
    }
    expect(find.text('Registro de cambios'), findsOneWidget); // título de la nueva página
    expect(find.text('Versión ${AppInfo.version} (la que usas)'), findsOneWidget);
  });
}
