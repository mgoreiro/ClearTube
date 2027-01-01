import 'dart:io';

import 'package:cleartube/play_queue.dart';
import 'package:cleartube/resume_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late File file;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('cleartube_resume');
    file = File('${dir.path}/resume.json');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  ResumeStore store() => ResumeStore(() async => file);
  Duration m(int min, [int s = 0]) => Duration(minutes: min, seconds: s);

  test('reglas: qué merece recordarse', () {
    expect(ResumeStore.shouldRemember(m(5), m(20)), isTrue);
    expect(ResumeStore.shouldRemember(const Duration(seconds: 10), m(20)), isFalse); // muy al principio
    expect(ResumeStore.shouldRemember(m(19, 50), m(20)), isFalse); // casi acabado
    expect(ResumeStore.shouldRemember(const Duration(seconds: 20), const Duration(seconds: 40)), isFalse); // corto
    expect(ResumeStore.isFinished(m(19, 45), m(20)), isTrue);
    expect(ResumeStore.isFinished(m(10), m(20)), isFalse);
    expect(ResumeStore.isFinished(m(10), Duration.zero), isFalse); // directo: sin duración
  });

  test('guarda, relee y olvida', () async {
    final a = store();
    await a.load();
    await a.update('abc', m(7, 30), m(30));
    final b = store();
    await b.load();
    expect(b.positionFor('abc'), m(7, 30));
    await b.update('abc', m(29, 50), m(30)); // acabado → se olvida
    final c = store();
    await c.load();
    expect(c.positionFor('abc'), isNull);
  });

  test('no reescribe por cambios de menos de 5 s', () async {
    final a = store();
    await a.load();
    await a.update('abc', m(5), m(30));
    final t1 = file.lastModifiedSync();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await a.update('abc', m(5, 2), m(30));
    expect(file.lastModifiedSync(), t1);
  });

  test('límite de entradas: se olvidan las más antiguas', () async {
    final a = store();
    await a.load();
    for (var i = 0; i < ResumeStore.maxEntries + 20; i++) {
      await a.update('v$i', m(5), m(30));
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    final b = store();
    await b.load();
    expect(b.positionFor('v0'), isNull);
    expect(b.positionFor('v${ResumeStore.maxEntries + 19}'), m(5));
  });

  test('archivo corrupto: se empieza de cero sin romper', () async {
    file.writeAsStringSync('esto no es json');
    final a = store();
    await a.load();
    expect(a.positionFor('x'), isNull);
    await a.update('x', m(5), m(30));
    expect(a.positionFor('x'), m(5));
  });

  test('cola: avanzar, retroceder y límites', () {
    final q = PlayQueue<String>()..set(['a', 'b', 'c'], 1);
    expect(q.current, 'b');
    expect(q.peekNext, 'c');
    expect(q.peekPrevious, 'a');
    expect(q.moveNext(), 'c');
    expect(q.hasNext, isFalse);
    expect(q.moveNext(), isNull);
    expect(q.movePrevious(), 'b');
    expect(q.movePrevious(), 'a');
    expect(q.movePrevious(), isNull);
    q.clear();
    expect(q.current, isNull);
    expect(q.hasNext, isFalse);
  });

  test('cola: índice fuera de rango deja la cola vacía de posición', () {
    final q = PlayQueue<int>()..set([1, 2], 5);
    expect(q.current, isNull);
    expect(q.hasNext, isFalse);
  });
}
