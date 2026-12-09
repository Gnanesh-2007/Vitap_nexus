import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';
import '../utils/attendance_calculator.dart';

TextStyle _big(double s, Color c) => GoogleFonts.bricolageGrotesque(fontSize: s, fontWeight: FontWeight.w800, color: c, height: 1.1);
TextStyle _small(double s, Color c, [FontWeight w = FontWeight.w600]) => GoogleFonts.dmSans(fontSize: s, color: c, fontWeight: w);

/// A subject as a tank of water: it fills to your attendance, the dashed line is 75%, and the
/// bunks you can afford are your "lives". Try skipping or attending and watch the level move.
class AttendanceSummary extends StatefulWidget {
  final int attended;
  final int total;

  /// VTOP's own figure, shown until something is tried.
  final double percentage;

  /// Label and value pairs shown underneath.
  final List<(String, String)> details;
  const AttendanceSummary({super.key, required this.attended, required this.total, required this.percentage, this.details = const []});

  @override
  State<AttendanceSummary> createState() => _AttendanceSummaryState();
}

class _AttendanceSummaryState extends State<AttendanceSummary> with SingleTickerProviderStateMixin {
  late final _wave = AnimationController(vsync: this, duration: const Duration(seconds: 3));
  int _skip = 0;
  int _attend = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _wave.stop();
    } else if (!_wave.isAnimating) {
      _wave.repeat();
    }
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  Widget _stepper(AppPalette p, String label, int value, ValueChanged<int> set) {
    Widget button(IconData icon, String tip, int next) => IconButton.filledTonal(
          tooltip: '$tip $label',
          onPressed: next < 0 || next > 60
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  setState(() => set(next));
                },
          icon: Icon(icon, size: 20),
        );
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(20)),
      child: Column(children: [
        Text('$label next', style: _small(12, p.inkMuted, FontWeight.w800)),
        const SizedBox(height: 6),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          button(Icons.remove_rounded, 'Less', value - 1),
          Text('$value', style: _big(24, p.ink)),
          button(Icons.add_rounded, 'More', value + 1),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final tried = _skip + _attend > 0;
    final attended = widget.attended + _attend;
    final total = widget.total + _skip + _attend;
    final counted = total > 0;
    final pct = !tried ? widget.percentage : attended * 100 / total;
    final stats = AttendanceCalculator.calculateBunkStats(attended, total);
    final ok = stats['canBunk'] == true;
    final count = stats['count'] as int;
    final color = !counted ? p.inkMuted : (ok ? (count == 0 ? p.orange : p.green) : p.red);
    final title = !counted
        ? 'No classes counted yet'
        : ok
            ? (count == 0 ? 'Last life gone. Show up.' : '$count ${count == 1 ? 'bunk' : 'bunks'} in the bank')
            : 'Attend $count in a row to escape';

    return ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 28), children: [
      Center(
        child: SizedBox(
          width: 230,
          height: 230,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: counted ? (pct / 100).clamp(0.0, 1.0) : 0),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (_, level, _) => AnimatedBuilder(
              animation: _wave,
              builder: (_, _) => CustomPaint(
                painter: _Tank(level: level, phase: _wave.value, color: color, back: p.soft, line: p.ink),
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(counted ? '${((level * 1000).floor() / 10).toStringAsFixed(1)}%' : '–', style: _big(44, p.ink)),
                    Text('$attended of $total', style: _small(13, p.ink)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 18),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        transitionBuilder: (child, a) => ScaleTransition(scale: Tween(begin: 0.85, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: child)),
        child: Text(title, key: ValueKey(title), textAlign: TextAlign.center, style: _big(20, color)),
      ),
      if (counted && count > 0) ...[
        const SizedBox(height: 12),
        Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
          for (var i = 0; i < count.clamp(0, 12); i++)
            TweenAnimationBuilder<double>(
              key: ValueKey('$ok$i'),
              tween: Tween(begin: 0, end: 1),
              duration: Duration(milliseconds: 300 + i * 60),
              curve: Curves.easeOutBack,
              builder: (_, s, child) => Transform.scale(scale: s, child: child),
              child: Icon(ok ? Icons.favorite_rounded : Icons.radio_button_unchecked_rounded, size: 22, color: color),
            ),
          if (count > 12) Text('+${count - 12}', style: _big(16, color)),
        ]),
      ],
      const SizedBox(height: 22),
      Row(children: [
        Expanded(child: _stepper(p, 'Skip', _skip, (v) => _skip = v)),
        const SizedBox(width: 12),
        Expanded(child: _stepper(p, 'Attend', _attend, (v) => _attend = v)),
      ]),
      SizedBox(
        height: 44,
        child: tried
            ? TextButton(onPressed: () => setState(() => _skip = _attend = 0), child: const Text('Back to today'))
            : const SizedBox.shrink(),
      ),
      for (final (label, value) in widget.details)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 100, child: Text(label, style: _small(12.5, p.inkMuted))),
            Expanded(child: Text(value, style: _small(13, p.ink, FontWeight.w700))),
          ]),
        ),
    ]);
  }
}

class _Tank extends CustomPainter {
  final double level;
  final double phase;
  final Color color;
  final Color back;
  final Color line;
  const _Tank({required this.level, required this.phase, required this.color, required this.back, required this.line});

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: centre, radius: r)));
    canvas.drawCircle(centre, r, Paint()..color = back);
    for (final (shift, alpha, height) in [(0.5, 0.28, 9.0), (0.0, 0.55, 6.0)]) {
      final top = size.height * (1 - level);
      final path = Path()..moveTo(0, size.height);
      for (var x = 0.0; x <= size.width; x += 3) {
        path.lineTo(x, top + math.sin((x / size.width + phase + shift) * 2 * math.pi) * height);
      }
      path
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: alpha));
    }
    // the 75% line
    final y = size.height * 0.25;
    final dash = Paint()
      ..color = line.withValues(alpha: 0.55)
      ..strokeWidth = 1.6;
    for (var x = 0.0; x < size.width; x += 12) {
      canvas.drawLine(Offset(x, y), Offset(x + 6, y), dash);
    }
    canvas.restore();
    canvas.drawCircle(
        centre,
        r - 1.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = color);
  }

  @override
  bool shouldRepaint(_Tank old) => old.level != level || old.phase != phase || old.color != color;
}
