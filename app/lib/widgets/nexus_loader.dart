import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The app's own loader: an arc sweeps round a faint ring with the amber "you are here" dot
/// riding its head, and the arc breathes between short and long as it turns.
class NexusLoader extends StatefulWidget {
  final double size;
  final Color? color;
  const NexusLoader({super.key, this.size = 72, this.color});

  @override
  State<NexusLoader> createState() => _NexusLoaderState();
}

class _NexusLoaderState extends State<NexusLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Theme.of(context).colorScheme.primary;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => CustomPaint(size: Size.square(widget.size), painter: _LoaderPainter(_c.value, color)),
      ),
    );
  }
}

class _LoaderPainter extends CustomPainter {
  final double t;
  final Color color;
  const _LoaderPainter(this.t, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * 0.11;
    final r = (size.width - w) / 2;
    final c = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: c, radius: r);

    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..color = color.withValues(alpha: 0.16),
    );

    // The head runs ahead at a steady pace; the tail catches up and falls back, so the arc stretches and shrinks.
    final head = t * math.pi * 2 * 1.0 - math.pi / 2;
    final length = 0.35 + 1.45 * (0.5 - 0.5 * math.cos(t * math.pi * 2)); // radians of arc, 0.35..2.25
    canvas.drawArc(
      rect,
      head - length,
      length,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w
        ..color = color,
    );

    final dot = c + Offset(math.cos(head), math.sin(head)) * r;
    canvas.drawCircle(dot, w * 0.95, Paint()..color = const Color(0xFFCBB686).withValues(alpha: 0.3)..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.9));
    canvas.drawCircle(dot, w * 0.62, Paint()..color = const Color(0xFFCBB686));
  }

  @override
  bool shouldRepaint(_LoaderPainter old) => old.t != t || old.color != color;
}
