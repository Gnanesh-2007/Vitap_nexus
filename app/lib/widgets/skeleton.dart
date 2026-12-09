import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Grey outlines shaped like the cards that are on their way, gently breathing.
class SkeletonList extends StatefulWidget {
  final String label;
  final int count;
  const SkeletonList({super.key, this.label = 'Loading', this.count = 5});

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList> with SingleTickerProviderStateMixin {
  late final _breath = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    Widget bar(double widthFactor, double height) => FractionallySizedBox(
          widthFactor: widthFactor,
          child: Container(height: height, decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(height / 2))),
        );
    return Semantics(
      label: widget.label,
      child: FadeTransition(
        opacity: Tween(begin: 0.45, end: 1.0).animate(CurvedAnimation(parent: _breath, curve: Curves.easeInOut)),
        child: ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          itemCount: widget.count,
          itemBuilder: (_, i) => Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.line)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              bar(i.isEven ? 0.62 : 0.78, 16),
              const SizedBox(height: 10),
              bar(i.isEven ? 0.4 : 0.34, 11),
              const SizedBox(height: 16),
              bar(1, 6),
            ]),
          ),
        ),
      ),
    );
  }
}
