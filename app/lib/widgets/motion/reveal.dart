import 'dart:math' as math;

import 'package:flutter/material.dart';

/// How things arrive: each card swings up from lying slightly back, like a page being stood
/// upright, one shortly after the other. No plain fade.
class Reveal extends StatefulWidget {
  final int index;
  final Widget child;
  const Reveal({super.key, required this.child, this.index = 0});

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  static const _each = 560;
  late final int _wait = widget.index.clamp(0, 7) * 65;
  late final _c = AnimationController(vsync: this, duration: Duration(milliseconds: _each + _wait));
  late final _t = CurvedAnimation(parent: _c, curve: Interval(_wait / (_each + _wait), 1, curve: Curves.easeOutQuart));

  @override
  void initState() {
    super.initState();
    _c.forward();
  }

  @override
  void dispose() {
    _t.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _t,
      child: widget.child,
      builder: (_, child) {
        final left = 1 - _t.value;
        // not yet its turn: keep its place, draw nothing
        return Visibility(
          visible: _t.value > 0,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: Transform(
            alignment: Alignment.topCenter,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..translateByDouble(0, 46 * left, 0, 1)
              ..rotateX(-math.pi / 5 * left)
              ..scaleByDouble(1 - 0.08 * left, 1 - 0.08 * left, 1, 1),
            child: child,
          ),
        );
      },
    );
  }
}
