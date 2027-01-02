// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screen_retriever/screen_retriever.dart';

import 'about.dart';
import 'bug_report.dart';
import 'intro.dart';
import 'window_state.dart';
import 'app_log.dart';
import 'open_url.dart';
import 'play_queue.dart';
import 'resume_store.dart';
import 'auth.dart';
import 'curl_client.dart';
import 'secure_token_store.dart';
import 'settings.dart';
import 'tv_api.dart';
import 'extractor.dart';
import 'media_proxy.dart';
import 'sponsorblock.dart';
import 'stall_monitor.dart';
import 'system_info.dart';
import 'update_ui.dart';

/// Opciones de línea de comandos, pensadas para diagnóstico y pruebas:
///   --play=<id o enlace>   reproduce al arrancar, sin tocar la interfaz
///   --mpv-log=<nivel>      error|warn|info|v|debug|trace (por defecto: info)
///   --quit-after=<segundos> cierra la app sola pasado ese tiempo
///   --height=<px>          calidad preferida para esta ejecución (720, 1080…)
class LaunchOptions {
  LaunchOptions(List<String> args) {
    String? value(String name) {
      for (final a in args) {
        if (a.startsWith('--$name=')) return a.substring(name.length + 3);
      }
      return null;
    }

    // --mpv-opt=nombre=valor (repetible): fija propiedades de mpv para probar.
    mpvOpts = [
      for (final a in args)
        if (a.startsWith('--mpv-opt=') && a.indexOf('=', 10) > 10)
          MapEntry(a.substring(10, a.indexOf('=', 10)), a.substring(a.indexOf('=', 10) + 1)),
    ];
    noProxy = args.contains('--no-proxy');
    noResume = args.contains('--no-resume');
    proxyCurl = args.contains('--proxy-curl');
    noUpdateCheck = args.contains('--no-update-check');
    clientOverride = value('client');
    play = value('play');
    mpvLog = value('mpv-log');
    height = int.tryParse(value('height') ?? '');
    final q = int.tryParse(value('quit-after') ?? '');
    quitAfter = q == null ? null : Duration(seconds: q);
  }

  late final List<MapEntry<String, String>> mpvOpts;
  late final bool noProxy;
  late final bool proxyCurl; // --proxy-curl: trozos con curl en vez del cliente HTTP de Dart
  late final bool noResume; // --no-resume: ni recordar ni reanudar posiciones (pruebas)
  late final bool noUpdateCheck;
  late final String? clientOverride;
  late final String? play;
  late final String? mpvLog;
  late final int? height; // --height=<px>: calidad de la prueba (sin guardarla)
  late final Duration? quitAfter;

  MPVLogLevel get mpvLevel => switch (mpvLog) {
        'error' => MPVLogLevel.error,
        'warn' => MPVLogLevel.warn,
        'v' => MPVLogLevel.v,
        'debug' => MPVLogLevel.debug,
        'trace' => MPVLogLevel.trace,
        _ => MPVLogLevel.info,
      };
}

/// mpv no pudo abrir la URL del vídeo (p. ej. googlevideo respondió 403).
class PlaybackOpenException implements Exception {
  PlaybackOpenException(this.message);
  final String message;

  @override
  String toString() => message;
}

void main(List<String> args) {
  final options = LaunchOptions(args);
  // runZonedGuarded recoge los errores asíncronos que nadie capturó.
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    await AppLog.init();
    final log = Logger('App');
    if (args.isNotEmpty) log.info('Argumentos: ${args.join(' ')}');

    // Errores del framework de Flutter (build, layout, gestos...).
    FlutterError.onError = (details) {
      log.severe('FlutterError: ${details.exceptionAsString()}',
          details.exception, details.stack);
      FlutterError.presentError(details);
    };
    // Errores de la plataforma que no pasan por la zona.
    PlatformDispatcher.instance.onError = (error, stack) {
      log.severe('Error no capturado (plataforma)', error, stack);
      return true;
    };

    MediaKit.ensureInitialized();
    registerNativeLicenses();
    final quit = options.quitAfter;
    if (quit != null) {
      Timer(quit, () {
        log.info('--quit-after: cerrando la app');
        exit(0);
      });
    }
    await WindowPersistence.restoreAndShow();
    runApp(ClearTubeApp(options: options));
  }, (error, stack) {
    Logger('App').severe('Error no capturado (zona)', error, stack);
  });
}

class ClearTubeApp extends StatelessWidget {
  const ClearTubeApp({super.key, required this.options});

  final LaunchOptions options;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'ClearTube',
        theme: ThemeData.dark(useMaterial3: true),
        home: IntroGate(
          // Sin intro en las pruebas automáticas.
          enabled: options.play == null && options.quitAfter == null,
          child: HomePage(options: options),
        ),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.options});

  final LaunchOptions options;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static final _log = Logger('UI');
  static final _mpvLog = Logger('mpv');

  /// Avisos de mpv que salen en cada arranque sin consecuencias:
  /// - `osc`: la barra de control de mpv no existe en media_kit.
  /// - `dxva2-egl`: una de las rutas de descodificación por hardware que mpv
  ///   prueba y descarta; luego usa `d3d11va-copy`.
  /// - `file cache`: mpv intenta una caché en disco que no se usa.
  /// - `plaintext playlist`: se abre un enlace suelto, no una lista.
  static final _harmlessMpv = [
    RegExp(r'property not found _setProperty\(osc'),
    RegExp(r'dxva2-egl\] Failed to create EGL surface'),
    RegExp(r'Failed to create file cache'),
    RegExp(r'Reading plaintext playlist'),
  ];

  final _extractor = Extractor();

  /// En escritorio, mpv no descarga de googlevideo directamente sino a través
  /// de un proxy local que usa curl (ver lib/media_proxy.dart).
  final _settings = AppSettings();
  final _proxy = MediaProxy();
  late final bool _useProxy = !widget.options.noProxy &&
      (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
  Future<void>? _proxyReady;
  // Nivel "info" de mpv: cuenta qué códec y decodificador elige, qué pista de
  // audio carga y por qué falla una URL. Imprescindible para diagnosticar.
  late final _player = Player(
    configuration: PlayerConfiguration(logLevel: widget.options.mpvLevel),
  );
  late final _controller = VideoController(_player);
  final _query = TextEditingController();

  // --- Cuenta y listas ---
  final _auth = YtAuth(SecureTokenStore());
  late final _tv = TvApi(
    _auth,
    (Platform.isWindows || Platform.isLinux || Platform.isMacOS)
        ? CurlHttpClient()
        : http.Client(),
  );
  bool _loggedIn = false;

  /// Lo que muestra el panel derecho: 'search', 'home', 'subs' o 'history'.
  String _section = 'search';
  List<VideoItem> _feed = [];
  String? _feedNext;
  bool _feedLoading = false;
  final Map<int, _SubChannel> _subData = {};
  List<TvTab> _subTabs = [];

  /// Lista o canal abierto desde otra sección (se vuelve con la flecha).
  String? _collectionTitle;
  String _backSection = 'home';
  String _status = 'Busca un vídeo o pega un enlace de YouTube';
  bool _busy = false;

  /// Calidades del vídeo actual y la que está sonando.
  StreamSet? _streams;
  final _stall = StallMonitor();
  final _queue = PlayQueue<VideoItem>();
  final _videoKey = GlobalKey<VideoState>();
  final _resume = ResumeStore(() async {
    final d = await getApplicationSupportDirectory();
    return File('${d.path}${Platform.pathSeparator}resume.json');
  });
  Timer? _resumeTimer;
  var _resumeReady = false; // solo se guarda con el vídeo actual ya cargado
  double _volumeBeforeMute = 100;
  var _videoOff = false; // descodificación de vídeo apagada por estar minimizada
  int? _currentHeight;

  /// Calidad que se pide al abrir un vídeo nuevo (se recuerda entre vídeos).
  late int _preferredHeight = widget.options.height ?? 1080;

  // SponsorBlock
  final _sb = SponsorBlock();
  List<SkipSegment> _segments = [];
  String? _videoId;
  String? _videoTitle;
  bool _skipEnabled = true;
  bool _skipping = false;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<double>? _volumeSub;
  Timer? _settingsTimer;

  /// Guarda el volumen unos instantes después del último cambio (al arrastrar
  /// el control llegan decenas de valores).
  void _onVolume(double v) {
    if ((v - _settings.volume).abs() < 0.5) return;
    _settings.volume = v;
    _settingsTimer?.cancel();
    _settingsTimer = Timer(const Duration(milliseconds: 700), () => unawaited(_settings.save()));
  }

  @override
  void initState() {
    super.initState();
    _positionSub = _player.stream.position.listen(_onPosition);
    if (!widget.options.noResume) {
      unawaited(_resume.load());
      _resumeTimer = Timer.periodic(const Duration(seconds: 10), (_) => unawaited(_saveResume()));
    }

    _settings.load().then((_) {
      // --client= de la línea de comandos manda sobre lo guardado (sin guardarlo).
      final o = widget.options.clientOverride;
      if (o != null) Extractor.client = o;
      _log.info('Cliente de YouTube en uso: ${Extractor.client}');
      if (widget.options.height != null) {
        _preferredHeight = widget.options.height!;
      } else if (_settings.qualityChosen) {
        _preferredHeight = _settings.preferredHeight;
      } else {
        unawaited(_autoHeight());
      }
      unawaited(_player.setVolume(_settings.volume));
      _volumeSub = _player.stream.volume.listen(_onVolume);
      // Búsqueda de actualizaciones al arrancar (solo Windows, que es el único
      // con instalador; se puede desactivar en Configuración).
      if (Platform.isWindows &&
          _settings.checkUpdates &&
          widget.options.play == null &&
          !widget.options.noUpdateCheck) {
        Future<void>.delayed(const Duration(seconds: 3), () {
          if (mounted) unawaited(checkForUpdates(context, _settings));
        });
      }
    });
    _auth.load().then((_) {
      if (!mounted) return;
      setState(() => _loggedIn = _auth.isLoggedIn);
      // Con sesión iniciada la app abre en Inicio; sin ella, en Buscar.
      if (_loggedIn && widget.options.play == null) unawaited(_openSection('home'));
    });
    MediaProxy.useHttpClient = !widget.options.proxyCurl;
    if (_useProxy) _proxyReady = _proxy.start();
    _log.info('Descarga de medios: ${_useProxy ? 'a través del proxy local (curl)' : 'directa desde mpv'}');

    WindowPersistence.onMinimizedChanged = _onMinimized;
    final native = _player.platform;
    if (native is NativePlayer) {
      for (final o in widget.options.mpvOpts) {
        _log.info('Opción de mpv: ${o.key}=${o.value}');
        unawaited(native.setProperty(o.key, o.value));
      }
    }

    // Autoprueba por línea de comandos (--play=...), sin tocar la interfaz.
    final auto = widget.options.play;
    if (auto != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final id = _extractor.videoIdFromLink(auto) ?? auto;
        _log.info('Autoprueba: reproducir $id');
        _playId(id, 'autoprueba');
      });
    }
    // Errores propios de mpv (códec, red, etc.) visibles en la barra de estado.
    _player.stream.error.listen((e) {
      _mpvLog.severe('Error del reproductor: $e');
      // Si falla la descarga, interesa saber si había una VPN activa.
      AppLog.logNetworkInterfaces('tras error de mpv');
      if (mounted) setState(() => _status = 'Error del reproductor: $e');
    });
    // Todo lo que cuenta mpv por su cuenta.
    _player.stream.log.listen((l) {
      final msg = '[${l.prefix}] ${l.text.trimRight()}';
      switch (l.level) {
        // "overflow" = mpv avisa de que se le acumularon mensajes (solo en
        // trace); no es un error real y llega a miles.
        case _ when l.prefix == 'overflow':
          _mpvLog.fine(msg);
        // Mensajes habituales que no indican ningún problema real (mpv o
        // media_kit los emiten siempre en Windows): no se marcan como error.
        case _ when _harmlessMpv.any((r) => r.hasMatch(msg)):
          _mpvLog.info('$msg (habitual, sin importancia)');
        case 'fatal' || 'error':
          _mpvLog.severe(msg);
        case 'warn':
          _mpvLog.warning(msg);
        default:
          // Con --mpv-log=<nivel> se vuelca todo (diagnóstico); si no, se descarta.
          if (widget.options.mpvLog != null) {
            _mpvLog.info(msg);
          } else {
            _mpvLog.fine(msg);
          }
      }
    });
    // Cambios de estado del reproductor, para reconstruir qué pasó.
    _player.stream.playing.listen((v) => _mpvLog.info('playing = $v'));
    _player.stream.buffering.listen((v) => _mpvLog.info('buffering = $v · posición ${_player.state.position.inSeconds} s · '
        'cargado hasta ${_player.state.buffer.inSeconds} s'));
    _player.stream.buffering.listen((v) {
      if (v && !_busy && _stall.onBuffering(DateTime.now(), playing: _player.state.playing)) {
        unawaited(_lowerQualityAfterStalls());
      }
    });
    // Reanudar tras una pausa también hace cargar un momento.
    _player.stream.playing.listen((v) {
      if (v) {
        _stall.quiet(DateTime.now(), const Duration(seconds: 8));
      } else {
        unawaited(_saveResume());
      }
    });
    // Un salto de posición (seek del usuario o de mpv) se anota para diagnóstico.
    var lastPos = Duration.zero;
    _player.stream.position.listen((p) {
      if ((p - lastPos).abs() > const Duration(seconds: 3)) {
        _mpvLog.info('Salto de posición: ${lastPos.inSeconds} s → ${p.inSeconds} s');
        _stall.quiet(DateTime.now(), const Duration(seconds: 10));
      }
      lastPos = p;
    });
    _player.stream.completed.listen((v) {
      if (v) {
        _mpvLog.info('reproducción completada');
        unawaited(_onCompleted());
      }
    });
    _player.stream.tracks.listen((t) => _mpvLog.info(
        'pistas: ${t.video.length} de vídeo, ${t.audio.length} de audio'));
    _player.stream.width.listen((w) => _mpvLog.info('tamaño de vídeo: $w x ${_player.state.height}'));
  }

  @override
  void dispose() {
    if (WindowPersistence.onMinimizedChanged == _onMinimized) WindowPersistence.onMinimizedChanged = null;
    _resumeTimer?.cancel();
    unawaited(_saveResume());
    _positionSub?.cancel();
    _volumeSub?.cancel();
    _settingsTimer?.cancel();
    _sb.dispose();
    _player.dispose();
    _extractor.dispose();
    unawaited(_proxy.stop());
    super.dispose();
  }

  /// Si el texto es un enlace de YouTube se reproduce; si no, se busca.
  Future<void> _submit() async {
    final text = _query.text.trim();
    if (text.isEmpty) return;
    final id = _extractor.videoIdFromLink(text);
    _log.info('Acción: enviar texto → ${id != null ? 'enlace de vídeo $id' : 'búsqueda'}');
    if (id != null) {
      _queue.clear();
      await _playId(id, 'enlace ($id)');
    } else {
      await _search(text);
    }
  }

  Future<void> _search(String text) async {
    setState(() {
      _busy = true;
      _status = 'Buscando…';
    });
    try {
      final r = await _extractor.search(text);
      setState(() {
        _section = 'search';
        _feedNext = null;
        _feed = [
          for (final v in r)
            VideoItem(
              id: v.id,
              title: v.title,
              channel: v.channel,
              info: v.info,
              thumbnail: v.thumbnail,
              duration: v.duration,
            ),
        ];
        _status = '${r.length} resultados';
      });
    } catch (e) {
      // El detalle y la traza ya los registró el extractor.
      setState(() => _status = 'Error de búsqueda: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _playingNow;

  Future<void> _playId(String id, String title) async {
    // Un doble clic lanzaba dos cargas simultáneas del mismo vídeo en mpv.
    if (_playingNow == id) {
      _log.info('Acción ignorada: ya se está abriendo $id');
      return;
    }
    _playingNow = id;
    try {
      await _playIdImpl(id, title);
    } finally {
      _playingNow = null;
    }
  }

  Future<void> _playIdImpl(String id, String title) async {
    _log.info('Acción: reproducir $id');
    await _saveResume(); // lo que se estaba viendo, antes de cambiar
    _resumeReady = false;
    setState(() {
      _busy = true;
      _status = 'Resolviendo "$title"…';
    });
    try {
      await _log.traced('playId', () async {
        _segments = [];
        _videoId = id;
        _videoTitle = title;
        unawaited(_loadSegments(id)); // En paralelo: no retrasa la reproducción.
        final resumeAt = widget.options.noResume ? null : _resume.positionFor(id);
        await _openWithRetry(id, height: _preferredHeight, resumeAt: resumeAt);
        _resumeReady = true;
        if (resumeAt != null) {
          _log.info('Reanudado en ${resumeAt.inSeconds} s');
          if (mounted) {
            ScaffoldMessenger.of(context)
              ..clearSnackBars()
              ..showSnackBar(SnackBar(
                duration: const Duration(seconds: 8),
                content: Text('Continúas donde lo dejaste (${_clock(resumeAt)})'),
                action: SnackBarAction(
                  label: 'Desde el principio',
                  onPressed: () {
                    unawaited(_player.seek(Duration.zero));
                    unawaited(_resume.forget(id));
                  },
                ),
              ));
          }
        }
      }, detail: id);
    } catch (e) {
      // _log.traced ya registró el error con su traza.
      setState(() => _status = 'Error al reproducir: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 1:02:03 o 17:45; "directo" si no hay duración.
  Future<void> _loadSegments(String id) async {
    try {
      final segs = await _sb.segments(id);
      // Se descarta si mientras tanto se abrió otro vídeo.
      _log.info('SponsorBlock: ${segs.length} tramos para $id');
      if (mounted && _videoId == id) setState(() => _segments = segs);
    } catch (e) {
      // SponsorBlock es opcional: si falla, el vídeo se ve entero.
      _log.warning('SponsorBlock no disponible para $id: $e');
    }
  }

  /// Salta el tramo en el que se encuentre la reproducción, si lo hay.
  void _onPosition(Duration p) {
    if (!_skipEnabled || _skipping || _segments.isEmpty) return;
    for (final seg in _segments) {
      // Margen final de 0,5 s: evita saltar si el usuario ya está saliendo.
      if (p >= seg.start && p < seg.end - const Duration(milliseconds: 500)) {
        _skipping = true;
        _log.info('SponsorBlock: salto de ${seg.label} '
            '${seg.start.inSeconds}s → ${seg.end.inSeconds}s');
        _player.seek(seg.end).whenComplete(() => _skipping = false);
        if (mounted) {
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(SnackBar(
              duration: const Duration(seconds: 2),
              content: Text(
                  'Saltado: ${seg.label} (${(seg.end - seg.start).inSeconds} s)'),
            ));
        }
        return;
      }
    }
  }

  static const _maxAttempts = 3;

  /// URLs nuevas del vídeo que suena y en su calidad actual, para el proxy
  /// cuando googlevideo rechaza (403) las que tiene.
  Future<Map<String, String>?> _refreshStreamUrls() async {
    final id = _videoId;
    final h = _currentHeight;
    if (id == null || h == null) return null;
    final set = await _extractor.fetch(id);
    _streams = set;
    final s = set.pick(h);
    return {'video': s.videoUrl, if (s.audioUrl != null) 'audio': s.audioUrl!};
  }

  /// Pide las URLs y las abre en mpv. Si mpv no consigue abrirlas (googlevideo
  /// responde 403 de forma intermitente, ~1 de cada 3 intentos observados el
  /// 2026-12-31, sin causa identificada), se pide una URL nueva y se reintenta,
  /// como hace yt-dlp. [first] permite reutilizar las URLs ya obtenidas en el
  /// primer intento (cambio de calidad).
  Future<void> _openWithRetry(String id,
      {required int height, Duration? resumeAt, StreamSet? first}) async {
    for (var attempt = 1;; attempt++) {
      final set = (attempt == 1 ? first : null) ?? await _extractor.fetch(id);
      _streams = set;
      try {
        await _load(set.pick(height), resumeAt: resumeAt);
        if (attempt > 1) _log.info('Reproducción conseguida en el intento $attempt');
        return;
      } on PlaybackOpenException catch (e) {
        // ¿Es la URL o es mpv? curl pide la misma URL y lo dice el log.
        final code = await _extractor.probeUrl(set.pick(height).videoUrl);
        _log.warning('Diagnóstico: curl sobre la misma URL que rechazó mpv → HTTP $code');
        if (attempt >= _maxAttempts) {
          _log.severe('mpv no pudo abrir la URL tras $attempt intentos: $e');
          rethrow;
        }
        _log.warning('mpv no pudo abrir la URL (intento $attempt/$_maxAttempts): $e '
            '→ pido una URL nueva');
        if (mounted) setState(() => _status = 'Reintentando ($attempt/$_maxAttempts)…');
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
  }

  /// Abre un stream. Si [resumeAt] no es null, continúa desde esa posición
  /// (para cambiar de calidad sin perder el punto del vídeo).
  /// Lanza [PlaybackOpenException] si mpv no logra abrir el vídeo.
  Future<void> _load(ResolvedStream s, {Duration? resumeAt}) =>
      _log.traced('load', () async {
        // Se escucha ANTES de abrir: el error o la duración pueden llegar
        // enseguida. Gana lo primero que ocurra, sin esperar 20 s a ciegas.
        final outcome = Completer<String?>(); // null = vídeo abierto; texto = error
        final subs = <StreamSubscription<dynamic>>[
          _player.stream.error.listen((e) {
            if (!outcome.isCompleted) outcome.complete(e);
          }),
          _player.stream.duration.listen((d) {
            if (d > Duration.zero && !outcome.isCompleted) outcome.complete(null);
          }),
        ];
        var videoUrl = s.videoUrl;
        var audioUrl = s.audioUrl;
        if (_useProxy) {
          await _proxyReady;
          _proxy.refreshUrls ??= _refreshStreamUrls;
          videoUrl = _proxy.register(videoUrl);
          if (audioUrl != null) audioUrl = _proxy.register(audioUrl, kind: 'audio');
        }
        try {
          await _player.open(Media(videoUrl));
          final failure = await outcome.future.timeout(
            const Duration(seconds: 20),
            onTimeout: () => 'sin respuesta de mpv en 20 s',
          );
          if (failure != null) throw PlaybackOpenException(failure);
        } finally {
          for (final sub in subs) {
            sub.cancel();
          }
        }

        final audio = audioUrl;
        final native = _player.platform;
        if (audio != null && native is NativePlayer) {
          // El audio va en un stream aparte: se añade cuando el vídeo ya está
          // cargado (open() reinicia el estado y descartaría una opción previa).
          await native.command(['audio-add', audio, 'select']);
          _log.info('Audio añadido a mpv');
        } else if (audio != null) {
          _log.warning('Hay audio separado pero el reproductor no es NativePlayer');
        }
        if (resumeAt != null && resumeAt > Duration.zero) {
          await _player.seek(resumeAt);
        }
        _stall.quiet(DateTime.now(), const Duration(seconds: 15));
        setState(() {
          _currentHeight = s.height;
          _status = 'Reproduciendo ${s.label} · sin anuncios';
        });
      }, detail: '${s.label}${resumeAt != null ? ' desde ${resumeAt.inSeconds}s' : ''}');

  /// Minimizada, la ventana no enseña el vídeo: se apaga su descodificación
  /// (el audio sigue) y se reactiva al restaurar.
  void _onMinimized(bool minimized) {
    final native = _player.platform;
    if (native is! NativePlayer) return;
    if (minimized == _videoOff) return;
    _videoOff = minimized;
    _log.info(minimized ? 'Ventana minimizada: se detiene la descodificación del vídeo'
        : 'Ventana restaurada: se reactiva el vídeo');
    unawaited(native.setProperty('vid', minimized ? 'no' : 'auto'));
    if (!minimized) _stall.quiet(DateTime.now(), const Duration(seconds: 10));
  }

  /// Calidad por defecto según la RAM y la pantalla (si el usuario no eligió).
  Future<void> _autoHeight() async {
    double? screenPx;
    try {
      final d = await screenRetriever.getPrimaryDisplay();
      screenPx = d.size.height * (d.scaleFactor ?? 1).toDouble();
    } catch (_) {}
    final ram = SystemInfo.totalRamBytes();
    final h = SystemInfo.recommendedHeight(ramBytes: ram, screenHeightPx: screenPx);
    _log.info('Calidad automática: ${h}p (RAM ${ram == null ? '?' : (ram / 1073741824).toStringAsFixed(1)} GiB, '
        'pantalla ${screenPx?.round() ?? '?'} px de alto)');
    if (mounted && !_settings.qualityChosen) _preferredHeight = h;
  }

  /// Tras varios cortes seguidos baja un escalón de calidad. Solo vale para
  /// esta sesión: no se guarda como elección del usuario.
  Future<void> _lowerQualityAfterStalls() async {
    final cur = _currentHeight;
    final set = _streams;
    if (cur == null || set == null || _busy) return;
    final next = StallMonitor.nextLower(cur, set.heights);
    if (next == null) {
      _log.info('Cortes repetidos en ${cur}p, pero no hay una calidad menor a la que bajar');
      return;
    }
    _log.warning('Cortes repetidos en ${cur}p → bajo automáticamente a ${next}p');
    await _changeQuality(next, auto: true);
    if (mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text('La reproducción se cortaba: he bajado a ${next}p. '
            'Puedes cambiarlo en el selector de calidad.'),
        duration: const Duration(seconds: 8),
      ));
    }
  }

  /// Vuelve a la calidad recomendada por el equipo (deja de ser «elegida»).
  Future<void> _useAutoQuality() async {
    final set = _streams;
    _settings.qualityChosen = false;
    unawaited(_settings.save());
    await _autoHeight();
    if (!mounted) return;
    setState(() {});
    if (set != null) await _changeQuality(set.pick(_preferredHeight).height, auto: true);
  }

  Future<void> _changeQuality(int height, {bool auto = false}) async {
    final set = _streams;
    if (set == null || height == _currentHeight) return;
    final pos = _player.state.position;
    final wasPlaying = _player.state.playing;
    _preferredHeight = height;
    if (!auto) {
      _settings.preferredHeight = height;
      _settings.qualityChosen = true;
      unawaited(_settings.save());
    }
    _log.info('Acción: cambiar calidad ${_currentHeight}p → ${height}p${auto ? ' (automático)' : ''}');
    setState(() {
      _busy = true;
      _status = 'Cambiando a ${height}p…';
    });
    try {
      await _openWithRetry(_videoId!, height: height, resumeAt: pos, first: set);
      if (!wasPlaying) await _player.pause();
    } catch (e) {
      setState(() => _status = 'Error al cambiar de calidad: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Copia al portapapeles las últimas líneas del log (ya sin datos sensibles).
  // --- Cuenta ---------------------------------------------------------

  Future<void> _login() async {
    _log.info('Acción: iniciar sesión');
    try {
      final code = await _auth.startLogin();
      var cancelled = false;
      if (!mounted) return;
      unawaited(showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text('Iniciar sesión'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('1. Abre esta dirección en tu navegador:'),
              SelectableText(code.verificationUrl,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              const Text('2. Introduce este código:'),
              SelectableText(code.userCode,
                  style: const TextStyle(fontSize: 32, letterSpacing: 4)),
              const SizedBox(height: 12),
              const SizedBox(height: 4),
              const Text('Si tienes canales de marca, en la página de Google elige el que quieres usar.',
                  style: TextStyle(fontSize: 12)),
              const SizedBox(height: 8),
              const Text('Esperando a que lo autorices…'),
              const SizedBox(height: 8),
              const LinearProgressIndicator(),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Clipboard.setData(ClipboardData(text: code.userCode)),
              child: const Text('Copiar código'),
            ),
            TextButton(
              onPressed: () => openUrl(code.verificationUrl),
              child: const Text('Abrir navegador'),
            ),
            TextButton(
              onPressed: () {
                cancelled = true;
                Navigator.of(ctx).pop();
              },
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ));
      await _auth.completeLogin(code, isCancelled: () => cancelled);
      if (mounted && !cancelled) Navigator.of(context, rootNavigator: true).pop();
      if (mounted) setState(() => _loggedIn = _auth.isLoggedIn);
      if (_loggedIn) await _openSection('home');
    } catch (e, st) {
      _log.warning('Login fallido o cancelado', e, st);
      if (mounted) setState(() => _status = 'Login: $e');
    }
  }

  Future<void> _logout() async {
    _log.info('Acción: cerrar sesión');
    await _auth.logout();
    if (!mounted) return;
    setState(() {
      _loggedIn = false;
      _section = 'search';
      _feed = [];
      _feedNext = null;
      _subTabs = [];
    });
  }

  // --- Listas de la cuenta -----------------------------------------------

  Future<void> _openSection(String section) async {
    _log.info('Acción: abrir sección $section');
    setState(() {
      _section = section;
      _feed = [];
      _feedNext = null;
      _feedLoading = true;
    });
    try {
      if (section == 'subs') {
        final p = await _tv.section(TvApi.subscriptions);
        if (mounted) {
          setState(() {
            _subTabs = p.tabs;
            _subData.clear();
          });
        }
      } else {
        final p = await _tv.section(switch (section) {
          'home' => TvApi.home,
          'library' => TvApi.library,
          _ => TvApi.history,
        });
        _applyPage(p, replace: true);
      }
    } catch (e) {
      if (mounted) setState(() => _status = 'Error al cargar: $e');
    } finally {
      if (mounted) setState(() => _feedLoading = false);
    }
  }

  /// Abre una lista de reproducción o un canal.
  Future<void> _openCollection(VideoItem item) async {
    _log.info('Acción: abrir ${item.kind} "${item.title}"');
    setState(() {
      if (_section != 'collection') _backSection = _section;
      _section = 'collection';
      _collectionTitle = item.title;
      _feed = [];
      _feedNext = null;
      _feedLoading = true;
    });
    try {
      final id = item.kind == 'playlist' ? 'VL${item.id}' : item.id;
      _applyPage(
        await _tv.section(id, params: item.kind == 'shortcut' ? item.params : null),
        replace: true,
      );
    } catch (e) {
      if (mounted) setState(() => _status = 'Error al abrir "${item.title}": $e');
    } finally {
      if (mounted) setState(() => _feedLoading = false);
    }
  }

  /// Carga (o amplía) los vídeos de un canal del árbol de suscripciones.
  Future<void> _loadSub(int i, {bool more = false}) async {
    final t = _subTabs[i];
    final d = _subData.putIfAbsent(i, _SubChannel.new);
    final token = more ? d.next : t.continuation;
    if (d.loading || token == null) return;
    setState(() {
      d.loading = true;
      d.error = null;
    });
    try {
      final p = await _tv.next(token);
      if (!mounted) return;
      setState(() {
        final seen = {for (final v in d.videos) v.id};
        d.videos = [...d.videos, for (final v in p.videos) if (seen.add(v.id)) v];
        d.next = p.next;
        d.loaded = true;
      });
    } catch (e) {
      _log.warning('No se pudieron cargar los vídeos del canal "${t.title}": $e');
      if (mounted) setState(() => d.error = 'No se pudo cargar: $e');
    } finally {
      if (mounted) setState(() => d.loading = false);
    }
  }

  Future<void> _loadMore() async {
    final n = _feedNext;
    if (n == null || _feedLoading) return;
    setState(() => _feedLoading = true);
    try {
      _applyPage(await _tv.next(n), replace: false);
    } catch (e) {
      if (mounted) setState(() => _status = 'Error al cargar más: $e');
    } finally {
      if (mounted) setState(() => _feedLoading = false);
    }
  }

  void _applyPage(TvPage p, {required bool replace}) {
    if (!mounted) return;
    final seen = replace ? <String>{} : {for (final v in _feed) v.id};
    setState(() {
      _feed = [
        if (!replace) ..._feed,
        for (final v in p.videos)
          if (seen.add(v.id)) v,
      ];
      _feedNext = p.next;
    });
  }

  Future<void> _openSettings() async {
    _log.info('Acción: abrir configuración');
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Configuración'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Cliente de YouTube para reproducir',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                RadioGroup<String>(
                  groupValue: _settings.client,
                  onChanged: (v) async {
                    if (v == null) return;
                    _settings.client = v;
                    await _settings.save();
                    setLocal(() {});
                  },
                  child: Column(
                    children: [
                      for (final e in AppSettings.clients.entries)
                        RadioListTile<String>(
                          value: e.key,
                          title: Text(e.value.$1),
                          subtitle: Text(e.value.$2),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'El cambio se aplica al abrir el siguiente vídeo.',
                  style: TextStyle(color: Colors.grey),
                ),
                const Divider(height: 24),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Reproducir el siguiente al terminar'),
                  subtitle: const Text('Al acabar un vídeo sigue con el siguiente de la lista de la que lo elegiste.'),
                  value: _settings.autoplayNext,
                  onChanged: (v) async {
                    _settings.autoplayNext = v;
                    await _settings.save();
                    setLocal(() {});
                  },
                ),
                if (Platform.isWindows) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Intro al abrir la app'),
                    subtitle: const Text('Logo y una frase hablada al arrancar (se cierra con un clic o una tecla).'),
                    value: _settings.showIntro,
                    onChanged: (v) async {
                      _settings.showIntro = v;
                      await _settings.save();
                      setLocal(() {});
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Buscar actualizaciones al iniciar'),
                    subtitle: const Text(
                      'Consulta las versiones publicadas en GitHub (la petición '
                      'muestra tu IP a GitHub). Siempre puedes buscar a mano en «Acerca de».',
                    ),
                    value: _settings.checkUpdates,
                    onChanged: (v) async {
                      _settings.checkUpdates = v;
                      await _settings.save();
                      setLocal(() {});
                    },
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cerrar')),
          ],
        ),
      ),
    );
  }

  Future<void> _copyDiagnostics() async {
    _log.info('Acción: copiar diagnóstico');
    await Clipboard.setData(ClipboardData(text: AppLog.tail(lines: 300)));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(const SnackBar(
        content: Text('Diagnóstico copiado (últimas 300 líneas del log)'),
      ));
  }

  Future<void> _openLogFolder() async {
    final dir = AppLog.logDir;
    _log.info('Acción: abrir carpeta de logs (${dir?.path})');
    if (dir == null) return;
    final cmd = Platform.isWindows ? 'explorer' : (Platform.isMacOS ? 'open' : 'xdg-open');
    try {
      await Process.start(cmd, [dir.path]);
    } catch (e, s) {
      _log.warning('No se pudo abrir la carpeta de logs', e, s);
    }
  }

  /// Suscripciones como árbol: cada canal se despliega y carga sus vídeos al abrirlo.
  Widget _subsTree() {
    if (_subTabs.isEmpty) {
      return Center(
        child: _feedLoading
            ? const CircularProgressIndicator()
            : const Text('No hay suscripciones', style: TextStyle(color: Colors.grey)),
      );
    }
    return ListView.builder(
      itemCount: _subTabs.length,
      itemBuilder: (_, i) {
        final t = _subTabs[i];
        final d = _subData[i];
        return ExpansionTile(
          key: PageStorageKey('sub-$i'),
          maintainState: true,
          leading: i == 0 || t.thumbnail == null
              ? CircleAvatar(
                  radius: 16,
                  child: Icon(i == 0 ? Icons.subscriptions_outlined : Icons.person_outline, size: 18),
                )
              : CircleAvatar(
                  radius: 16,
                  backgroundImage: NetworkImage(t.thumbnail!),
                  onBackgroundImageError: (_, __) {},
                ),
          title: Text(
            i == 0 ? 'Todas las suscripciones' : t.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onExpansionChanged: (open) {
            if (open && (d == null || !d.loaded) && !(d?.loading ?? false)) _loadSub(i);
          },
          children: [
            if (d == null || (d.loading && d.videos.isEmpty))
              const Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()),
            if (d?.error != null)
              ListTile(
                dense: true,
                title: Text(d!.error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                trailing: TextButton(onPressed: () => _loadSub(i), child: const Text('Reintentar')),
              ),
            if (d != null && d.loaded && d.videos.isEmpty && d.error == null)
              const ListTile(dense: true, title: Text('Sin vídeos disponibles')),
            if (d != null) ...[
              for (final v in d.videos) _videoTile(v),
              if (d.next != null)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Center(
                    child: d.loading
                        ? const CircularProgressIndicator()
                        : OutlinedButton(
                            onPressed: () => _loadSub(i, more: true),
                            child: const Text('Cargar más'),
                          ),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }

  Widget _videoTile(VideoItem v) =>
      ListTile(
        leading: v.thumbnail == null
            ? const SizedBox(width: 96)
            : SizedBox(
                width: 96,
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    v.kind == 'channel'
                        ? ClipOval(
                            child: Image.network(v.thumbnail!, width: 64, height: 64, fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const SizedBox(width: 64, height: 64)))
                        : Image.network(v.thumbnail!, width: 96,
                            errorBuilder: (_, __, ___) => const SizedBox(width: 96, height: 54)),
                    if ((v.watchedPercent ?? 0) > 0)
                      LinearProgressIndicator(
                        value: v.watchedPercent! / 100,
                        minHeight: 3,
                      ),
                  ],
                ),
              ),
        title: Text(
          v.title.isNotEmpty
              ? v.title
              : (v.channel ?? (v.kind == 'channel' ? 'Canal sin nombre' : 'Sin título')),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          [
            if (v.kind == 'playlist') 'Lista',
            if (v.kind == 'channel') 'Canal',
                                  if (v.kind == 'shortcut') 'Sección de tu cuenta',
            if (v.channel != null) v.channel!,
            if (v.info != null) v.info!,
            if (v.duration != null) v.duration!,
          ].join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => v.kind == 'video' ? _playFromList(v) : _openCollection(v),
      );

  /// Reproduce un vídeo de la lista y la deja como cola: al terminar seguirá
  /// con el siguiente.
  void _playFromList(VideoItem v) {
    final vids = [for (final x in _feed) if (x.kind == 'video') x];
    _queue.set(vids, vids.indexWhere((x) => x.id == v.id));
    _playId(v.id, v.title);
  }

  Future<void> _playNext() async {
    final n = _queue.peekNext;
    if (n == null || _busy) return;
    _queue.moveNext();
    _log.info('Acción: siguiente de la cola');
    await _playId(n.id, n.title);
  }

  Future<void> _playPrevious() async {
    final n = _queue.peekPrevious;
    if (n == null || _busy) return;
    _queue.movePrevious();
    _log.info('Acción: anterior de la cola');
    await _playId(n.id, n.title);
  }

  /// Al terminar un vídeo: se olvida dónde iba y, si procede, sigue la cola.
  Future<void> _onCompleted() async {
    final id = _videoId;
    if (id != null) await _resume.forget(id);
    if (_settings.autoplayNext && _queue.hasNext && !_busy) {
      _log.info('Fin del vídeo: sigo con el siguiente de la cola');
      await _playNext();
    }
  }

  Future<void> _saveResume() async {
    final id = _videoId;
    if (id == null || !_resumeReady || _busy || widget.options.noResume) return;
    final dur = _player.state.duration;
    if (dur <= Duration.zero) return;
    await _resume.update(id, _player.state.position, dur);
  }

  static String _clock(Duration d) {
    final h = d.inHours;
    final m = (d.inMinutes % 60).toString().padLeft(h > 0 ? 2 : 1, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  /// Atajos de teclado en toda la ventana (los controles del vídeo solo los
  /// atienden cuando el vídeo tiene el foco). No actúan mientras se escribe.
  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final hw = HardwareKeyboard.instance;
    if (hw.isControlPressed || hw.isAltPressed || hw.isMetaPressed) return KeyEventResult.ignored;
    final focus = FocusManager.instance.primaryFocus;
    if (focus?.context?.findAncestorWidgetOfExactType<EditableText>() != null) {
      return KeyEventResult.ignored;
    }
    if (_videoId == null) return KeyEventResult.ignored;
    final down = e is KeyDownEvent;
    final k = e.logicalKey;
    void seekBy(Duration d) {
      final t = _player.state.position + d;
      unawaited(_player.seek(t < Duration.zero ? Duration.zero : t));
    }

    void volumeBy(double d) => unawaited(_player.setVolume((_player.state.volume + d).clamp(0.0, 100.0)));

    if (k == LogicalKeyboardKey.space && down) {
      unawaited(_player.playOrPause());
    } else if (k == LogicalKeyboardKey.keyJ) {
      seekBy(const Duration(seconds: -10));
    } else if (k == LogicalKeyboardKey.keyL || k == LogicalKeyboardKey.keyI) {
      seekBy(const Duration(seconds: 10));
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      seekBy(const Duration(seconds: -2));
    } else if (k == LogicalKeyboardKey.arrowRight) {
      seekBy(const Duration(seconds: 2));
    } else if (k == LogicalKeyboardKey.arrowUp) {
      volumeBy(5);
    } else if (k == LogicalKeyboardKey.arrowDown) {
      volumeBy(-5);
    } else if (k == LogicalKeyboardKey.keyM && down) {
      final v = _player.state.volume;
      if (v > 0) {
        _volumeBeforeMute = v;
        unawaited(_player.setVolume(0));
      } else {
        unawaited(_player.setVolume(_volumeBeforeMute <= 0 ? 100 : _volumeBeforeMute));
      }
    } else if (k == LogicalKeyboardKey.keyF && down) {
      unawaited(_videoKey.currentState?.toggleFullscreen() ?? Future<void>.value());
    } else if (k == LogicalKeyboardKey.keyN && down) {
      unawaited(_playNext());
    } else if (k == LogicalKeyboardKey.keyP && down) {
      unawaited(_playPrevious());
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _query,
          onSubmitted: (_) => _submit(),
          decoration: const InputDecoration(
            hintText: 'Buscar en YouTube o pegar un enlace',
            border: InputBorder.none,
          ),
        ),
        actions: [
          IconButton(
            tooltip: _skipEnabled
                ? 'SponsorBlock activado (clic para desactivar)'
                : 'SponsorBlock desactivado (clic para activar)',
            icon: Icon(_skipEnabled ? Icons.fast_forward : Icons.fast_forward_outlined),
            color: _skipEnabled ? Colors.greenAccent : null,
            onPressed: () {
              setState(() => _skipEnabled = !_skipEnabled);
              _log.info('Acción: SponsorBlock ${_skipEnabled ? 'activado' : 'desactivado'}');
            },
          ),
          IconButton(icon: const Icon(Icons.search), onPressed: _submit),
          IconButton(
            tooltip: 'Ayuda',
            icon: const Icon(Icons.help_outline),
            onPressed: () => showHelpClearTube(context),
          ),
          IconButton(
            tooltip: 'Acerca de ClearTube',
            icon: const Icon(Icons.info_outline),
            onPressed: () => showAboutClearTube(
              context,
              onCheckUpdates: Platform.isWindows
                  ? () => checkForUpdates(context, _settings, manual: true)
                  : null,
            ),
          ),
          IconButton(
            tooltip: 'Configuración',
            icon: const Icon(Icons.settings),
            onPressed: _openSettings,
          ),
          if (_loggedIn)
            PopupMenuButton<String>(
              tooltip: 'Cuenta',
              icon: const Icon(Icons.account_circle),
              onSelected: (_) => _logout(),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'logout', child: Text('Cerrar sesión')),
              ],
            )
          else
            IconButton(
              tooltip: 'Iniciar sesión',
              icon: const Icon(Icons.account_circle_outlined),
              onPressed: _login,
            ),
          PopupMenuButton<String>(
            tooltip: 'Diagnóstico y problemas',
            icon: const Icon(Icons.bug_report_outlined),
            onSelected: (v) => switch (v) {
              'report' => showBugReportDialog(
                  context,
                  videoId: _videoId,
                  videoTitle: _videoTitle,
                  quality: _currentHeight == null ? null : '${_currentHeight}p',
                ),
              'copy' => _copyDiagnostics(),
              _ => _openLogFolder(),
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'report', child: Text('Informar de un problema…')),
              PopupMenuItem(value: 'copy', child: Text('Copiar diagnóstico')),
              PopupMenuItem(value: 'open', child: Text('Abrir carpeta de logs')),
            ],
          ),
        ],
        bottom: _busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      body: Row(
        children: [
          Expanded(
            flex: 3,
            child: Column(
              children: [
                Expanded(child: Video(key: _videoKey, controller: _controller)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: _queue.hasPrevious ? 'Anterior (P): ${_queue.peekPrevious!.title}' : 'Anterior (P)',
                        icon: const Icon(Icons.skip_previous),
                        onPressed: _queue.hasPrevious && !_busy ? _playPrevious : null,
                      ),
                      IconButton(
                        tooltip: _queue.hasNext ? 'Siguiente (N): ${_queue.peekNext!.title}' : 'Siguiente (N)',
                        icon: const Icon(Icons.skip_next),
                        onPressed: _queue.hasNext && !_busy ? _playNext : null,
                      ),
                      Expanded(
                        child: Text(_status, overflow: TextOverflow.ellipsis),
                      ),
                      if (_segments.isNotEmpty) ...[
                        Tooltip(
                          message: _skipEnabled
                              ? 'Se saltarán automáticamente'
                              : 'SponsorBlock desactivado',
                          child: Text(
                            '${_segments.length} tramos',
                            style: TextStyle(
                              color: _skipEnabled ? Colors.greenAccent : Colors.grey,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                      ],
                      if (_streams != null && _currentHeight != null) ...[
                        const Icon(Icons.high_quality, size: 18),
                        const SizedBox(width: 6),
                        DropdownButton<int>(
                          value: !_settings.qualityChosen
                              ? 0
                              : (_streams!.heights.contains(_currentHeight) ? _currentHeight : null),
                          underline: const SizedBox.shrink(),
                          items: [
                            DropdownMenuItem(value: 0, child: Text('Automática · ${_currentHeight}p')),
                            for (final h in _streams!.heights)
                              DropdownMenuItem(value: h, child: Text('${h}p')),
                          ],
                          onChanged: _busy
                              ? null
                              : (h) => h == 0 ? _useAutoQuality() : _changeQuality(h!),
                        ),
                      ],
                    ],
                  ),
                ),
                if (_loggedIn && _streams?.channelId != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      icon: const Icon(Icons.account_circle_outlined, size: 18),
                      label: Text('Ir al canal · ${_streams!.channelName ?? ''}',
                          overflow: TextOverflow.ellipsis),
                      onPressed: () => _openCollection(VideoItem(
                        kind: 'channel',
                        id: _streams!.channelId!,
                        title: _streams!.channelName ?? 'Canal',
                      )),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            width: 400,
            child: Column(
              children: [
                if (_loggedIn)
                  _SectionTabs(
                    // Dentro de un canal o lista se mantiene marcada la pestaña de origen.
                    selected: _section == 'collection' ? _backSection : _section,
                    onSelect: (k) => k == 'search' ? setState(() => _section = 'search') : _openSection(k),
                  )
                else
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.account_circle_outlined),
                    title: const Text('Inicia sesión para ver tu Inicio, suscripciones, historial y biblioteca'),
                    onTap: _login,
                  ),
                if (_section == 'collection')
                  ListTile(
                    dense: true,
                    leading: IconButton(
                      tooltip: 'Volver',
                      icon: const Icon(Icons.arrow_back),
                      onPressed: () => _backSection == 'search'
                          ? setState(() => _section = 'search')
                          : _openSection(_backSection),
                    ),
                    title: Text(_collectionTitle ?? '',
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                Expanded(
                  child: _section == 'subs'
                      ? _subsTree()
                      : _feed.isEmpty && !_feedLoading
                      ? Center(
                          child: Text(
                            _section == 'search'
                                ? 'Sin resultados todavía'
                                : 'No hay vídeos en esta sección',
                            style: const TextStyle(color: Colors.grey),
                          ),
                        )
                      : ListView.builder(
                          itemCount: _feed.length + (_feedNext != null || _feedLoading ? 1 : 0),
                          itemBuilder: (_, i) {
                            if (i == _feed.length) {
                              // Final de la lista: botón o indicador de carga.
                              return Padding(
                                padding: const EdgeInsets.all(12),
                                child: Center(
                                  child: _feedLoading
                                      ? const CircularProgressIndicator()
                                      : OutlinedButton(
                                          onPressed: _loadMore,
                                          child: const Text('Cargar más'),
                                        ),
                                ),
                              );
                            }
                            return _videoTile(_feed[i]);
                          },
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}

/// Pestañas de las secciones del panel derecho: icono y nombre en una sola fila.
class _SectionTabs extends StatelessWidget {
  const _SectionTabs({required this.selected, required this.onSelect});

  final String selected;
  final void Function(String key) onSelect;

  static const _tabs = [
    ('search', 'Buscar', Icons.search),
    ('home', 'Inicio', Icons.home_outlined),
    ('subs', 'Suscrip.', Icons.subscriptions_outlined),
    ('history', 'Historial', Icons.history),
    ('library', 'Biblioteca', Icons.video_library_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      child: Row(
        children: [
          for (final (key, label, icon) in _tabs)
            Expanded(
              child: Tooltip(
                message: key == 'subs' ? 'Suscripciones' : label,
                child: InkWell(
                  onTap: () => onSelect(key),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          width: 3,
                          color: selected == key ? cs.primary : Colors.transparent,
                        ),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 22, color: selected == key ? cs.primary : null),
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: selected == key ? FontWeight.bold : null,
                              color: selected == key ? cs.primary : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Vídeos ya cargados de un canal en el árbol de suscripciones.
class _SubChannel {
  List<VideoItem> videos = [];
  String? next;
  bool loading = false;
  bool loaded = false;
  String? error;
}
