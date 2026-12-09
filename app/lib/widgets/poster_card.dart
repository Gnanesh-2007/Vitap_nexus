import 'package:flutter/material.dart';

/// The headline card of a screen: near-black, with thick rings of the theme colour sweeping out
/// of the top corner. Text on it is white.
class PosterCard extends StatelessWidget {
  final Widget child;
  final Color? accent;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;
  const PosterCard({super.key, required this.child, this.accent, this.padding = const EdgeInsets.all(20), this.radius = 28, this.onTap});

  @override
  Widget build(BuildContext context) {
    final colour = accent ?? Theme.of(context).colorScheme.primary;
    final hsl = HSLColor.fromColor(colour);
    final top = hsl.withLightness(0.16).withSaturation(hsl.saturation.clamp(0.0, 0.5)).toColor();
    final bottom = hsl.withLightness(0.07).withSaturation(hsl.saturation.clamp(0.0, 0.4)).toColor();
    final ring = hsl.withLightness(0.62).withSaturation(hsl.saturation.clamp(0.45, 0.8)).toColor();
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [top, bottom]),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: CustomPaint(
              painter: _Rings(ring),
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class _Rings extends CustomPainter {
  final Color color;
  const _Rings(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final base = size.shortestSide;
    final centre = Offset(size.width * 1.02, -size.height * 0.06);
    final paint = Paint()..style = PaintingStyle.stroke;
    for (final (radius, width, alpha) in [(base * 0.34, base * 0.075, 0.9), (base * 0.56, base * 0.05, 0.36), (base * 0.76, base * 0.028, 0.18)]) {
      paint
        ..strokeWidth = width
        ..color = color.withValues(alpha: alpha);
      canvas.drawCircle(centre, radius, paint);
    }
  }

  @override
  bool shouldRepaint(_Rings old) => old.color != color;
}
