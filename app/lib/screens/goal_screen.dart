import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../providers/vtop_providers.dart';
import '../theme/app_theme.dart';
import '../utils/academic_report.dart';
import '../utils/grade_planner.dart';
import '../widgets/nexus_app_bar.dart';
import '../widgets/nexus_segmented.dart';

/// Goals: "what grades do I need to reach a CGPA?" and "which retakes help most?".
/// Everything is worked out on the phone from the grade history the app already has,
/// and nothing here changes your real grades.
class GoalScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic>? initialData;
  const GoalScreen({super.key, this.initialData});

  @override
  ConsumerState<GoalScreen> createState() => _GoalScreenState();
}

class _GoalScreenState extends ConsumerState<GoalScreen> {
  int _tab = 0;

  // Reach a target
  double? _target;
  int _courses = 6;
  int _credits = 22;

  // Retakes
  String _retakeGrade = 'A';
  Set<String>? _picked; // null until the user changes it: then the top three are ticked

  TextStyle _display(double size, Color color, {FontWeight w = FontWeight.w800, double spacing = -0.5}) =>
      GoogleFonts.bricolageGrotesque(fontSize: size, fontWeight: w, color: color, letterSpacing: spacing, height: 1.05);

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final async = ref.watch(gradesProvider);
    final passed = widget.initialData;
    final data = (passed != null && passed.isNotEmpty) ? passed : async.valueOrNull;
    final report = data == null ? null : AcademicReport.build(data);
    final now = report == null ? null : currentCgpa(report);

    Widget body;
    if (report == null || now == null) {
      body = Padding(
        padding: const EdgeInsets.fromLTRB(24, 80, 24, 0),
        child: Column(
          children: [
            Icon(Icons.flag_outlined, size: 44, color: p.inkMuted),
            const SizedBox(height: 14),
            Text(async.hasError ? 'Could not load your grades' : 'No grades to plan with yet',
                textAlign: TextAlign.center, style: _display(20, p.ink)),
            const SizedBox(height: 6),
            Text('Open Grades once while online, then come back.',
                textAlign: TextAlign.center, style: GoogleFonts.dmSans(fontSize: 13.5, color: p.inkSoft)),
          ],
        ),
      );
      if (data == null && !async.hasError) body = const Padding(padding: EdgeInsets.only(top: 120), child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
    } else {
      _target ??= ((now + 0.3) * 20).round() / 20;
      if (_target! > 10) _target = 10;
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _hero(p, report, now),
          _basisNote(p, report),
          const SizedBox(height: 16),
          TweenAnimationBuilder<double>(
            tween: Tween(end: _tab.toDouble()),
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            builder: (_, pos, _) => NexusSegmented(
              labels: const ['Reach a target', 'Retakes'],
              position: pos,
              onSelect: (i) => setState(() => _tab = i),
            ),
          ),
          const SizedBox(height: 16),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            child: KeyedSubtree(
              key: ValueKey(_tab),
              child: _tab == 0 ? _targetTab(p, report, now) : _retakeTab(p, report, now),
            ),
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: p.paper,
      appBar: const NexusAppBar(title: 'Goals', subtitle: 'Plan your CGPA'),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [body],
      ),
    );
  }

  // ---------------------------------------------------------------- hero

  /// The plans work from the graded courses that count towards the CGPA. If that is not the
  /// same as the credits earned (failed or pass/fail courses), say so instead of leaving a mismatch.
  Widget _basisNote(AppPalette p, AcademicReport r) {
    final counted = countedCourses(r).fold(0.0, (s, c) => s + c.credits);
    if (r.creditsEarned <= 0 || (counted - r.creditsEarned).abs() < 0.5) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 10, 6, 0),
      child: Text(
        'Plans use the ${_n(counted)} graded credits that count towards your CGPA. Credits earned can differ because of failed or pass/fail courses.',
        style: GoogleFonts.dmSans(fontSize: 12, height: 1.4, color: p.inkMuted),
      ),
    );
  }

  Widget _hero(AppPalette p, AcademicReport r, double now) {
    final hsl = HSLColor.fromColor(p.blue);
    final top = hsl.withLightness(hsl.lightness.clamp(0.0, 0.42)).withSaturation(hsl.saturation.clamp(0.5, 1.0)).toColor();
    final bottom = Color.lerp(top, const Color(0xFF16102E), 0.72)!;
    final counted = countedCourses(r).fold(0.0, (s, c) => s + c.credits);
    // Show the credits VTOP reports, like Grades and Journey do; fall back to our own sum.
    final earned = r.creditsEarned > 0 ? r.creditsEarned : counted;
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [top, bottom]),
        boxShadow: [BoxShadow(color: top.withValues(alpha: 0.3), blurRadius: 22, offset: const Offset(0, 10))],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('YOUR CGPA NOW', style: GoogleFonts.dmSans(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: Colors.white70)),
                const SizedBox(height: 4),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: now),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => Text(v.toStringAsFixed(2), style: _display(52, Colors.white, spacing: -2)),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(_n(earned), style: _display(26, Colors.white)),
              Text('credits earned', style: GoogleFonts.dmSans(fontSize: 12, color: Colors.white70)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _card(AppPalette p, {required Widget child, Color? color, Color? border}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: color ?? p.surface,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: border ?? p.line),
        ),
        child: child,
      );

  Widget _label(AppPalette p, String text) =>
      Text(text.toUpperCase(), style: GoogleFonts.dmSans(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: p.inkMuted));

  // ------------------------------------------------------- reach a target

  Widget _targetTab(AppPalette p, AcademicReport r, double now) {
    final upcoming = evenCourses(_courses, _credits);
    final plan = planForTarget(r, _target!, upcoming);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _card(
          p,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label(p, 'The CGPA you want'),
              const SizedBox(height: 8),
              Row(
                children: [
                  _roundBtn(p, Icons.remove_rounded, () => _setTarget(_target! - 0.05)),
                  Expanded(
                    child: Center(
                      child: Text(_target!.toStringAsFixed(2), style: _display(46, p.ink, spacing: -1.5)),
                    ),
                  ),
                  _roundBtn(p, Icons.add_rounded, () => _setTarget(_target! + 0.05)),
                ],
              ),
              Slider(
                value: _target!.clamp(5.0, 10.0),
                min: 5,
                max: 10,
                divisions: 100,
                onChanged: (v) => _setTarget(v, haptic: false),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _card(
          p,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label(p, 'Your next semester'),
              const SizedBox(height: 10),
              _stepper(p, 'Courses', _courses, 1, 10, (v) => setState(() => _courses = v)),
              const SizedBox(height: 8),
              _stepper(p, 'Credits', _credits, 1, 40, (v) => setState(() => _credits = v)),
              const SizedBox(height: 8),
              Text('Not sure? Six courses and 22 credits is typical.', style: GoogleFonts.dmSans(fontSize: 12, color: p.inkMuted)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _result(p, plan, now).animate(key: ValueKey('${plan.status}-${_target!.toStringAsFixed(2)}-$_courses-$_credits')).fadeIn(duration: 260.ms).slideY(begin: 0.03, end: 0, duration: 260.ms),
      ],
    );
  }

  void _setTarget(double v, {bool haptic = true}) {
    if (haptic) HapticFeedback.selectionClick();
    setState(() => _target = ((v.clamp(5.0, 10.0)) * 20).round() / 20);
  }

  Widget _roundBtn(AppPalette p, IconData icon, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(color: p.soft, shape: BoxShape.circle),
          child: Icon(icon, color: p.ink),
        ),
      );

  Widget _stepper(AppPalette p, String label, int value, int min, int max, ValueChanged<int> onChanged) => Row(
        children: [
          Expanded(child: Text(label, style: GoogleFonts.bricolageGrotesque(fontSize: 16, fontWeight: FontWeight.w700, color: p.ink))),
          _roundBtn(p, Icons.remove_rounded, value > min ? () => onChanged(value - 1) : () {}),
          SizedBox(width: 52, child: Center(child: Text('$value', style: _display(22, p.ink)))),
          _roundBtn(p, Icons.add_rounded, value < max ? () => onChanged(value + 1) : () {}),
        ],
      );

  Widget _result(AppPalette p, TargetPlan plan, double now) {
    switch (plan.status) {
      case PlanStatus.nothingToPlan:
        return _card(p, child: Text('Add the courses and credits for your next semester to see a plan.', style: GoogleFonts.dmSans(color: p.inkSoft)));

      case PlanStatus.safe:
        return _card(
          p,
          color: p.green.withValues(alpha: 0.12),
          border: p.green.withValues(alpha: 0.4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Already safe', style: _display(26, p.green)),
              const SizedBox(height: 6),
              Text(
                'Passing every course keeps your CGPA at ${plan.lowestPass.toStringAsFixed(2)} or higher, which is above your ${plan.target.toStringAsFixed(2)} goal.',
                style: GoogleFonts.dmSans(fontSize: 14, height: 1.4, color: p.inkSoft),
              ),
            ],
          ),
        );

      case PlanStatus.outOfReach:
        return _card(
          p,
          color: p.red.withValues(alpha: 0.1),
          border: p.red.withValues(alpha: 0.4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Out of reach in one semester', style: _display(24, p.red)),
              const SizedBox(height: 8),
              Text(
                'Even an S in all $_courses courses gives ${plan.best.toStringAsFixed(2)}. '
                'Try a target up to ${plan.best.toStringAsFixed(2)}, or plan across more than one semester.',
                style: GoogleFonts.dmSans(fontSize: 14, height: 1.4, color: p.inkSoft),
              ),
              const SizedBox(height: 12),
              _chip(p, Icons.trending_up_rounded, 'Best possible: ${plan.best.toStringAsFixed(2)}', p.red),
            ],
          ),
        );

      case PlanStatus.reachable:
        final byGrade = plan.creditsByGrade;
        final counts = <String, int>{};
        for (final m in plan.mix) {
          counts[m.grade] = (counts[m.grade] ?? 0) + 1;
        }
        final order = kLadder.map((g) => g.grade).where(counts.containsKey).toList();
        return _card(
          p,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label(p, 'You need'),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(plan.neededAverage.toStringAsFixed(2), style: _display(44, p.ink, spacing: -1.5)),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text('grade points per credit', style: GoogleFonts.dmSans(fontSize: 13, color: p.inkSoft)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _scale(p, plan.neededAverage),
              const SizedBox(height: 18),
              _label(p, 'One way to get there'),
              const SizedBox(height: 10),
              for (final g in order)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      _gradeBadge(p, g),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '${counts[g]} ${counts[g] == 1 ? 'course' : 'courses'}  ·  ${_n(byGrade[g]!)} credits',
                          style: GoogleFonts.bricolageGrotesque(fontSize: 16, fontWeight: FontWeight.w700, color: p.ink),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (plan.sameGrade != null) _chip(p, Icons.equalizer_rounded, 'Same grade everywhere: ${plan.sameGrade}', p.blue),
                  _chip(p, Icons.trending_up_rounded, 'Best possible: ${plan.best.toStringAsFixed(2)}', p.green),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Put your highest grades on the courses with the most credits: they move your CGPA the most.',
                style: GoogleFonts.dmSans(fontSize: 12.5, height: 1.4, color: p.inkMuted),
              ),
            ],
          ),
        );
    }
  }

  String _n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  /// A bar from E (5) to S (10) with a marker at the points you need.
  Widget _scale(AppPalette p, double needed) {
    final frac = ((needed - 5) / 5).clamp(0.0, 1.0);
    return Column(
      children: [
        SizedBox(
          height: 26,
          child: LayoutBuilder(
            builder: (_, c) => Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 10,
                  child: Container(
                    height: 8,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      gradient: LinearGradient(colors: [p.red.withValues(alpha: 0.7), p.orange, p.green]),
                    ),
                  ),
                ),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: frac),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOutCubic,
                  builder: (_, f, _) => Positioned(
                    left: (c.maxWidth - 22) * f,
                    top: 3,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: p.ink,
                        shape: BoxShape.circle,
                        border: Border.all(color: p.surface, width: 3),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [for (final g in ['E', 'D', 'C', 'B', 'A', 'S']) Text(g, style: GoogleFonts.dmSans(fontSize: 11, fontWeight: FontWeight.w800, color: p.inkMuted))],
        ),
      ],
    );
  }

  Color _gradeColor(AppPalette p, String g) => switch (g) {
        'S' => p.green,
        'A' => p.blue,
        'B' => const Color(0xFF9B86CB),
        'C' => p.orange,
        _ => p.red,
      };

  Widget _gradeBadge(AppPalette p, String g) => Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: _gradeColor(p, g).withValues(alpha: 0.16), borderRadius: BorderRadius.circular(16)),
        child: Text(g, style: _display(22, _gradeColor(p, g))),
      );

  Widget _chip(AppPalette p, IconData icon, String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(16)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Flexible(child: Text(text, style: GoogleFonts.dmSans(fontSize: 12.5, fontWeight: FontWeight.w800, color: color))),
          ],
        ),
      );

  // --------------------------------------------------------------- retakes

  Widget _retakeTab(AppPalette p, AcademicReport r, double now) {
    final options = retakeOptions(r, ifGrade: _retakeGrade);
    if (options.isEmpty) {
      return _card(
        p,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Nothing to retake', style: _display(22, p.ink)),
            const SizedBox(height: 6),
            Text('Every course is already at $_retakeGrade or better.', style: GoogleFonts.dmSans(color: p.inkSoft)),
          ],
        ),
      );
    }
    final picked = _picked ?? options.take(3).map((o) => o.course.code).toSet();
    final after = cgpaAfterRetakes(r, picked, ifGrade: _retakeGrade) ?? now;
    final gain = after - now;
    final shown = options.take(12).toList();
    final gradeLabels = const ['S', 'A', 'B', 'C'];
    final idx = gradeLabels.indexOf(_retakeGrade).clamp(0, gradeLabels.length - 1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _card(
          p,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label(p, 'If I score'),
              const SizedBox(height: 10),
              TweenAnimationBuilder<double>(
                tween: Tween(end: idx.toDouble()),
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                builder: (_, pos, _) => NexusSegmented(
                  labels: gradeLabels,
                  position: pos,
                  onSelect: (i) => setState(() {
                    _retakeGrade = gradeLabels[i];
                    _picked = null;
                  }),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(now.toStringAsFixed(2), style: _display(26, p.inkMuted)),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Icon(Icons.arrow_forward_rounded, color: p.inkMuted)),
                  Text(after.toStringAsFixed(2), style: _display(46, p.ink, spacing: -1.5)),
                  const Spacer(),
                  if (picked.isNotEmpty)
                    _chip(p, gain >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded, '${gain >= 0 ? '+' : ''}${gain.toStringAsFixed(2)}', gain >= 0 ? p.green : p.red),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                picked.isEmpty ? 'Tick the courses you might retake.' : 'Retaking ${picked.length} ${picked.length == 1 ? 'course' : 'courses'} and scoring $_retakeGrade in each.',
                style: GoogleFonts.dmSans(fontSize: 13, color: p.inkSoft),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final o in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _retakeRow(p, o, picked.contains(o.course.code), () {
              final next = {...picked};
              next.contains(o.course.code) ? next.remove(o.course.code) : next.add(o.course.code);
              HapticFeedback.selectionClick();
              setState(() => _picked = next);
            }),
          ),
        const SizedBox(height: 6),
        Text(
          'Only your latest attempt counts, so a retake can also lower a grade. Check your university\'s retake rules and fees before you decide.',
          style: GoogleFonts.dmSans(fontSize: 12.5, height: 1.4, color: p.inkMuted),
        ),
      ],
    );
  }

  Widget _retakeRow(AppPalette p, RetakeOption o, bool on, VoidCallback onTap) {
    final c = o.course;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: on ? p.blue.withValues(alpha: 0.12) : p.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: on ? p.blue : p.line, width: on ? 1.6 : 1),
        ),
        child: Row(
          children: [
            _gradeBadge(p, c.grade),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: GoogleFonts.bricolageGrotesque(fontSize: 15.5, fontWeight: FontWeight.w800, color: p.ink, height: 1.1)),
                  const SizedBox(height: 3),
                  Text('${c.code}  ·  ${_n(c.credits)} credits', style: GoogleFonts.dmSans(fontSize: 12, color: p.inkMuted)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('+${o.gain.toStringAsFixed(2)}', style: _display(18, p.green)),
                Text('CGPA', style: GoogleFonts.dmSans(fontSize: 10.5, fontWeight: FontWeight.w700, color: p.inkMuted)),
              ],
            ),
            const SizedBox(width: 8),
            Icon(on ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: on ? p.blue : p.inkMuted),
          ],
        ),
      ),
    );
  }
}
