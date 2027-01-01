// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_info.dart';

/// Una línea del registro: un punto de la lista o un subtítulo.
class ChangelogEntry {
  const ChangelogEntry(this.text, {this.isHeading = false});
  final String text;
  final bool isHeading;
}

/// Una versión del registro de cambios.
class ChangelogRelease {
  const ChangelogRelease(this.version, this.entries);
  final String version;
  final List<ChangelogEntry> entries;
}

/// Lee `CHANGELOG.md`: `## versión`, `### subtítulo` y `- punto`.
/// Lo demás (título, líneas vacías) se ignora.
List<ChangelogRelease> parseChangelog(String markdown) {
  final out = <ChangelogRelease>[];
  String? version;
  var entries = <ChangelogEntry>[];
  void close() {
    final v = version;
    if (v != null) out.add(ChangelogRelease(v, entries));
  }

  for (final raw in markdown.split('\n')) {
    final line = raw.trimRight();
    if (line.startsWith('## ')) {
      close();
      version = line.substring(3).trim();
      entries = [];
    } else if (version == null) {
      continue;
    } else if (line.startsWith('### ')) {
      entries.add(ChangelogEntry(line.substring(4).trim(), isHeading: true));
    } else if (line.startsWith('- ')) {
      entries.add(ChangelogEntry(line.substring(2).trim()));
    } else if (line.startsWith('  ') && line.trim().isNotEmpty && entries.isNotEmpty && !entries.last.isHeading) {
      // Continuación de un punto en varias líneas.
      final last = entries.removeLast();
      entries.add(ChangelogEntry('${last.text} ${line.trim()}'));
    }
  }
  close();
  return out;
}

/// Convierte `**negrita**` y `` `código` `` en texto con estilo.
List<InlineSpan> inlineSpans(String text, TextStyle base) {
  final spans = <InlineSpan>[];
  var pos = 0;
  for (final m in RegExp(r'\*\*(.+?)\*\*|`(.+?)`').allMatches(text)) {
    if (m.start > pos) spans.add(TextSpan(text: text.substring(pos, m.start), style: base));
    if (m.group(1) != null) {
      spans.add(TextSpan(text: m.group(1), style: base.copyWith(fontWeight: FontWeight.bold)));
    } else {
      spans.add(TextSpan(
        text: m.group(2),
        style: base.copyWith(fontFamily: 'Consolas', backgroundColor: const Color(0x22808080)),
      ));
    }
    pos = m.end;
  }
  if (pos < text.length) spans.add(TextSpan(text: text.substring(pos), style: base));
  return spans;
}

/// Pantalla «Registro de cambios» (se abre desde «Acerca de»).
class ChangelogPage extends StatefulWidget {
  const ChangelogPage({super.key, this.asset = 'CHANGELOG.md'});

  final String asset;

  @override
  State<ChangelogPage> createState() => _ChangelogPageState();
}

class _ChangelogPageState extends State<ChangelogPage> {
  // Se carga una sola vez: crear el Future en build() lo reiniciaría en cada repintado.
  late final Future<String> _text = rootBundle.loadString(widget.asset);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Registro de cambios')),
        body: FutureBuilder<String>(
          future: _text,
          builder: (ctx, snap) {
            if (snap.hasError) {
              return Center(child: Text('No se pudo cargar el registro: ${snap.error}'));
            }
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final releases = parseChangelog(snap.data!);
            if (releases.isEmpty) return const Center(child: Text('Sin cambios registrados.'));
            final base = Theme.of(ctx).textTheme.bodyMedium ?? const TextStyle();
            return ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final r in releases)
                  Card(
                    child: ExpansionTile(
                      initiallyExpanded: r.version == AppInfo.version,
                      shape: const Border(),
                      collapsedShape: const Border(),
                      title: Text(
                        r.version == AppInfo.version ? 'Versión ${r.version} (la que usas)' : 'Versión ${r.version}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final e in r.entries)
                          if (e.isHeading)
                            Padding(
                              padding: const EdgeInsets.only(top: 10, bottom: 4),
                              child: Text(e.text, style: base.copyWith(fontWeight: FontWeight.bold, fontSize: 15)),
                            )
                          else
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Padding(padding: EdgeInsets.only(top: 1, right: 8), child: Text('•')),
                                  Expanded(
                                    child: SelectableText.rich(TextSpan(children: inlineSpans(e.text, base))),
                                  ),
                                ],
                              ),
                            ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      );
}
