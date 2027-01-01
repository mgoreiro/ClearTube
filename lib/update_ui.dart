// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:logging/logging.dart';

import 'app_info.dart';
import 'open_url.dart';
import 'settings.dart';
import 'updater.dart';

final _log = Logger('Actualizaciones');

/// Busca una versión nueva y, si la hay, muestra el diálogo.
/// [manual]: desde «Acerca de»; avisa también si ya se está al día o si falla,
/// y no respeta «omitir esta versión».
Future<void> checkForUpdates(
  BuildContext context,
  AppSettings settings, {
  bool manual = false,
}) async {
  final updater = Updater();
  try {
    final info = await updater.check();
    if (!context.mounted) return;
    if (info == null) {
      if (manual) _snack(context, 'ClearTube ${AppInfo.version} es la última versión.');
      return;
    }
    if (!manual && settings.skippedVersion == info.version) {
      _log.info('Versión ${info.version} omitida por el usuario');
      return;
    }
    await showUpdateDialog(context, settings, updater, info);
  } catch (e) {
    _log.warning('No se pudo buscar actualizaciones: $e');
    if (manual && context.mounted) {
      _snack(context, 'No se pudo comprobar si hay actualizaciones. Revisa tu conexión.');
    }
  } finally {
    updater.dispose();
  }
}

void _snack(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

Future<void> showUpdateDialog(
    BuildContext context, AppSettings settings, Updater updater, UpdateInfo info) {
  final canInstall =
      Platform.isWindows && info.installerUrl != null && info.expectedSha256 != null;
  double? progress;
  String? error;
  var busy = false;

  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: Text('Hay una versión nueva: ${info.version}'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Tienes la ${AppInfo.version}.'),
              if (info.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text('Novedades', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 200),
                  child: SingleChildScrollView(child: SelectableText(info.notes)),
                ),
              ],
              if (!canInstall) ...[
                const SizedBox(height: 12),
                const Text('Descárgala desde la página de la versión.'),
              ],
              if (busy) ...[
                const SizedBox(height: 16),
                LinearProgressIndicator(value: progress),
                const SizedBox(height: 4),
                const Text('Descargando y verificando…'),
              ],
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(error!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.of(ctx).pop(),
            child: const Text('Más tarde'),
          ),
          TextButton(
            onPressed: busy
                ? null
                : () async {
                    settings.skippedVersion = info.version;
                    await settings.save();
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
            child: const Text('Omitir esta versión'),
          ),
          if (!canInstall)
            FilledButton(
              onPressed: () => openUrl(info.pageUrl),
              child: const Text('Abrir la página'),
            )
          else
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      setLocal(() {
                        busy = true;
                        error = null;
                        progress = null;
                      });
                      try {
                        final f = await updater.download(info, onProgress: (got, total) {
                          if (total != null && total > 0 && ctx.mounted) {
                            setLocal(() => progress = got / total);
                          }
                        });
                        await Updater.launchInstaller(f);
                        // El instalador sustituye los archivos: hay que cerrar la app.
                        exit(0);
                      } catch (e) {
                        _log.warning('Fallo al actualizar: $e');
                        if (ctx.mounted) {
                          setLocal(() {
                            busy = false;
                            error = 'No se pudo actualizar: $e';
                          });
                        }
                      }
                    },
              child: const Text('Actualizar ahora'),
            ),
        ],
      ),
    ),
  );
}
