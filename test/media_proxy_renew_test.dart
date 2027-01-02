import 'dart:async';
import 'dart:io';

import 'package:cleartube/media_proxy.dart';
import 'package:flutter_test/flutter_test.dart';

/// «googlevideo» falso: /old da siempre 403 y /new sirve los bytes pedidos.
Future<HttpServer> _fakeGoogle(List<String> hits) async {
  final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  s.listen((req) async {
    hits.add(req.uri.path);
    if (req.uri.path != '/new') {
      req.response.statusCode = 403;
      await req.response.close();
      return;
    }
    final m = RegExp(r'bytes=(\d+)-(\d+)').firstMatch(req.headers.value('range') ?? '')!;
    const total = 3000;
    final a = int.parse(m.group(1)!);
    final b = int.parse(m.group(2)!).clamp(0, total - 1);
    req.response
      ..statusCode = 206
      ..headers.set('content-range', 'bytes $a-$b/$total')
      ..headers.set('content-type', 'video/mp4')
      ..add(List.filled(b - a + 1, 7));
    await req.response.close();
  });
  return s;
}

Future<(int, int)> _get(String url) async {
  final c = HttpClient();
  try {
    final r = await (await c.getUrl(Uri.parse(url))).close();
    var n = 0;
    await for (final b in r) {
      n += b.length;
    }
    return (r.statusCode, n);
  } finally {
    c.close(force: true);
  }
}

void main() {
  test('con 403 persistentes el proxy renueva las URLs y sigue sirviendo', () async {
    final hits = <String>[];
    final g = await _fakeGoogle(hits);
    final base = 'http://127.0.0.1:${g.port}';
    final proxy = MediaProxy();
    MediaProxy.useHttpClient = true;
    var refreshed = 0;
    proxy.refreshUrls = () async {
      refreshed++;
      return {'video': '$base/new'};
    };
    await proxy.start();
    final local = proxy.register('$base/old');
    final (status, bytes) = await _get(local).timeout(const Duration(seconds: 60));
    expect(status, 200);
    expect(bytes, 3000);
    expect(refreshed, 1);
    expect(hits.where((h) => h == '/new'), isNotEmpty);
    await proxy.stop();
    await g.close(force: true);
  }, timeout: const Timeout(Duration(seconds: 90)));

  test('sin refreshUrls el 403 se devuelve tras agotar los reintentos', () async {
    final g = await _fakeGoogle([]);
    final proxy = MediaProxy();
    MediaProxy.useHttpClient = true;
    await proxy.start();
    final local = proxy.register('http://127.0.0.1:${g.port}/old');
    final (status, _) = await _get(local).timeout(const Duration(seconds: 80));
    expect(status, 403);
    await proxy.stop();
    await g.close(force: true);
  }, timeout: const Timeout(Duration(seconds: 100)));
}
