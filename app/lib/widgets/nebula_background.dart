import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../services/storage_service.dart';

/// A flowing nebula painted by a fragment shader on the GPU (shaders/nebula.frag).
///
/// It follows the colours and [energy] you give it, ripples where you touch, and turns into a
/// single still frame when calm mode is on or the phone asks for reduced motion. If the shader
/// cannot be loaded, it paints nothing, so whatever is behind it shows through.
class NebulaBackground extends StatefulWidget {
  final Color c1;
  final Color c2;
  final Color c3;
  final double energy; // 0..1
  const NebulaBackground({super.key, required this.c1, required this.c2, required this.c3, this.energy = 0.5});

  /// Loads the shader once for the whole app.
  static Future<ui.FragmentProgram?>? _loading;
  static ui.FragmentProgram? _program;

  static Future<ui.FragmentProgram?> load() => _loading ??= () async {
        try {
          _program = await ui.FragmentProgram.fromAsset('shaders/nebula.frag');
        } catch (_) {
          _program = null;
        }
        return _program;
      }();

  @override
  State<NebulaBackground> createState() => _NebulaBackgroundState();
}

class _NebulaBackgroundState extends State<NebulaBackground> with SingleTickerProviderStateMixin {
  Ticker? _ticker;
  ui.FragmentShader? _shader;
  double _time = 7.0;
  Duration _last = Duration.zero;
  Duration _lastPaint = Duration.zero;
  Offset _touch = Offset.zero;
  double _touchStrength = 0;
  bool _reduced = false;

  bool get _calm => StorageService.calmMode.value || _reduced;

  @override
  void initState() {
    super.initState();
    StorageService.calmMode.addListener(_syncTicker);
    NebulaBackground.load().then((p) {
      if (!mounted || p == null) return;
      setState(() => _shader = p.fragmentShader());
      _syncTicker();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final r = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (r != _reduced) {
      _reduced = r;
      _syncTicker();
    }
  }

  @override
  void dispose() {
    StorageService.calmMode.removeListener(_syncTicker);
    _ticker?.dispose();
    _shader?.dispose();
    super.dispose();
  }

  void _syncTicker() {
    if (!mounted) return;
    if (_calm || _shader == null) {
      _ticker?.stop();
      setState(() {});
      return;
    }
    _ticker ??= createTicker(_tick);
    if (!_ticker!.isActive) {
      _last = Duration.zero;
      _ticker!.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    _time += dt;
    _touchStrength = (_touchStrength - dt * 1.4).clamp(0.0, 1.0);
    // about 30 frames a second is plenty for a slow background and is kinder to the battery
    if ((elapsed - _lastPaint).inMilliseconds < 30) return;
    _lastPaint = elapsed;
    setState(() {});
  }

  void _press(PointerEvent e) {
    _touch = e.localPosition;
    _touchStrength = 1;
    if (_calm) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final shader = _shader;
    if (shader == null) return const SizedBox.expand();
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _press,
      onPointerMove: _press,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _NebulaPainter(
            shader: shader,
            time: _time,
            energy: _calm ? 0.25 : widget.energy,
            touch: _touch,
            touchStrength: _touchStrength,
            c1: widget.c1,
            c2: widget.c2,
            c3: widget.c3,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _NebulaPainter extends CustomPainter {
  final ui.FragmentShader shader;
  final double time;
  final double energy;
  final Offset touch;
  final double touchStrength;
  final Color c1;
  final Color c2;
  final Color c3;

  const _NebulaPainter({
    required this.shader,
    required this.time,
    required this.energy,
    required this.touch,
    required this.touchStrength,
    required this.c1,
    required this.c2,
    required this.c3,
  });

  @override
  void paint(Canvas canvas, Size size) {
    var i = 0;
    shader
      ..setFloat(i++, size.width)
      ..setFloat(i++, size.height)
      ..setFloat(i++, time)
      ..setFloat(i++, energy)
      ..setFloat(i++, touch.dx)
      ..setFloat(i++, touch.dy)
      ..setFloat(i++, touchStrength);
    for (final c in [c1, c2, c3]) {
      shader
        ..setFloat(i++, c.r)
        ..setFloat(i++, c.g)
        ..setFloat(i++, c.b);
    }
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_NebulaPainter old) =>
      old.time != time || old.energy != energy || old.touchStrength != touchStrength || old.c1 != c1 || old.c2 != c2 || old.c3 != c3;
}
