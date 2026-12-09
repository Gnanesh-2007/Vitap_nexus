import 'package:flutter/material.dart';

/// How pages arrive: the new one slides in solid from the right like a card laid on top, and
/// the one underneath steps back. Nothing fades.
class PagePush extends StatelessWidget {
  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;
  const PagePush({super.key, required this.animation, required this.secondaryAnimation, required this.child});

  @override
  Widget build(BuildContext context) {
    const curve = Curves.fastEaseInToSlowEaseOut;
    final enter = CurvedAnimation(parent: animation, curve: curve, reverseCurve: curve.flipped);
    final under = CurvedAnimation(parent: secondaryAnimation, curve: curve, reverseCurve: curve.flipped);
    return AnimatedBuilder(
      animation: Listenable.merge([enter, under]),
      child: child,
      builder: (context, child) {
        final away = 1 - enter.value;
        final back = under.value;
        final moving = away > 0.001 || back > 0.001;
        return FractionalTranslation(
          translation: Offset(away - 0.22 * back, 0),
          child: Transform.scale(
            scale: 1 - 0.07 * back,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(moving ? 28 : 0),
                boxShadow: away > 0.001 ? const [BoxShadow(color: Color(0x73000000), blurRadius: 30, offset: Offset(-8, 0))] : null,
              ),
              child: ClipRRect(borderRadius: BorderRadius.circular(moving ? 28 : 0), child: child),
            ),
          ),
        );
      },
    );
  }
}
