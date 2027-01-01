// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:logging/logging.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

/// Tamaño, posición y modo de la ventana entre ejecuciones.
///
/// Se guarda en `window.json` (aparte de los ajustes, para que ambos archivos
/// no se pisen). En la ventana normal se guardan los límites; si está
/// maximizada se conservan los últimos límites normales, de modo que al
/// restaurarla vuelva al tamaño anterior.
class WindowPrefs {
  WindowPrefs({this.bounds, this.maximized = false});

  /// Últimos límites de la ventana en modo normal (no maximizada).
  Rect? bounds;
  bool maximized;

  static final _log = Logger('Ventana');
  static const defaultSize = Size(1280, 720);

  static Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}window.json');
  }

  static Future<WindowPrefs> load() async {
    try {
      final f = await _file();
      if (await f.exists()) {
        return fromJson(jsonDecode(await f.readAsString()) as Map<String, dynamic>);
      }
    } catch (e) {
      _log.warning('No se pudo leer el estado de la ventana (se usan los valores por defecto): $e');
    }
    return WindowPrefs();
  }

  /// Interpreta el JSON guardado ignorando valores absurdos.
  static WindowPrefs fromJson(Map<String, dynamic> j) {
    double? n(String k) {
      final v = j[k];
      return v is num && v.isFinite ? v.toDouble() : null;
    }

    final x = n('x'), y = n('y'), w = n('width'), h = n('height');
    Rect? r;
    if (x != null && y != null && w != null && h != null && w >= 300 && h >= 200 && w <= 10000 && h <= 10000) {
      r = Rect.fromLTWH(x, y, w, h);
    }
    return WindowPrefs(bounds: r, maximized: j['maximized'] == true);
  }

  Map<String, dynamic> toJson() => {
        if (bounds != null) ...{
          'x': bounds!.left,
          'y': bounds!.top,
          'width': bounds!.width,
          'height': bounds!.height,
        },
        'maximized': maximized,
      };

  Future<void> save() async {
    try {
      final f = await _file();
      await f.parent.create(recursive: true);
      await f.writeAsString(jsonEncode(toJson()));
    } catch (e) {
      _log.warning('No se pudo guardar el estado de la ventana: $e');
    }
  }

  /// true si [r] se ve, al menos en parte, en alguna pantalla conectada
  /// (un monitor desenchufado dejaría la ventana fuera de alcance).
  static bool isVisibleOnSomeDisplay(Rect r, List<Rect> displays) {
    for (final d in displays) {
      final inter = r.intersect(d);
      if (inter.width >= 120 && inter.height >= 80) return true;
    }
    return false;
  }
}

/// Restaura la ventana al arrancar y guarda los cambios mientras se usa.
class WindowPersistence with WindowListener {
  WindowPersistence._(this._prefs);

  static final _log = Logger('Ventana');
  final WindowPrefs _prefs;
  Timer? _debounce;

  /// Aviso de que la ventana se minimizó (true) o se restauró (false).
  static void Function(bool minimized)? onMinimizedChanged;

  static bool get supported => Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  /// Inicializa el gestor de ventana, coloca la ventana y la muestra.
  static Future<WindowPersistence?> restoreAndShow() async {
    if (!supported) return null;
    await windowManager.ensureInitialized();
    final prefs = await WindowPrefs.load();
    final saver = WindowPersistence._(prefs);
    // Si algo falla, la ventana debe mostrarse igualmente.
    final safety = Timer(const Duration(seconds: 8), () => unawaited(windowManager.show()));
    try {
      Rect? target = prefs.bounds;
      if (target != null) {
        final displays = <Rect>[];
        for (final d in await screenRetriever.getAllDisplays()) {
          final p = d.visiblePosition ?? Offset.zero;
          final s = d.visibleSize ?? d.size;
          displays.add(p & s);
        }
        if (!WindowPrefs.isVisibleOnSomeDisplay(target, displays)) {
          _log.info('La posición guardada ya no está en ninguna pantalla: se centra la ventana');
          target = null;
        }
      }
      await windowManager.waitUntilReadyToShow(
        WindowOptions(size: target?.size ?? WindowPrefs.defaultSize, center: target == null),
        () async {
          if (target != null) await windowManager.setBounds(target);
          if (prefs.maximized) await windowManager.maximize();
          await windowManager.show();
          await windowManager.focus();
        },
      );
      _log.info('Ventana restaurada: ${target ?? 'tamaño por defecto'}${prefs.maximized ? ' · maximizada' : ''}');
    } catch (e, s) {
      _log.warning('No se pudo restaurar la ventana', e, s);
      await windowManager.show();
    } finally {
      safety.cancel();
    }
    windowManager.addListener(saver);
    return saver;
  }

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), _persist);
  }

  Future<void> _persist() async {
    try {
      if (await windowManager.isMinimized()) return;
      final max = await windowManager.isMaximized();
      final full = await windowManager.isFullScreen();
      _prefs.maximized = max;
      if (!max && !full) {
        final b = await windowManager.getBounds();
        // La pantalla completa del vídeo (la hace media_kit por su cuenta) deja
        // la ventana del tamaño exacto del monitor sin estar «maximizada»: eso
        // no se guarda, para no abrir luego la app a pantalla completa.
        if (!await _coversWholeDisplay(b)) _prefs.bounds = b;
      }
      await _prefs.save();
    } catch (e) {
      _log.warning('No se pudo leer el estado de la ventana: $e');
    }
  }

  static Future<bool> _coversWholeDisplay(Rect b) async {
    try {
      for (final d in await screenRetriever.getAllDisplays()) {
        final p = d.visiblePosition ?? Offset.zero;
        final full = p & d.size;
        if (isWholeDisplay(b, full)) return true;
      }
    } catch (_) {}
    return false;
  }

  /// true si [b] ocupa el monitor [display] entero (con 2 px de tolerancia).
  static bool isWholeDisplay(Rect b, Rect display) =>
      (b.left - display.left).abs() <= 2 &&
      (b.top - display.top).abs() <= 2 &&
      (b.width - display.width).abs() <= 2 &&
      (b.height - display.height).abs() <= 2;

  @override
  void onWindowResized() => _schedule();
  @override
  void onWindowMoved() => _schedule();
  @override
  void onWindowMaximize() => _schedule();
  @override
  void onWindowUnmaximize() => _schedule();
  @override
  void onWindowMinimize() => onMinimizedChanged?.call(true);
  @override
  void onWindowRestore() {
    onMinimizedChanged?.call(false);
    _schedule();
  }
  @override
  void onWindowLeaveFullScreen() => _schedule();

  void dispose() {
    _debounce?.cancel();
    windowManager.removeListener(this);
  }
}
