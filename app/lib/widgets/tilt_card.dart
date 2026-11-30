import 'package:flutter/material.dart';

/// Tilts its child in 3D toward your finger while you touch it, and springs back when you
/// let go. It listens to raw pointer events, so scrolling the screen is not affected.
class TiltCard extends StatefulWidget {
  final Widget child;
  final double strength;
  const TiltCard({super.key, required this.child, this.strength = 1});

  @override
  State<TiltCard> createState() => _TiltCardState();
}

class _TiltCardState extends State<TiltCard> with SingleTickerProviderStateMixin {
  Offset _n = Offset.zero; // -1..1 from the centre of the card
  Offset _from = Offset.zero;
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 650))
    ..addListener(() => setState(() => _n = Offset.lerp(_from, Offset.zero, Curves.elasticOut.transform(_c.value))!));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _touch(PointerEvent e) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    _c.stop();
    setState(() => _n = Offset(
          (e.localPosition.dx / box.size.width * 2 - 1).clamp(-1.0, 1.0),
          (e.localPosition.dy / box.size.height * 2 - 1).clamp(-1.0, 1.0),
        ));
  }

  void _release(PointerEvent _) {
    _from = _n;
    _c.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _touch,
      onPointerMove: _touch,
      onPointerUp: _release,
      onPointerCancel: _release,
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0011)
          ..rotateX(-_n.dy * 0.09 * widget.strength)
          ..rotateY(_n.dx * 0.11 * widget.strength),
        child: widget.child,
      ),
    );
  }
}
