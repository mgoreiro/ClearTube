// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

/// Dónde se guardan los tokens. En la app: almacén seguro del sistema
/// (Credential Manager en Windows, Keychain en macOS/iOS, libsecret en Linux).
abstract class TokenStore {
  Future<String?> read();
  Future<void> write(String json);
  Future<void> delete();
}

/// Para pruebas y herramientas de línea de comandos.
class FileTokenStore implements TokenStore {
  FileTokenStore(this.file);
  final File file;

  @override
  Future<String?> read() async => await file.exists() ? file.readAsString() : null;

  @override
  Future<void> write(String json) async {
    await file.parent.create(recursive: true);
    await file.writeAsString(json);
  }

  @override
  Future<void> delete() async {
    if (await file.exists()) await file.delete();
  }
}

/// Login estilo "TV" (OAuth device code), el mismo que usa SmartTube:
/// la app muestra un código y el usuario lo introduce en youtube.com/activate.
/// Con la sesión iniciada YouTube no pide la prueba anti-bot.
///
/// Los identificadores de cliente son los públicos de la app de YouTube TV.
/// Una identidad guardada (cuenta personal o canal de marca): cada una tiene
/// su propio token. Cuál de ellas es la que se autoriza se elige en la página
/// de Google al introducir el código.
class Account {
  Account({
    required this.id,
    this.name,
    this.avatar,
    this.accessToken,
    required this.refreshToken,
    DateTime? expiresAt,
  }) : expiresAt = expiresAt ?? DateTime.fromMillisecondsSinceEpoch(0);

  final String id;
  String? name;
  String? avatar;
  String? accessToken;
  String refreshToken;
  DateTime expiresAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        if (name != null) 'name': name,
        if (avatar != null) 'avatar': avatar,
        'access_token': accessToken,
        'refresh_token': refreshToken,
        'expires_at': expiresAt.millisecondsSinceEpoch,
      };

  static Account? fromJson(Object? o) {
    if (o is! Map) return null;
    final refresh = o['refresh_token'];
    final id = o['id'];
    if (refresh is! String || id is! String) return null;
    return Account(
      id: id,
      name: o['name'] as String?,
      avatar: o['avatar'] as String?,
      accessToken: o['access_token'] as String?,
      refreshToken: refresh,
      expiresAt: DateTime.fromMillisecondsSinceEpoch((o['expires_at'] as num?)?.toInt() ?? 0),
    );
  }
}

class YtAuth {
  YtAuth(this.store, {http.Client? client}) : _client = client ?? http.Client();

  static final _log = Logger('Auth');

  final TokenStore store;
  final http.Client _client;

  static const _clientId =
      '861556708454-d6dlm3lh05idd8npek18k6be8ba3oc68.apps.googleusercontent.com';
  static const _clientSecret = 'SboVhoG9s0rNafixCSGGKXAT';
  static const _scope =
      'http://gdata.youtube.com https://www.googleapis.com/auth/youtube-paid-content';
  static const _deviceUrl = 'https://www.youtube.com/o/oauth2/device/code';
  static const _tokenUrl = 'https://www.youtube.com/o/oauth2/token';

  final _accounts = <Account>[];
  String? _activeId;

  /// Cuentas guardadas (solo lectura).
  List<Account> get accounts => List.unmodifiable(_accounts);

  /// La cuenta en uso, o null si no hay ninguna.
  Account? get active {
    for (final a in _accounts) {
      if (a.id == _activeId) return a;
    }
    return null;
  }

  bool get isLoggedIn => active != null;

  static String _newId() => List.generate(
          6, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'))
      .join();

  Future<void> load() async {
    try {
      final raw = await store.read();
      if (raw == null) {
        _log.info('Sin sesión guardada');
        return;
      }
      parseStored(raw);
      _log.info('Sesión recuperada del almacén seguro (${_accounts.length} cuenta(s))');
    } catch (e) {
      // Datos corruptos o almacén no disponible: se pide iniciar sesión de nuevo.
      _log.warning('No se pudo leer la sesión guardada: $e');
    }
  }

  /// Interpreta lo guardado: formato nuevo (varias cuentas) o el de las
  /// versiones anteriores (un único token).
  void parseStored(String raw) {
    _accounts.clear();
    _activeId = null;
    final j = jsonDecode(raw) as Map;
    if (j['accounts'] is List) {
      for (final o in j['accounts'] as List) {
        final a = Account.fromJson(o);
        if (a != null) _accounts.add(a);
      }
      final act = j['active'];
      _activeId = _accounts.any((a) => a.id == act) ? act as String : _accounts.firstOrNull?.id;
    } else if (j['refresh_token'] is String) {
      final a = Account(
        id: _newId(),
        accessToken: j['access_token'] as String?,
        refreshToken: j['refresh_token'] as String,
        expiresAt: DateTime.fromMillisecondsSinceEpoch((j['expires_at'] as num?)?.toInt() ?? 0),
      );
      _accounts.add(a);
      _activeId = a.id;
    }
  }

  /// Cambia a otra cuenta guardada.
  Future<void> switchTo(String id) async {
    if (!_accounts.any((a) => a.id == id)) return;
    _activeId = id;
    await _save();
    _log.info('Cuenta activa cambiada (${_accounts.length} guardadas)');
  }

  /// Guarda el nombre y la foto de una cuenta (se obtienen de YouTube).
  Future<void> setProfile(String id, {String? name, String? avatar}) async {
    for (final a in _accounts) {
      if (a.id != id) continue;
      if (name != null) a.name = name;
      if (avatar != null) a.avatar = avatar;
    }
    await _save();
  }

  /// Quita una cuenta: revoca su token en Google y la borra de lo guardado.
  Future<void> remove(String id) async {
    final i = _accounts.indexWhere((a) => a.id == id);
    if (i < 0) return;
    final refresh = _accounts[i].refreshToken;
    _accounts.removeAt(i);
    if (_activeId == id) _activeId = _accounts.firstOrNull?.id;
    try {
      final r = await _client.post(
        Uri.parse('https://oauth2.googleapis.com/revoke'),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {'token': refresh},
      );
      _log.info('Revocación del token → HTTP ${r.statusCode}');
    } catch (e) {
      _log.warning('No se pudo revocar el token (se borra igualmente en local): $e');
    }
    if (_accounts.isEmpty) {
      await store.delete();
    } else {
      await _save();
    }
    _log.info('Cuenta quitada (quedan ${_accounts.length})');
  }

  /// Cierra la sesión de la cuenta en uso.
  Future<void> logout() async {
    final a = active;
    if (a != null) await remove(a.id);
  }

  Future<void> _save() => store.write(jsonEncode({
        'version': 2,
        'active': _activeId,
        'accounts': [for (final a in _accounts) a.toJson()],
      }));

  /// Paso 1: pide un código para mostrar al usuario.
  Future<DeviceCode> startLogin() async {
    final deviceId = List.generate(
            16, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'))
        .join();
    final r = await _client.post(
      Uri.parse(_deviceUrl),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'client_id': _clientId,
        'scope': _scope,
        'device_id': deviceId,
        'model_name': 'ytlr::',
      }),
    );
    _log.info('Petición de código de dispositivo → HTTP ${r.statusCode}');
    if (r.statusCode != 200) {
      throw HttpException('No se pudo iniciar el login (${r.statusCode})');
    }
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    return DeviceCode(
      deviceCode: j['device_code'] as String,
      userCode: j['user_code'] as String,
      verificationUrl: j['verification_url'] as String,
      interval: (j['interval'] as num?)?.toInt() ?? 5,
      expiresIn: (j['expires_in'] as num?)?.toInt() ?? 1800,
    );
  }

  /// Paso 2: espera a que el usuario autorice el código.
  Future<void> completeLogin(DeviceCode code, {bool Function()? isCancelled}) async {
    final deadline = DateTime.now().add(Duration(seconds: code.expiresIn));
    var interval = code.interval;
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(Duration(seconds: interval));
      if (isCancelled?.call() ?? false) throw StateError('Login cancelado');
      final r = await _client.post(
        Uri.parse(_tokenUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'client_id': _clientId,
          'client_secret': _clientSecret,
          'code': code.deviceCode,
          'grant_type': 'http://oauth.net/grant_type/device/1.0',
        }),
      );
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      switch (j['error']) {
        case null:
          await _store(j);
          _log.info('Login completado');
          return;
        case 'authorization_pending':
          break;
        case 'slow_down':
          interval += 5;
        case 'access_denied':
          throw StateError('Acceso denegado por el usuario');
        case 'expired_token':
          throw StateError('El código ha caducado');
        default:
          throw StateError('Error de login: ${j['error']}');
      }
    }
    throw TimeoutException('El código ha caducado');
  }

  /// Guarda los tokens recibidos. Sin [account] se crea una cuenta nueva y se
  /// activa (login); con [account] se renuevan los de esa cuenta.
  Future<void> _store(Map<String, dynamic> j, {Account? account}) async {
    final expires = DateTime.now()
        .add(Duration(seconds: ((j['expires_in'] as num?) ?? 3600).toInt() - 60));
    if (account != null) {
      account.accessToken = j['access_token'] as String;
      account.refreshToken = (j['refresh_token'] as String?) ?? account.refreshToken;
      account.expiresAt = expires;
    } else {
      final a = Account(
        id: _newId(),
        accessToken: j['access_token'] as String,
        refreshToken: j['refresh_token'] as String,
        expiresAt: expires,
      );
      _accounts.add(a);
      _activeId = a.id;
    }
    await _save();
  }

  /// Token válido de la cuenta en uso, renovándolo si ha caducado. Null si no
  /// hay sesión.
  Future<String?> accessToken() async {
    final acc = active;
    if (acc == null) return null;
    if (DateTime.now().isAfter(acc.expiresAt) || acc.accessToken == null) {
      final r = await _client.post(
        Uri.parse(_tokenUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'client_id': _clientId,
          'client_secret': _clientSecret,
          'refresh_token': acc.refreshToken,
          'grant_type': 'refresh_token',
        }),
      );
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      if (j['error'] != null) {
        _log.warning('Renovación rechazada (${j['error']}): se quita la cuenta');
        await remove(acc.id);
        return null;
      }
      await _store(j, account: acc);
      _log.info('Token renovado');
    }
    return acc.accessToken;
  }
}

class DeviceCode {
  DeviceCode({
    required this.deviceCode,
    required this.userCode,
    required this.verificationUrl,
    required this.interval,
    required this.expiresIn,
  });

  final String deviceCode;
  final String userCode;
  final String verificationUrl;
  final int interval;
  final int expiresIn;
}

/// Cliente HTTP que añade el token a las peticiones dirigidas a YouTube.
class AuthHttpClient extends http.BaseClient {
  AuthHttpClient(this._auth, [http.Client? inner]) : _inner = inner ?? http.Client();

  final YtAuth _auth;
  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.url.host.endsWith('youtube.com')) {
      final token = await _auth.accessToken();
      if (token != null) request.headers['Authorization'] = 'Bearer $token';
    }
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}
