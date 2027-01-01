// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_info.dart';
import 'changelog.dart';
import 'dependencies.g.dart';
import 'native_components.dart';
import 'open_url.dart';

/// Textos de licencia que se empaquetan como recursos de la app.
const _licenseTexts = <(String, String, String)>[
  ('GNU GPL 3.0 (licencia de ClearTube)', 'LICENSE', 'GPL-3.0-or-later'),
  ('GNU LGPL 2.1 (mpv)', 'third_party/licenses/LGPL-2.1.txt', 'LGPL-2.1'),
  ('GNU LGPL 3.0 (FFmpeg)', 'third_party/licenses/LGPL-3.0.txt', 'LGPL-3.0'),
  ('curl', 'third_party/curl/COPYING.txt', 'curl'),
  ('LibreSSL / OpenSSL', 'third_party/licenses/LibreSSL-COPYING.txt', 'LibreSSL'),
];

/// Registra los textos de los componentes nativos para que aparezcan también
/// en la pantalla estándar de licencias de Flutter (junto a los paquetes Dart).
void registerNativeLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final (title, asset, _) in _licenseTexts) {
      yield LicenseEntryWithLineBreaks([title], await rootBundle.loadString(asset));
    }
  });
}

/// Un enlace en el texto.
class _Link extends StatelessWidget {
  const _Link(this.text, this.url);

  final String text;
  final String url;

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(
          text: text,
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            decoration: TextDecoration.underline,
          ),
          recognizer: TapGestureRecognizer()..onTap = () => openUrl(url),
        ),
      );
}

// ---------------------------------------------------------------------------
// Acerca de
// ---------------------------------------------------------------------------

Future<void> showAboutClearTube(BuildContext context, {VoidCallback? onCheckUpdates}) =>
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.play_circle_outline, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(AppInfo.name),
                  Text('Versión ${AppInfo.version}',
                      style: Theme.of(ctx).textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(AppInfo.tagline),
                const SizedBox(height: 16),
                _row('Desarrollador', const _Link(AppInfo.developer, AppInfo.developerUrl)),
                _row('Código fuente', const _Link(AppInfo.repoUrl, AppInfo.repoUrl)),
                _row('Errores y sugerencias', const _Link(AppInfo.issuesUrl, AppInfo.issuesUrl)),
                _row('Licencia', const _Link(AppInfo.license, AppInfo.licenseUrl)),
                const SizedBox(height: 12),
                const Text(
                  'Software libre: puedes usarlo, estudiarlo, modificarlo y '
                  'redistribuirlo bajo los términos de la GPL 3.0 o posterior. '
                  'Se distribuye SIN GARANTÍA.',
                ),
                const SizedBox(height: 12),
                for (final (name, url, note) in externalServices) ...[
                  Text.rich(TextSpan(children: [
                    TextSpan(text: '$name: ', style: const TextStyle(fontWeight: FontWeight.bold)),
                    TextSpan(text: note),
                  ])),
                  _Link(url, url),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 4),
                Text(AppInfo.copyright, style: Theme.of(ctx).textTheme.bodySmall),
              ],
            ),
          ),
        ),
        actions: [
          if (onCheckUpdates != null)
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                onCheckUpdates();
              },
              child: const Text('Buscar actualizaciones'),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).push(
              MaterialPageRoute<void>(builder: (_) => const ChangelogPage()),
            ),
            child: const Text('Registro de cambios'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).push(
              MaterialPageRoute<void>(builder: (_) => const DependenciesPage()),
            ),
            child: const Text('Dependencias y licencias'),
          ),
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cerrar')),
        ],
      ),
    );

Widget _row(String label, Widget value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          Expanded(child: value),
        ],
      ),
    );

// ---------------------------------------------------------------------------
// Dependencias y licencias
// ---------------------------------------------------------------------------

class DependenciesPage extends StatelessWidget {
  const DependenciesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget header(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
          child: Text(t, style: theme.textTheme.titleMedium),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Dependencias y licencias')),
      body: ListView(
        children: [
          header('Textos completos de las licencias'),
          for (final (title, asset, _) in _licenseTexts)
            ListTile(
              dense: true,
              leading: const Icon(Icons.description_outlined),
              title: Text(title),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => _TextPage(title, asset)),
              ),
            ),
          ListTile(
            dense: true,
            leading: const Icon(Icons.library_books_outlined),
            title: const Text('Licencias de todos los paquetes Dart (pantalla de Flutter)'),
            onTap: () => showLicensePage(
              context: context,
              applicationName: AppInfo.name,
              applicationVersion: AppInfo.version,
              applicationLegalese: AppInfo.copyright,
            ),
          ),
          header('Componentes nativos (${nativeComponents.length})'),
          for (final (name, version, license, url, note) in nativeComponents)
            ListTile(
              dense: true,
              title: Text('$name · $version'),
              subtitle: Text('$license\n$note'),
              isThreeLine: true,
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: () => openUrl(url),
            ),
          header('Paquetes Dart (${dartDependencies.length})'),
          for (final (name, version, license, url) in dartDependencies)
            ListTile(
              dense: true,
              title: Text('$name $version'),
              subtitle: Text(license),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: () => openUrl(url),
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _TextPage extends StatelessWidget {
  const _TextPage(this.title, this.asset);

  final String title;
  final String asset;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: FutureBuilder<String>(
          future: rootBundle.loadString(asset),
          builder: (_, snap) => snap.hasData
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: SelectableText(
                    snap.data!,
                    style: const TextStyle(fontFamily: 'Consolas', fontSize: 12),
                  ),
                )
              : snap.hasError
                  ? Center(child: Text('No se pudo cargar el texto: ${snap.error}'))
                  : const Center(child: CircularProgressIndicator()),
        ),
      );
}

// ---------------------------------------------------------------------------
// Ayuda
// ---------------------------------------------------------------------------

const _help = <(String, String)>[
  (
    'Ver un vídeo',
    'Escribe una búsqueda o pega un enlace de YouTube en la barra de arriba y '
        'pulsa Intro. Pulsa un resultado para reproducirlo. Debajo del vídeo '
        'puedes cambiar la calidad (hasta 4K si el vídeo la tiene).',
  ),
  (
    'Sin anuncios',
    'ClearTube no descarga ni muestra publicidad. Si activas SponsorBlock '
        '(icono de avance rápido), se saltan automáticamente patrocinios, '
        'autopromociones y peticiones de suscripción.',
  ),
  (
    'Iniciar sesión',
    'El icono de cuenta muestra un código: ábrelo en la dirección indicada, '
        'introdúcelo y autoriza. Así aparecen tu Inicio, Suscripciones, '
        'Historial y Biblioteca. La reproducción sigue siendo anónima; ClearTube '
        'no guarda tu contraseña, solo un permiso que puedes revocar en '
        'myaccount.google.com/permissions o cerrando sesión desde la app. Si '
        'tienes canales de marca, en la página de Google elige el que quieres '
        'usar.',
  ),
  (
    'Suscripciones, listas y canales',
    'En Suscripciones cada canal es un nodo del árbol: despliégalo para ver sus '
        'vídeos («Cargar más» trae los siguientes) o abre «Todas las suscripciones». '
        'En Biblioteca, pulsa una lista, un canal o un acceso directo (Historial, '
        'Ver más tarde…) para abrirlo y la flecha para volver. Mientras ves un '
        'vídeo, «Ir al canal» abre su página.',
  ),
  (
    'Si no reproduce',
    'Si usas una VPN, excluye ClearTube y curl.exe de ella: YouTube bloquea las '
        'IP de VPN y las direcciones de vídeo van ligadas a la IP. A veces el '
        'servidor de vídeo rechaza una petición y la app reintenta, por lo que '
        'algunos vídeos tardan 10–20 segundos en empezar. En Configuración '
        '(engranaje) puedes cambiar el cliente de YouTube.',
  ),
  (
    'Atajos de teclado',
    'Funcionan en toda la ventana, salvo mientras escribes en el buscador: '
        'Espacio pausa o reanuda; J y L retroceden y adelantan 10 s; las '
        'flechas izquierda y derecha, 2 s; las flechas arriba y abajo cambian '
        'el volumen; M silencia; F activa la pantalla completa; N y P pasan al '
        'vídeo siguiente y anterior de la lista.',
  ),
  (
    'Reanudar y cola',
    'Si dejas un vídeo a medias, al volver a abrirlo continúa donde lo '
        'dejaste (un aviso permite empezar desde el principio). Al elegir un '
        'vídeo de una lista, esa lista pasa a ser la cola: al terminar sigue con '
        'el siguiente, y los botones de la barra inferior y las teclas N y P '
        'permiten moverte por ella. Se puede desactivar en Configuración.',
  ),
  (
    'Ajustes que se recuerdan',
    'ClearTube recuerda el volumen, la calidad de vídeo que elijas y el tamaño, '
        'la posición y el estado maximizado de la ventana. Si tienes sesión '
        'iniciada, se abre en Inicio. La intro del arranque se desactiva en '
        'Configuración. Mientras no elijas calidad, ClearTube usa 720p en equipos '
        'con poca memoria (4 GB o menos) o pantalla pequeña, y 1080p en el resto.',
  ),
  (
    'Informar de un problema',
    'El icono del bicho → «Informar de un problema…» te enseña qué se enviaría '
        '(vídeo en reproducción, versión, sistema y últimas líneas del registro '
        'sin contraseñas ni claves) y, si pulsas Enviar, abre GitHub con la '
        'incidencia ya rellena para que la confirmes con tu cuenta. Lo que '
        'publiques será público. También puedes copiar el diagnóstico o abrir la '
        'carpeta de registros.',
  ),
];

Future<void> showHelpClearTube(BuildContext context) => showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ayuda'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (title, body) in _help) ...[
                  Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 2),
                  Text(body),
                  const SizedBox(height: 14),
                ],
                const Text('Más información:', style: TextStyle(fontWeight: FontWeight.bold)),
                const _Link('Documentación y guía de problemas', AppInfo.docsUrl),
                const SizedBox(height: 4),
                const _Link('Comunicar un error', AppInfo.issuesUrl),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cerrar')),
        ],
      ),
    );
