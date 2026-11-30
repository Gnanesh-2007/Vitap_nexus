import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The Nexus mark drawing itself: a ring fills to 75% with the amber "you are here" dot
/// travelling along its head, then the N is drawn stroke by stroke. It is the same shape
/// as the app icon. With [repeat] it replays with a short pause, for loading screens.
class NexusLogoAnimated extends StatefulWidget {
  final double size;
  final bool repeat;
  final Duration duration;
  const NexusLogoAnimated({
    super.key,
    this.size = 96,
    this.repeat = false,
    this.duration = const Duration(milliseconds: 2200),
  });

  @override
  State<NexusLogoAnimated> createState() => _NexusLogoAnimatedState();
}

class _NexusLogoAnimatedState extends State<NexusLogoAnimated> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration);

  @override
  void initState() {
    super.initState();
    if (widget.repeat) {
      _c.repeat(period: widget.duration + const Duration(milliseconds: 900));
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => CustomPaint(
          size: Size.square(widget.size),
          painter: NexusLogoPainter(
            // The repeating version spends the last part of each cycle holding the finished mark.
            widget.repeat ? (_c.value * (widget.duration.inMilliseconds + 900) / widget.duration.inMilliseconds).clamp(0.0, 1.0) : _c.value,
          ),
        ),
      ),
    );
  }
}

/// Paints the icon at animation progress [t] (0 = nothing, 1 = the finished icon).
class NexusLogoPainter extends CustomPainter {
  final double t;
  const NexusLogoPainter(this.t);

  static const _top = Color(0xFF6B4DFF);
  static const _bottom = Color(0xFFFF4D8D);
  static const _dot = Color(0xFFFFD166);

  static double _seg(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final u = s / 432.0 * 1.08;
    final c = Offset(s / 2, s / 2);

    // rounded-square gradient background (the icon itself)
    final rect = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(s * 0.225));
    canvas.drawRRect(
      rr,
      Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_top, _bottom]).createShader(rect),
    );
    canvas.save();
    canvas.clipRRect(rr);

    final bgFade = Curves.easeOut.transform(_seg(t, 0.0, 0.18));
    final ringW = 28 * u;
    final R = 138 * u;
    final arcRect = Rect.fromCircle(center: c, radius: R);

    // faint track
    canvas.drawArc(
      arcRect,
      -math.pi / 2,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringW
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.28 * bgFade),
    );

    // the fill: 12 o'clock clockwise to 75%
    final fill = Curves.easeInOutCubic.transform(_seg(t, 0.10, 0.62));
    final sweep = fill * math.pi * 1.5;
    if (sweep > 0) {
      canvas.drawArc(
        arcRect,
        -math.pi / 2,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ringW
          ..strokeCap = StrokeCap.round
          ..color = Colors.white,
      );
    }

    // the "you are here" dot rides the head of the fill, then pops when it arrives
    final ang = -math.pi / 2 + sweep;
    final head = c + Offset(math.cos(ang), math.sin(ang)) * R;
    final pop = Curves.easeOutBack.transform(_seg(t, 0.56, 0.74));
    final dotR = 25 * u * (fill == 0 ? 0 : (0.55 + 0.45 * pop));
    if (dotR > 0) {
      canvas.drawCircle(head, dotR * 1.9, Paint()..color = _dot.withValues(alpha: 0.28)..maskFilter = MaskFilter.blur(BlurStyle.normal, dotR * 0.8));
      canvas.drawCircle(head, dotR, Paint()..color = _dot);
    }

    // the N, drawn stroke by stroke
    final nPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 24 * u
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white;
    final x0 = c.dx - 36 * u, x1 = c.dx + 36 * u;
    final y0 = c.dy - 46 * u, y1 = c.dy + 46 * u;
    void stroke(Offset a, Offset b, double p) {
      if (p <= 0) return;
      canvas.drawLine(a, Offset.lerp(a, b, Curves.easeOut.transform(p))!, nPaint);
    }

    stroke(Offset(x0, y1), Offset(x0, y0), _seg(t, 0.58, 0.76));
    stroke(Offset(x0, y0), Offset(x1, y1), _seg(t, 0.72, 0.90));
    stroke(Offset(x1, y1), Offset(x1, y0), _seg(t, 0.86, 1.0));

    canvas.restore();
  }

  @override
  bool shouldRepaint(NexusLogoPainter old) => old.t != t;
}
