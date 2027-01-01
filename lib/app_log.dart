// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:path_provider/path_provider.dart';

import 'log_util.dart';

// Se reexporta para que `import 'app_log.dart'` siga dando redact() y traced().
export 'log_util.dart';

/// Log de aplicación a archivo, con rotación.
///
/// Qué se escribe en cada línea:
///   hora · nivel · clase · mensaje  (+ error y traza si los hay)
/// Dónde está el archivo: [logFile]. Qué no se escribe: ver [redact].
class AppLog {
  AppLog._();

  static const _maxBytes = 1024 * 1024; // 1 MB por archivo
  static const _files = 3; // cleartube.log, .1, .2

  static File? _file;
  static Directory? _dir;
  static int _written = 0;

  static File? get logFile => _file;
  static Directory? get logDir => _dir;

  /// Prepara el archivo y engancha el sistema de logs. Llamar una vez al
  /// arrancar, antes de runApp.
  static Future<void> init() async {
    // En depuración se ve todo; en release, solo información y errores.
    Logger.root.level = kDebugMode ? Level.ALL : Level.INFO;

    try {
      final support = await getApplicationSupportDirectory();
      _dir = Directory('${support.path}${Platform.pathSeparator}logs')
        ..createSync(recursive: true);
      _file = File('${_dir!.path}${Platform.pathSeparator}cleartube.log');
      _rotate();
      _written = _file!.existsSync() ? _file!.lengthSync() : 0;
    } catch (e) {
      // Sin archivo, el log sigue saliendo por la consola.
      debugPrint('AppLog: no se pudo crear el archivo de log: $e');
    }

    Logger.root.onRecord.listen(_write);

    final log = Logger('App');
    log.info('════════ Arranque de ClearTube ════════');
    log.info('Sistema: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}');
    log.info('Ejecutable: ${Platform.resolvedExecutable}');
    log.info('Modo: ${kDebugMode ? 'depuración' : 'release'} · log en: ${_file?.path}');
    await logNetworkInterfaces('arranque');
  }

  /// Anota qué adaptadores de red están activos (solo nombres, sin IPs).
  /// Sirve para saber si había una VPN en marcha cuando algo falló: un 403
  /// de googlevideo es la firma típica de que la petición de la URL y su
  /// descarga salieron por rutas distintas (ver docs/VPN-y-bloqueo-de-bots.md).
  static Future<void> logNetworkInterfaces([String contexto = '']) async {
    final log = Logger('Red');
    try {
      final list = await NetworkInterface.list(includeLoopback: false);
      final names = list.map((i) => i.name).toList()..sort();
      final vpn = names.where(
          (n) => RegExp(r'vpn|wintun|wireguard|tap|tun|ppp|nord|proton|avast|zerotier|openvpn',
                  caseSensitive: false)
              .hasMatch(n));
      log.info('Adaptadores activos${contexto.isEmpty ? '' : ' ($contexto)'}: '
          '${names.join(', ')}'
          '${vpn.isEmpty ? '' : '  ⚠ posibles VPN: ${vpn.join(', ')}'}');
    } catch (e) {
      log.warning('No se pudieron listar los adaptadores de red: $e');
    }
  }

  static void _rotate() {
    final f = _file;
    if (f == null || !f.existsSync() || f.lengthSync() < _maxBytes) return;
    final last = File('${f.path}.${_files - 1}');
    if (last.existsSync()) last.deleteSync();
    for (var i = _files - 2; i >= 1; i--) {
      final src = File('${f.path}.$i');
      if (src.existsSync()) src.renameSync('${f.path}.${i + 1}');
    }
    f.renameSync('${f.path}.1');
  }

  static void _write(LogRecord r) {
    final b = StringBuffer()
      ..write(r.time.toIso8601String())
      ..write(' ')
      ..write(r.level.name.padRight(7))
      ..write(' ')
      ..write(r.loggerName.padRight(12))
      ..write(' ')
      ..write(r.message);
    if (r.error != null) b.write('\n    error: ${r.error}');
    if (r.stackTrace != null) {
      b.write('\n    ${r.stackTrace.toString().trimRight().replaceAll('\n', '\n    ')}');
    }
    final line = redact(b.toString());

    if (kDebugMode) debugPrint(line);

    final f = _file;
    if (f == null) return;
    try {
      if (_written >= _maxBytes) {
        _rotate();
        _written = 0;
      }
      final text = '$line\n';
      // Se vacía a disco en los errores (por si la app se cae justo después),
      // salvo los de mpv: en modo trace son miles y bloquearían la interfaz.
      f.writeAsStringSync(text,
          mode: FileMode.append,
          flush: r.level >= Level.SEVERE && r.loggerName != 'mpv');
      _written += text.length;
    } catch (_) {
      // Escribir el log nunca debe tumbar la app.
    }
  }

  /// Últimas [lines] líneas del log, para "Copiar diagnóstico".
  static String tail({int lines = 300}) {
    final f = _file;
    if (f == null || !f.existsSync()) return '(no hay archivo de log)';
    final all = f.readAsLinesSync();
    return all.skip(all.length > lines ? all.length - lines : 0).join('\n');
  }
}
