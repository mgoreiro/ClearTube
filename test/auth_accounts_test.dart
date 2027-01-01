import 'dart:convert';

import 'package:cleartube/auth.dart';
import 'package:cleartube/tv_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _MemStore implements TokenStore {
  String? data;
  @override
  Future<String?> read() async => data;
  @override
  Future<void> write(String json) async => data = json;
  @override
  Future<void> delete() async => data = null;
}

http.Client _fakeGoogle(List<String> revoked) => MockClient((req) async {
      if (req.url.host == 'oauth2.googleapis.com') {
        revoked.add(req.bodyFields['token']!);
        return http.Response('', 200);
      }
      return http.Response('{}', 404);
    });

String _legacy() => jsonEncode({
      'access_token': 'acc1',
      'refresh_token': 'ref1',
      'expires_at': DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch,
    });

String _two() => jsonEncode({
      'version': 2,
      'active': 'b',
      'accounts': [
        {'id': 'a', 'name': 'Miguel', 'access_token': 'x', 'refresh_token': 'rA', 'expires_at': 0},
        {'id': 'b', 'name': 'Mi canal', 'access_token': 'y', 'refresh_token': 'rB', 'expires_at': 0},
      ],
    });

void main() {
  test('el formato antiguo (un token) se migra a una cuenta', () async {
    final store = _MemStore()..data = _legacy();
    final auth = YtAuth(store, client: _fakeGoogle([]));
    await auth.load();
    expect(auth.isLoggedIn, isTrue);
    expect(auth.accounts, hasLength(1));
    expect(auth.active!.refreshToken, 'ref1');
    expect(auth.active!.name, isNull);
  });

  test('varias cuentas: se lee cuál está activa y se puede cambiar', () async {
    final store = _MemStore()..data = _two();
    final auth = YtAuth(store, client: _fakeGoogle([]));
    await auth.load();
    expect(auth.accounts.map((a) => a.name), ['Miguel', 'Mi canal']);
    expect(auth.active!.id, 'b');
    await auth.switchTo('a');
    expect(auth.active!.name, 'Miguel');
    // Persistido: al recargar sigue la elegida.
    final again = YtAuth(store, client: _fakeGoogle([]));
    await again.load();
    expect(again.active!.id, 'a');
  });

  test('quitar la cuenta activa revoca su token y pasa a otra', () async {
    final revoked = <String>[];
    final store = _MemStore()..data = _two();
    final auth = YtAuth(store, client: _fakeGoogle(revoked));
    await auth.load();
    await auth.logout(); // activa = b
    expect(revoked, ['rB']);
    expect(auth.accounts, hasLength(1));
    expect(auth.active!.id, 'a');
    expect(jsonDecode(store.data!)['accounts'], hasLength(1));
  });

  test('quitar la última cuenta borra lo guardado', () async {
    final store = _MemStore()..data = _legacy();
    final auth = YtAuth(store, client: _fakeGoogle([]));
    await auth.load();
    await auth.logout();
    expect(auth.isLoggedIn, isFalse);
    expect(store.data, isNull);
  });

  test('setProfile guarda el nombre y la foto', () async {
    final store = _MemStore()..data = _legacy();
    final auth = YtAuth(store, client: _fakeGoogle([]));
    await auth.load();
    await auth.setProfile(auth.active!.id, name: 'Ana', avatar: 'https://x/y.jpg');
    final again = YtAuth(store, client: _fakeGoogle([]));
    await again.load();
    expect(again.active!.name, 'Ana');
    expect(again.active!.avatar, 'https://x/y.jpg');
  });

  test('datos corruptos: sin sesión y sin romper', () async {
    final store = _MemStore()..data = 'esto no es json';
    final auth = YtAuth(store, client: _fakeGoogle([]));
    await auth.load();
    expect(auth.isLoggedIn, isFalse);
  });

  group('perfil de la cuenta (respuesta de accounts_list)', () {
    Map<String, dynamic> resp(List<Map<String, dynamic>> items) => {
          'contents': [
            {
              'accountSectionListRenderer': {
                'contents': [
                  {
                    'accountItemSectionRenderer': {
                      'contents': [
                        for (final i in items) {'accountItem': i},
                      ],
                    },
                  },
                ],
              },
            },
          ],
        };

    test('toma la cuenta seleccionada', () {
      final p = TvApi.parseAccountProfile(resp([
        {'accountName': {'simpleText': 'Personal'}, 'isSelected': false},
        {
          'accountName': {'simpleText': 'Mi canal'},
          'accountByline': {'simpleText': '@micanal'},
          'accountPhoto': {'thumbnails': [{'url': '//yt3.ggpht.com/a'}, {'url': '//yt3.ggpht.com/b'}]},
          'isSelected': true,
        },
      ]))!;
      expect(p.name, 'Mi canal');
      expect(p.byline, '@micanal');
      expect(p.avatar, 'https://yt3.ggpht.com/b');
    });

    test('sin ninguna seleccionada, la primera', () {
      final p = TvApi.parseAccountProfile(resp([
        {'accountName': {'runs': [{'text': 'Ana'}]}},
      ]))!;
      expect(p.name, 'Ana');
    });

    test('respuesta desconocida: null', () {
      expect(TvApi.parseAccountProfile({'otra': 1}), isNull);
    });
  });
}
