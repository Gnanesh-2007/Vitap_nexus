import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';
import '../utils/planning.dart';

/// "To finish on 80, you need 32 of the 40 still to come." A total, not a grade: the grade
/// for a total can depend on how the class did.
class MarkTargetPanel extends StatefulWidget {
  final MarkTarget target;
  const MarkTargetPanel({super.key, required this.target});

  @override
  State<MarkTargetPanel> createState() => _MarkTargetPanelState();
}

class _MarkTargetPanelState extends State<MarkTargetPanel> {
  double _goal = 80;

  static String _n(double v) => v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final t = widget.target;
    if (t.left <= 0) return const SizedBox.shrink();
    final need = t.need(_goal);
    final line = need <= 0
        ? 'Already there.'
        : t.reachable(_goal)
            ? 'You need ${_n(need)} of the ${_n(t.left)} still to come.'
            : 'Out of reach: the most you can finish on is ${_n(t.earned + t.left)}.';
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Finish on ${_goal.round()} out of 100', style: GoogleFonts.bricolageGrotesque(fontSize: 15, fontWeight: FontWeight.w800, color: p.ink)),
        Slider(
          value: _goal,
          min: 50,
          max: 100,
          divisions: 50,
          label: '${_goal.round()}',
          onChanged: (v) {
            if (v.round() == _goal.round()) return;
            HapticFeedback.selectionClick();
            setState(() => _goal = v);
          },
        ),
        Text(line, style: GoogleFonts.dmSans(fontSize: 13, fontWeight: FontWeight.w700, color: t.reachable(_goal) ? p.ink : p.orange)),
      ]),
    );
  }
}
