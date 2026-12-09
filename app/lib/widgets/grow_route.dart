import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'motion/page_push.dart';

/// Where the last tapped tile is on screen. The next page opened grows out of it.
Rect? _origin;

void growFrom(BuildContext tile) {
  final box = tile.findRenderObject();
  if (box is RenderBox && box.hasSize) _origin = box.localToGlobal(Offset.zero) & box.size;
}

/// The page starts as the tile and opens out to full screen, and closes back into it.
/// Without a tile it slides in.
Route<T> growRoute<T>(Widget page) {
  final from = _origin;
  _origin = null;
  return PageRouteBuilder<T>(
    pageBuilder: (_, _, _) => page,
    transitionDuration: const Duration(milliseconds: 420),
    reverseTransitionDuration: const Duration(milliseconds: 340),
    transitionsBuilder: (context, animation, _, child) {
      final t = CurvedAnimation(parent: animation, curve: Curves.easeInOutCubicEmphasized);
      if (from == null) return PagePush(animation: animation, secondaryAnimation: const AlwaysStoppedAnimation(0), child: child);
      return AnimatedBuilder(
        animation: t,
        child: child,
        builder: (context, child) {
          if (t.value >= 1) return child!;
          final screen = Offset.zero & MediaQuery.sizeOf(context);
          return ClipRRect(
            clipper: _Window(Rect.lerp(from, screen, t.value)!, lerpDouble(22, 0, t.value)!),
            child: child,
          );
        },
      );
    },
  );
}

class _Window extends CustomClipper<RRect> {
  final Rect rect;
  final double radius;
  const _Window(this.rect, this.radius);

  @override
  RRect getClip(Size size) => RRect.fromRectAndRadius(rect, Radius.circular(radius));

  @override
  bool shouldReclip(_Window old) => old.rect != rect || old.radius != radius;
}
