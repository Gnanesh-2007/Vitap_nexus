import 'package:flutter/material.dart';

/// A number that runs up to its value, and glides to the next one when it changes.
class CountUp extends StatelessWidget {
  final double value;
  final TextStyle style;
  final String Function(double) format;
  const CountUp({super.key, required this.value, required this.style, required this.format});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => Text(format(v), style: style),
      );
}
