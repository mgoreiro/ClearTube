import 'package:cleartube/stall_monitor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final t0 = DateTime(2027, 1, 1, 12);
  DateTime at(int s) => t0.add(Duration(seconds: s));

  test('tres cortes en un minuto recomiendan bajar', () {
    final m = StallMonitor();
    expect(m.onBuffering(at(0), playing: true), isFalse);
    expect(m.onBuffering(at(10), playing: true), isFalse);
    expect(m.onBuffering(at(20), playing: true), isTrue);
  });

  test('cortes espaciados no cuentan', () {
    final m = StallMonitor();
    for (var i = 0; i < 6; i++) {
      expect(m.onBuffering(at(i * 40), playing: true), isFalse);
    }
  });

  test('en pausa no cuenta', () {
    final m = StallMonitor();
    for (var i = 0; i < 5; i++) {
      expect(m.onBuffering(at(i), playing: false), isFalse);
    }
  });

  test('tras quiet() se ignoran los cortes un rato y luego vuelve a contar', () {
    final m = StallMonitor()..quiet(at(0), const Duration(seconds: 15));
    expect(m.onBuffering(at(1), playing: true), isFalse);
    expect(m.onBuffering(at(2), playing: true), isFalse);
    expect(m.onBuffering(at(3), playing: true), isFalse);
    expect(m.onBuffering(at(20), playing: true), isFalse);
    expect(m.onBuffering(at(21), playing: true), isFalse);
    expect(m.onBuffering(at(22), playing: true), isTrue);
  });

  test('tras recomendar, el contador empieza de cero', () {
    final m = StallMonitor();
    m.onBuffering(at(0), playing: true);
    m.onBuffering(at(1), playing: true);
    expect(m.onBuffering(at(2), playing: true), isTrue);
    expect(m.onBuffering(at(3), playing: true), isFalse);
  });

  test('nextLower elige la inmediatamente inferior y respeta el suelo', () {
    expect(StallMonitor.nextLower(1080, [2160, 1440, 1080, 720, 480, 360, 240]), 720);
    expect(StallMonitor.nextLower(720, [1080, 720, 480, 360, 240]), 480);
    expect(StallMonitor.nextLower(360, [720, 480, 360, 240]), isNull);
    expect(StallMonitor.nextLower(480, [480, 240, 144]), isNull);
  });
}
