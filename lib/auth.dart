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
class YtAuth {
  YtAuth(this.store);

  static final _log = Logger('Auth');

  final TokenStore store;

  static const _clientId =
      '861556708454-d6dlm3lh05idd8npek18k6be8ba3oc68.apps.googleusercontent.com';
  static const _clientSecret = 'SboVhoG9s0rNafixCSGGKXAT';
  static const _scope =
      'http://gdata.youtube.com https://www.googleapis.com/auth/youtube-paid-content';
  static const _deviceUrl = 'https://www.youtube.com/o/oauth2/device/code';
  static const _tokenUrl = 'https://www.youtube.com/o/oauth2/token';

  String? _accessToken;
  String? _refreshToken;
  DateTime _expiresAt = DateTime.fromMillisecondsSinceEpoch(0);

  bool get isLoggedIn => _refreshToken != null;

  Future<void> load() async {
    try {
      final raw = await store.read();
      if (raw == null) {
        _log.info('Sin sesión guardada');
        return;
      }
      var j = jsonDecode(raw) as Map;
      // Una build intermedia (no publicada) guardaba una lista de cuentas: se
      // aprovecha la activa para no cerrar la sesión a quien la probó.
      final list = j['accounts'];
      if (list is List && list.isNotEmpty) {
        final act = j['active'];
        j = (list.firstWhere((a) => a is Map && a['id'] == act, orElse: () => list.first) as Map);
      }
      _accessToken = j['access_token'] as String?;
      _refreshToken = j['refresh_token'] as String?;
      _expiresAt = DateTime.fromMillisecondsSinceEpoch(j['expires_at'] as int);
      _log.info('Sesión recuperada del almacén seguro');
    } catch (e) {
      // Datos corruptos o almacén no disponible: se pide iniciar sesión de nuevo.
      _log.warning('No se pudo leer la sesión guardada: $e');
    }
  }

  /// Cierra la sesión: revoca el token en Google y borra lo guardado.
  Future<void> logout() async {
    final refresh = _refreshToken;
    _accessToken = _refreshToken = null;
    if (refresh != null) {
      try {
        final r = await http.post(
          Uri.parse('https://oauth2.googleapis.com/revoke'),
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {'token': refresh},
        );
        _log.info('Revocación del token → HTTP ${r.statusCode}');
      } catch (e) {
        _log.warning('No se pudo revocar el token (se borra igualmente en local): $e');
      }
    }
    await store.delete();
    _log.info('Sesión cerrada');
  }

  Future<void> _save() => store.write(jsonEncode({
        'access_token': _accessToken,
        'refresh_token': _refreshToken,
        'expires_at': _expiresAt.millisecondsSinceEpoch,
      }));

  /// Paso 1: pide un código para mostrar al usuario.
  Future<DeviceCode> startLogin() async {
    final deviceId = List.generate(
            16, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'))
        .join();
    final r = await http.post(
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
      final r = await http.post(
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

  Future<void> _store(Map<String, dynamic> j) async {
    _accessToken = j['access_token'] as String;
    _refreshToken = (j['refresh_token'] as String?) ?? _refreshToken;
    _expiresAt = DateTime.now()
        .add(Duration(seconds: ((j['expires_in'] as num?) ?? 3600).toInt() - 60));
    await _save();
  }

  /// Token válido, renovándolo si ha caducado. Null si no hay sesión.
  Future<String?> accessToken() async {
    if (_refreshToken == null) return null;
    if (DateTime.now().isAfter(_expiresAt) || _accessToken == null) {
      final r = await http.post(
        Uri.parse(_tokenUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'client_id': _clientId,
          'client_secret': _clientSecret,
          'refresh_token': _refreshToken,
          'grant_type': 'refresh_token',
        }),
      );
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      if (j['error'] != null) {
        _log.warning('Renovación rechazada (${j['error']}): se cierra la sesión');
        await logout();
        return null;
      }
      await _store(j);
      _log.info('Token renovado');
    }
    return _accessToken;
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
