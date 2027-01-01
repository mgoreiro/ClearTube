// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import 'app_info.dart';

/// Una versión publicada más nueva que la instalada.
class UpdateInfo {
  UpdateInfo({
    required this.version,
    required this.notes,
    required this.pageUrl,
    this.installerUrl,
    this.expectedSha256,
    this.installerSize,
  });

  final String version;
  final String notes;

  /// Página de la Release (para plataformas sin instalador automático).
  final String pageUrl;

  /// Instalador de Windows, si la Release lo trae.
  final String? installerUrl;

  /// SHA-256 esperado del instalador (en minúsculas), si se conoce.
  final String? expectedSha256;
  final int? installerSize;
}

/// Busca versiones nuevas en las Releases públicas de GitHub y descarga e
/// instala el instalador de Windows.
///
/// Seguridad: solo se aceptan descargas desde las Releases de este repositorio
/// por HTTPS y se exige que coincida el SHA-256 publicado junto al instalador.
/// OJO: el hash viaja por el mismo canal que el instalador, así que protege de
/// descargas corruptas pero NO de alguien con control de la cuenta de GitHub
/// (el instalador no está firmado con certificado).
class Updater {
  Updater({http.Client? client, String? currentVersion})
      : _http = client ?? http.Client(),
        currentVersion = currentVersion ?? AppInfo.version;

  static final _log = Logger('Actualizaciones');

  static const _api = 'https://api.github.com/repos/mgoreiro/ClearTube/releases/latest';
  static const _downloadPrefix = 'https://github.com/mgoreiro/ClearTube/releases/download/';

  final http.Client _http;
  final String currentVersion;

  /// Devuelve la versión nueva, o null si ya se tiene la última.
  /// Lanza si no se pudo consultar (sin red, límite de GitHub...).
  Future<UpdateInfo?> check() async {
    final r = await _http.get(
      Uri.parse(_api),
      headers: {
        // Identificación genérica: nada del usuario ni de su equipo.
        'User-Agent': 'ClearTube/${AppInfo.version}',
        'Accept': 'application/vnd.github+json',
      },
    ).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) {
      throw HttpException('GitHub respondió ${r.statusCode} al buscar actualizaciones');
    }
    final info = parseRelease(jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>);
    if (info == null) {
      _log.info('La última Release no se puede interpretar; se ignora');
      return null;
    }
    final newer = isNewer(info.version, currentVersion);
    _log.info('Última publicada: ${info.version} · instalada: $currentVersion → '
        '${newer ? 'hay actualización' : 'al día'}');
    return newer ? info : null;
  }

  /// Interpreta la respuesta de `releases/latest`. Null si no sirve.
  static UpdateInfo? parseRelease(Map<String, dynamic> j) {
    if (j['draft'] == true || j['prerelease'] == true) return null;
    final tag = (j['tag_name'] as String?) ?? '';
    final version = tag.startsWith('v') ? tag.substring(1) : tag;
    if (_parse(version) == null) return null;

    final assets = ((j['assets'] as List?) ?? const []).cast<Map<String, dynamic>>();
    Map<String, dynamic>? exe;
    for (final a in assets) {
      if ((a['name'] as String?) == 'ClearTube-$version-setup.exe') exe = a;
    }
    final url = exe?['browser_download_url'] as String?;
    // GitHub publica el hash del adjunto como "sha256:<hex>".
    final digest = exe?['digest'] as String?;
    String? sha = digest != null && digest.startsWith('sha256:')
        ? digest.substring(7).toLowerCase()
        : null;
    if (sha != null && !RegExp(r'^[0-9a-f]{64}$').hasMatch(sha)) sha = null;

    return UpdateInfo(
      version: version,
      notes: ((j['body'] as String?) ?? '').trim(),
      pageUrl: (j['html_url'] as String?) ?? AppInfo.repoUrl,
      installerUrl: url != null && url.startsWith(_downloadPrefix) ? url : null,
      expectedSha256: sha,
      installerSize: (exe?['size'] as num?)?.toInt(),
    );
  }

  /// ¿[candidate] es posterior a [current]? Compara X.Y.Z numéricamente.
  static bool isNewer(String candidate, String current) {
    final a = _parse(candidate);
    final b = _parse(current);
    if (a == null || b == null) return false;
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }

  static List<int>? _parse(String v) {
    final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)').firstMatch(v);
    return m == null ? null : [for (var i = 1; i <= 3; i++) int.parse(m.group(i)!)];
  }

  /// Descarga el instalador a una carpeta temporal y comprueba su SHA-256.
  /// [onProgress] recibe (bytes recibidos, total o null).
  Future<File> download(UpdateInfo info, {void Function(int, int?)? onProgress}) async {
    final url = info.installerUrl;
    if (url == null || !url.startsWith(_downloadPrefix)) {
      throw StateError('La Release no trae un instalador descargable de confianza');
    }
    final expected = info.expectedSha256;
    if (expected == null) {
      throw StateError('La Release no publica el SHA-256 del instalador: no se instala sin verificarlo');
    }

    final dir = await Directory.systemTemp.createTemp('cleartube-update-');
    final file = File('${dir.path}${Platform.pathSeparator}ClearTube-${info.version}-setup.exe');
    _log.info('Descargando la versión ${info.version}…');
    final req = http.Request('GET', Uri.parse(url))
      ..headers['User-Agent'] = 'ClearTube/${AppInfo.version}';
    final resp = await _http.send(req).timeout(const Duration(seconds: 30));
    if (resp.statusCode != 200) {
      throw HttpException('La descarga respondió ${resp.statusCode}');
    }
    final total = resp.contentLength ?? info.installerSize;
    final sink = file.openWrite();
    var got = 0;
    try {
      await for (final chunk in resp.stream) {
        sink.add(chunk);
        got += chunk.length;
        onProgress?.call(got, total);
      }
    } finally {
      await sink.close();
    }

    final actual = (await sha256.bind(file.openRead()).first).toString();
    if (actual != expected) {
      await dir.delete(recursive: true);
      _log.severe('El SHA-256 de lo descargado no coincide con el publicado: se descarta');
      throw StateError('La descarga está corrupta o alterada (el SHA-256 no coincide)');
    }
    _log.info('Descarga verificada (${(got / 1048576).toStringAsFixed(1)} MB, SHA-256 correcto)');
    return file;
  }

  /// Lanza el instalador (en modo actualización) sin esperar. Después hay que
  /// cerrar la app para que el instalador pueda sustituir los archivos.
  static Future<void> launchInstaller(File installer) async {
    _log.info('Lanzando el instalador');
    await Process.start(
      installer.path,
      ['/SILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/CLOSEAPPLICATIONS', '/UPDATE=1'],
      mode: ProcessStartMode.detached,
    );
  }

  void dispose() => _http.close();
}
