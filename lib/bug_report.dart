// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';

import 'app_info.dart';
import 'app_log.dart';
import 'extractor.dart';
import 'log_util.dart';
import 'open_url.dart';

/// Datos de un informe de problema listo para enviar.
class IssueDraft {
  IssueDraft({required this.title, required this.body, required this.fullLog});

  final String title;

  /// Cuerpo que viaja en la dirección del navegador (con un extracto del log).
  final String body;

  /// Las últimas líneas del log completas, que se copian al portapapeles.
  final String fullLog;

  String get url => '${AppInfo.issuesUrl}/new?title=${Uri.encodeQueryComponent(title)}'
      '&body=${Uri.encodeQueryComponent(body)}';
}

/// Construye el informe. Puro (sin E/S) para poder probarlo.
///
/// El navegador limita la longitud de la dirección (~8 000 bytes), así que el
/// cuerpo lleva solo las líneas más recientes que quepan; el log completo se
/// deja en el portapapeles para pegarlo en el issue.
IssueDraft buildIssueDraft({
  required String description,
  required String contact,
  required String? videoId,
  required String? videoTitle,
  required String? quality,
  required String client,
  required String os,
  required List<String> logLines,
  int maxUrlLength = 7000,
}) {
  final desc = description.trim();
  final title = desc.isEmpty
      ? 'Problema con la versión ${AppInfo.version}'
      : (desc.length > 70 ? '${desc.substring(0, 67)}…' : desc).replaceAll('\n', ' ');

  final head = StringBuffer()
    ..writeln('### Qué ha pasado')
    ..writeln(desc.isEmpty ? '(sin descripción)' : desc)
    ..writeln()
    ..writeln('### Contexto')
    ..writeln('- Versión de ClearTube: ${AppInfo.version}')
    ..writeln('- Sistema: $os')
    ..writeln('- Cliente de YouTube: $client');
  if (videoId != null) {
    head.writeln('- Vídeo: https://youtu.be/$videoId'
        '${videoTitle == null || videoTitle.isEmpty ? '' : ' («${videoTitle.replaceAll('\n', ' ')}»)'}'
        '${quality == null ? '' : ' · calidad $quality'}');
  } else {
    head.writeln('- Vídeo: ninguno en reproducción');
  }
  if (contact.trim().isNotEmpty) head.writeln('- Contacto: ${contact.trim()}');
  head
    ..writeln()
    ..writeln('### Registro (últimas líneas, con direcciones y tokens ocultos)');

  const fence = '```';
  String compose(List<String> lines) =>
      '$head$fence\n${lines.join('\n')}\n$fence\n';

  // Líneas de traza (#0 …) poco útiles para el extracto; el completo las lleva.
  final useful = [for (final l in logLines) if (!l.startsWith('    #')) redact(l)];
  final picked = <String>[];
  for (var i = useful.length - 1; i >= 0; i--) {
    final line = useful[i].length > 260 ? '${useful[i].substring(0, 260)}…' : useful[i];
    final candidate = IssueDraft(title: title, body: compose([line, ...picked]), fullLog: '');
    if (candidate.url.length > maxUrlLength) break;
    picked.insert(0, line);
  }
  return IssueDraft(
    title: title,
    body: compose(picked),
    fullLog: logLines.map(redact).join('\n'),
  );
}

/// Ventana del botón del bicho: explica qué se envía, pide contacto opcional y
/// ofrece Enviar / Cancelar. Enviar abre en el navegador el formulario de
/// nuevo issue ya relleno; el usuario lo confirma allí con su propia cuenta.
Future<void> showBugReportDialog(
  BuildContext context, {
  required String? videoId,
  required String? videoTitle,
  required String? quality,
}) async {
  final log = Logger('UI');
  final desc = TextEditingController();
  final contact = TextEditingController();
  final lines = AppLog.tail(lines: 300).split('\n');
  final os = '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';

  IssueDraft draft() => buildIssueDraft(
        description: desc.text,
        contact: contact.text,
        videoId: videoId,
        videoTitle: videoTitle,
        quality: quality,
        client: Extractor.client,
        os: os,
        logLines: lines,
      );

  final send = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: const Text('Informar de un problema'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Se creará una incidencia en GitHub (repositorio público de ClearTube) con:'),
                const SizedBox(height: 8),
                Text('• El vídeo en reproducción: ${videoId == null ? 'ninguno' : 'youtu.be/$videoId'}'),
                const Text('• Versión de la app, sistema operativo y cliente de YouTube.'),
                const Text('• Las últimas líneas del registro, con direcciones y tokens ocultos.'),
                const Text('• Tu descripción y, si quieres, un dato de contacto.'),
                const SizedBox(height: 8),
                Text(
                  'Todo lo que se envíe será público. No incluyas datos que no quieras compartir. '
                  'Se abrirá tu navegador con el formulario relleno y allí confirmas con tu cuenta de GitHub. '
                  'El registro completo queda copiado en el portapapeles por si quieres pegarlo en la incidencia.',
                  style: TextStyle(color: Theme.of(ctx).colorScheme.onSurfaceVariant, fontSize: 12.5),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: desc,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Qué ha pasado',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => setLocal(() {}),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: contact,
                  decoration: const InputDecoration(
                    labelText: 'Contacto (opcional, será público)',
                    hintText: 'Usuario de GitHub, correo…',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Ver exactamente lo que se enviará'),
                  children: [
                    Container(
                      constraints: const BoxConstraints(maxHeight: 220),
                      width: double.infinity,
                      padding: const EdgeInsets.all(8),
                      color: Colors.black26,
                      child: SingleChildScrollView(
                        child: SelectableText(
                          draft().body,
                          style: const TextStyle(fontFamily: 'Consolas', fontSize: 11),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Enviar')),
        ],
      ),
    ),
  );

  if (send != true) {
    log.info('Informe de problema cancelado');
    return;
  }
  final d = draft();
  log.info('Informe de problema: abriendo GitHub (${d.body.length} caracteres en el cuerpo)');
  await Clipboard.setData(ClipboardData(text: d.fullLog));
  await openUrl(d.url);
  if (context.mounted) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(const SnackBar(
        content: Text('Se ha abierto GitHub. El registro completo está en el portapapeles (Ctrl+V).'),
      ));
  }
}
