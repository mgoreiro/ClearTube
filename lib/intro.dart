// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Miguel González Oreiro — ClearTube. Software libre bajo GPL 3.0 o posterior,
// SIN GARANTÍA. Ver el archivo LICENSE.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:logging/logging.dart';
import 'package:media_kit/media_kit.dart';

import 'settings.dart';

/// Logotipo de ClearTube: una «C» abierta hacia la derecha (la abertura
/// apunta en la dirección del play) con un triángulo de reproducción dentro.
/// Con [background] se dibuja sobre un cuadrado redondeado oscuro, como en el
/// icono de la aplicación.
class ClearTubeLogo extends StatelessWidget {
  const ClearTubeLogo({super.key, this.size = 120, this.background = false});

  final double size;
  final bool background;

  static const violet = Color(0xFF6C4DE0);
  static const teal = Color(0xFF2DD4BF);
  static const ink = Color(0xFF16141B);

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _LogoPainter(background)),
      );
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.background);

  final bool background;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 100; // el dibujo está pensado en una cuadrícula de 100
    if (background) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(22 * u)),
        Paint()..color = ClearTubeLogo.ink,
      );
    }
    // Aro: 270° con la abertura a la derecha (±45° alrededor del eje x).
    canvas.drawArc(
      Rect.fromCircle(center: Offset(50 * u, 50 * u), radius: 36 * u),
      math.pi / 4,
      math.pi * 1.5,
      false,
      Paint()
        ..color = ClearTubeLogo.violet
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14 * u
        ..strokeCap = StrokeCap.round,
    );
    final play = Path()
      ..moveTo(42 * u, 34 * u)
      ..lineTo(68 * u, 50 * u)
      ..lineTo(42 * u, 66 * u)
      ..close();
    canvas.drawPath(play, Paint()..color = ClearTubeLogo.teal);
    canvas.drawPath(
      play,
      Paint()
        ..color = ClearTubeLogo.teal
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5 * u
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _LogoPainter old) => old.background != background;
}

/// Muestra la intro una vez al abrir la app y después [child].
///
/// Homenaje a la entrada de Winamp: logo, una frase hablada y fuera. Se cierra
/// al pulsar cualquier tecla o hacer clic. Se desactiva en Configuración.
class IntroGate extends StatefulWidget {
  const IntroGate({super.key, required this.enabled, required this.child});

  /// false en pruebas automáticas (`--play`, `--quit-after`).
  final bool enabled;
  final Widget child;

  @override
  State<IntroGate> createState() => _IntroGateState();
}

class _IntroGateState extends State<IntroGate> with SingleTickerProviderStateMixin {
  static final _log = Logger('Intro');
  static const _total = Duration(milliseconds: 3600);

  late final AnimationController _anim = AnimationController(vsync: this, duration: _total);
  final _focus = FocusNode();
  Player? _player;
  Timer? _fallback;
  var _showing = false;
  var _decided = false;

  @override
  void initState() {
    super.initState();
    _decide();
  }

  Future<void> _decide() async {
    var show = widget.enabled;
    if (show) {
      final s = AppSettings();
      await s.load();
      show = s.showIntro;
    }
    if (!mounted) return;
    setState(() {
      _decided = true;
      _showing = show;
    });
    if (!show) return;
    _log.info('Mostrando la intro');
    _focus.requestFocus();
    unawaited(_anim.forward().whenComplete(_finish));
    // Por si la animación no avanza (ventana minimizada, etc.).
    _fallback = Timer(_total + const Duration(seconds: 2), _finish);
    unawaited(_playSound());
  }

  Future<void> _playSound() async {
    try {
      final p = Player();
      _player = p;
      await p.open(Media('asset:///assets/intro.wav'));
    } catch (e) {
      // Sin sonido la intro sigue siendo válida.
      _log.warning('No se pudo reproducir el sonido de la intro: $e');
    }
  }

  void _finish() {
    if (!_showing) return;
    _fallback?.cancel();
    final p = _player;
    _player = null;
    if (p != null) unawaited(p.dispose());
    if (mounted) setState(() => _showing = false);
  }

  @override
  void dispose() {
    _fallback?.cancel();
    _anim.dispose();
    _focus.dispose();
    final p = _player;
    if (p != null) unawaited(p.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_decided) return const ColoredBox(color: Color(0xFF121016));
    if (!_showing) return widget.child;
    return KeyboardListener(
      focusNode: _focus,
      onKeyEvent: (e) => _finish(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _finish,
        child: ColoredBox(
          color: const Color(0xFF121016),
          child: Center(
            child: AnimatedBuilder(
              animation: _anim,
              builder: (_, __) {
                double step(double from, double to) =>
                    Curves.easeOut.transform(((_anim.value - from) / (to - from)).clamp(0.0, 1.0));
                final logo = step(0.0, 0.22);
                final name = step(0.18, 0.36);
                final tag = step(0.38, 0.62);
                final out = 1 - step(0.90, 1.0);
                return Opacity(
                  opacity: out,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Opacity(
                        opacity: logo,
                        child: Transform.scale(
                          scale: 0.6 + 0.4 * logo,
                          child: const ClearTubeLogo(size: 128),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Opacity(
                        opacity: name,
                        child: const Text(
                          'ClearTube',
                          style: TextStyle(fontSize: 40, fontWeight: FontWeight.w300, letterSpacing: 2),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Opacity(
                        opacity: tag,
                        child: Text(
                          'you really enjoy YouTube',
                          style: TextStyle(fontSize: 16, letterSpacing: 1.5, color: Colors.white.withValues(alpha: 0.7)),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
