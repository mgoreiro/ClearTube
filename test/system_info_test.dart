import 'package:cleartube/system_info.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const gib = 1024 * 1024 * 1024;
  test('equipo potente: 1080p', () {
    expect(SystemInfo.recommendedHeight(ramBytes: 16 * gib, screenHeightPx: 1080), 1080);
    expect(SystemInfo.recommendedHeight(ramBytes: 8 * gib, screenHeightPx: 1440), 1080);
  });
  test('poca RAM: 720p (un portátil de 4 GB informa ~3,9 GiB)', () {
    expect(SystemInfo.recommendedHeight(ramBytes: (3.9 * gib).round(), screenHeightPx: 1080), 720);
    expect(SystemInfo.recommendedHeight(ramBytes: 4 * gib), 720);
  });
  test('muy poca RAM: 480p', () {
    expect(SystemInfo.recommendedHeight(ramBytes: 2 * gib, screenHeightPx: 1080), 480);
  });
  test('pantalla pequeña: 720p aunque sobre RAM', () {
    expect(SystemInfo.recommendedHeight(ramBytes: 16 * gib, screenHeightPx: 768), 720);
  });
  test('sin datos: 1080p', () {
    expect(SystemInfo.recommendedHeight(), 1080);
  });
}
