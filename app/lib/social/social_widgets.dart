/// Small shared pieces that make the Social screens feel smooth: things ease in instead of
/// popping, rows react when pressed, and loading shows the shape of what is coming. Everything
/// switches itself off for people who have turned animations off in Android.
library;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';

/// A round avatar with a colour taken from the name, so each friend looks different.
class SocialAvatar extends StatelessWidget {
  final String name;
  final double size;
  const SocialAvatar({super.key, required this.name, required this.size});

  @override
  Widget build(BuildContext context) {
    final hue = name.codeUnits.fold<int>(7, (a, c) => (a * 31 + c) % 360).toDouble();
    final a = HSLColor.fromAHSL(1, hue, 0.62, 0.52).toColor();
    final b = HSLColor.fromAHSL(1, (hue + 45) % 360, 0.68, 0.45).toColor();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [a, b], begin: Alignment.topLeft, end: Alignment.bottomRight)),
      child: Text(name.isEmpty ? '?' : name[0].toUpperCase(), style: GoogleFonts.bricolageGrotesque(fontSize: size * 0.42, fontWeight: FontWeight.w800, color: Colors.white)),
    );
  }
}

/// Fades and slides its child up into place once, when it first appears. A [delay] lets a list
/// ripple in one row after another.
class FadeSlideIn extends StatefulWidget {
  final Widget child;
  final Duration delay;
  final double distance;
  const FadeSlideIn({super.key, required this.child, this.delay = Duration.zero, this.distance = 14});

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  static const _run = Duration(milliseconds: 300);
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.delay + _run)..forward();
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Interval(widget.delay.inMilliseconds / (widget.delay + _run).inMilliseconds, 1, curve: Curves.easeOutCubic),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return widget.child;
    return AnimatedBuilder(
      animation: _t,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _t.value,
        child: Transform.translate(offset: Offset(0, (1 - _t.value) * widget.distance), child: child),
      ),
    );
  }
}

/// Shrinks a touch while pressed, so a tap feels like it landed.
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  const Pressable({super.key, required this.child, this.onTap, this.onLongPress, this.scale = 0.97});

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _down && !still ? widget.scale : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// A softly pulsing grey block: stands in for content that is still loading.
class SkeletonBox extends StatefulWidget {
  final double? width;
  final double height;
  final double radius;
  const SkeletonBox({super.key, this.width, required this.height, this.radius = 10});

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(color: Color.lerp(p.soft, p.line, _c.value), borderRadius: BorderRadius.circular(widget.radius)),
      ),
    );
  }
}

/// A friend-list row made of skeleton blocks.
class SkeletonRow extends StatelessWidget {
  const SkeletonRow({super.key});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: p.line)),
      child: const Row(children: [
        SkeletonBox(width: 44, height: 44, radius: 22),
        SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SkeletonBox(width: 110, height: 14),
            SizedBox(height: 8),
            SkeletonBox(width: 170, height: 11),
          ]),
        ),
      ]),
    );
  }
}
