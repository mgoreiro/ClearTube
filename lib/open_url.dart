// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:io';

import 'package:logging/logging.dart';

/// Abre [url] en el navegador del sistema.
Future<void> openUrl(String url) async {
  try {
    if (Platform.isWindows) {
      // El "" es el título de la ventana: sin él, `start` confunde la URL.
      await Process.run('cmd', ['/c', 'start', '', url]);
    } else if (Platform.isMacOS) {
      await Process.run('open', [url]);
    } else {
      await Process.run('xdg-open', [url]);
    }
  } catch (e, st) {
    Logger('UI').warning('No se pudo abrir el navegador', e, st);
  }
}
