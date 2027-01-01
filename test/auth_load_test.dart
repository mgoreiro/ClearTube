import 'dart:convert';
import 'dart:io';

import 'package:cleartube/auth.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('cleartube_auth'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<YtAuth> load(Object data) async {
    final f = File('${dir.path}/s.json')..writeAsStringSync(jsonEncode(data));
    final a = YtAuth(FileTokenStore(f));
    await a.load();
    return a;
  }

  test('formato de siempre: un token', () async {
    final a = await load({'access_token': 'x', 'refresh_token': 'r', 'expires_at': 0});
    expect(a.isLoggedIn, isTrue);
  });

  test('formato de una build intermedia (lista de cuentas): usa la activa', () async {
    final a = await load({
      'version': 2,
      'active': 'b',
      'accounts': [
        {'id': 'a', 'access_token': 'x', 'refresh_token': 'rA', 'expires_at': 0},
        {'id': 'b', 'access_token': 'y', 'refresh_token': 'rB', 'expires_at': 0},
      ],
    });
    expect(a.isLoggedIn, isTrue);
  });

  test('sin fichero: sin sesión', () async {
    final a = YtAuth(FileTokenStore(File('${dir.path}/no.json')));
    await a.load();
    expect(a.isLoggedIn, isFalse);
  });
}
