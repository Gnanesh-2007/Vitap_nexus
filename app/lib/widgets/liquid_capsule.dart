import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A capsule that moves like a drop of liquid: when it travels, the leading edge rushes ahead
/// while the trailing edge lags, so it stretches and thins, then the back catches up with a
/// small bounce as it settles. Give it the position of the active tab ([left], [width]).
class LiquidCapsule extends StatefulWidget {
  final double left;
  final double width;
  final List<Color> colors;
  final Duration duration;

  const LiquidCapsule({
    super.key,
    required this.left,
    required this.width,
    required this.colors,
    this.duration = const Duration(milliseconds: 680),
  });

  @override
  State<LiquidCapsule> createState() => _LiquidCapsuleState();
}

class _LiquidCapsuleState extends State<LiquidCapsule> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration);

  late double _fromL = widget.left;
  late double _fromR = widget.left + widget.width;
  late double _toL = widget.left;
  late double _toR = widget.left + widget.width;
  bool _right = true;

  @override
  void didUpdateWidget(LiquidCapsule old) {
    super.didUpdateWidget(old);
    final newL = widget.left, newR = widget.left + widget.width;
    if ((newL - _toL).abs() < 0.5 && (newR - _toR).abs() < 0.5) return;
    // start from wherever the edges are right now, so a quick second tap never jumps
    final edges = _edges();
    _fromL = edges.$1;
    _fromR = edges.$2;
    _toL = newL;
    _toR = newR;
    _right = newL >= _fromL;
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  (double, double) _edges() {
    final t = _c.value;
    // The edge that leads is quick and smooth; the edge that trails starts late and overshoots a little.
    final lead = Curves.easeOutCubic.transform(Interval(0.0, 0.7).transform(t));
    final trail = Curves.easeOutBack.transform(Interval(0.14, 1.0).transform(t));
    final lT = _right ? trail : lead;
    final rT = _right ? lead : trail;
    return (_fromL + (_toL - _fromL) * lT, _fromR + (_toR - _fromR) * rT);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final e = _edges();
        return CustomPaint(
          painter: _LiquidPainter(e.$1, e.$2, _c.isAnimating ? _c.value : 0, widget.colors),
          child: const SizedBox.expand(),
        );
      },
    );
  }
}

class _LiquidPainter extends CustomPainter {
  final double left;
  final double right;
  final double t;
  final List<Color> colors;
  const _LiquidPainter(this.left, this.right, this.t, this.colors);

  @override
  void paint(Canvas canvas, Size size) {
    // it thins out in the middle of the move, like a stretched drop
    final squash = 1 - 0.2 * math.sin(math.pi * t);
    final h = size.height * squash;
    final top = (size.height - h) / 2;
    final rect = Rect.fromLTRB(left, top, math.max(left + 8, right), top + h);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(h / 2));
    canvas.drawRRect(
      rr.shift(const Offset(0, 5)),
      Paint()
        ..color = colors.first.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
    canvas.drawRRect(rr, Paint()..shader = LinearGradient(colors: colors).createShader(rect));
    // a soft highlight along the top edge keeps it looking wet
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTRB(rect.left + h * 0.35, rect.top + 3, rect.right - h * 0.35, rect.top + h * 0.38), Radius.circular(h * 0.2)),
      Paint()..color = Colors.white.withValues(alpha: 0.14),
    );
  }

  @override
  bool shouldRepaint(_LiquidPainter old) => old.left != left || old.right != right || old.t != t || old.colors != colors;
}
