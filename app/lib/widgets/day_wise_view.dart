import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../theme/app_theme.dart';
import '../utils/day_wise.dart';

/// Every class of one course: a summary with the streak, a ribbon with one square per class,
/// filters, and the classes grouped by month. Replaces the old plain table.
class DayWiseView extends StatefulWidget {
  final List<dynamic> rows;
  const DayWiseView({super.key, required this.rows});

  @override
  State<DayWiseView> createState() => _DayWiseViewState();
}

enum _Filter { all, present, absent, onDuty }

class _DayWiseViewState extends State<DayWiseView> {
  _Filter _filter = _Filter.all;

  Color _tone(AppPalette p, SessionStatus s) => switch (s) {
        SessionStatus.present => p.green,
        SessionStatus.absent => p.red,
        SessionStatus.onDuty => p.orange,
      };

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final sessions = parseSessions(widget.rows);
    final sum = summarize(sessions);
    final ordered = chronological(sessions);

    bool keep(Session s) => switch (_filter) {
          _Filter.all => true,
          _Filter.present => s.status == SessionStatus.present,
          _Filter.absent => s.status == SessionStatus.absent,
          _Filter.onDuty => s.status == SessionStatus.onDuty,
        };
    final groups = groupByMonth(sessions.where(keep).toList());

    final tone = sum.percent >= 85 ? p.green : (sum.percent >= 75 ? p.orange : p.red);
    final hsl = HSLColor.fromColor(tone);
    final top = hsl.withLightness(hsl.lightness.clamp(0.0, 0.40)).toColor();
    final bottom = Color.lerp(top, const Color(0xFF16102E), 0.72)!;

    Widget chip(_Filter f, String label, int n, Color color) {
      final on = _filter == f;
      return GestureDetector(
        onTap: () => setState(() => _filter = f),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: on ? color : p.soft,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text('$label  $n', style: GoogleFonts.dmSans(fontSize: 12.5, fontWeight: FontWeight.w800, color: on ? Colors.white : p.inkSoft)),
        ),
      );
    }

    var rowIndex = 0;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
      children: [
        // ---- summary
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [top, bottom]),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 78,
                height: 78,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: (sum.percent / 100).clamp(0.0, 1.0)),
                  duration: const Duration(milliseconds: 1000),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox.expand(
                        child: CircularProgressIndicator(
                          value: v,
                          strokeWidth: 8,
                          strokeCap: StrokeCap.round,
                          backgroundColor: Colors.white.withValues(alpha: 0.22),
                          valueColor: const AlwaysStoppedAnimation(Colors.white),
                        ),
                      ),
                      Text('${(v * 100).round()}%', style: GoogleFonts.bricolageGrotesque(fontSize: 19, fontWeight: FontWeight.w800, color: Colors.white)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${sum.attended} of ${sum.total} classes', style: GoogleFonts.bricolageGrotesque(fontSize: 21, fontWeight: FontWeight.w800, color: Colors.white, height: 1.05)),
                    const SizedBox(height: 8),
                    if (sum.missedInARow > 0)
                      _pill(Icons.warning_amber_rounded, 'Missed the last ${sum.missedInARow}')
                    else if (sum.currentStreak > 1)
                      _pill(Icons.local_fire_department_rounded, '${sum.currentStreak} in a row')
                    else
                      _pill(Icons.check_rounded, 'Attended the last class'),
                  ],
                ),
              ),
            ],
          ),
        ).animate().fadeIn(duration: 350.ms).slideY(begin: 0.05, end: 0, duration: 400.ms, curve: Curves.easeOutCubic),

        // ---- the ribbon: one square per class
        const SizedBox(height: 22),
        Row(
          children: [
            Text('EVERY CLASS', style: GoogleFonts.dmSans(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: p.inkMuted)),
            const Spacer(),
            _legend(p.green, 'Present'),
            if (sum.onDuty > 0) ...[const SizedBox(width: 10), _legend(p.orange, 'On duty')],
            const SizedBox(width: 10),
            _legend(p.red, 'Absent'),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (var i = 0; i < ordered.length; i++)
              Container(
                width: 15,
                height: 15,
                decoration: BoxDecoration(color: _tone(p, ordered[i].status), borderRadius: BorderRadius.circular(5)),
              ).animate().fadeIn(delay: (i < 120 ? 25 * i : 3000).ms, duration: 250.ms).scale(begin: const Offset(0.4, 0.4), delay: (i < 120 ? 25 * i : 3000).ms, duration: 300.ms, curve: Curves.easeOutBack),
          ],
        ),

        // ---- filters
        const SizedBox(height: 22),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            chip(_Filter.all, 'All', sum.total, p.ink.withValues(alpha: 0.9)),
            chip(_Filter.present, 'Present', sum.present, p.green),
            chip(_Filter.absent, 'Absent', sum.absent, p.red),
            if (sum.onDuty > 0) chip(_Filter.onDuty, 'On duty', sum.onDuty, p.orange),
          ],
        ),

        // ---- by month
        if (groups.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 36),
            child: Center(child: Text('Nothing to show for this filter.', style: GoogleFonts.dmSans(color: p.inkMuted))),
          ),
        for (final g in groups) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
            child: Row(
              children: [
                Text(g.label, style: GoogleFonts.bricolageGrotesque(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: p.ink)),
                const Spacer(),
                Text(
                  g.absent == 0 ? 'All ${g.attended} attended' : '${g.attended} attended  ·  ${g.absent} missed',
                  style: GoogleFonts.dmSans(fontSize: 12, fontWeight: FontWeight.w700, color: g.absent == 0 ? p.green : p.inkMuted),
                ),
              ],
            ),
          ),
          for (final s in g.sessions)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _SessionRow(session: s, tone: _tone(p, s.status))
                  .animate()
                  .fadeIn(delay: (rowIndex < 14 ? 40 * rowIndex++ : 0).ms, duration: 300.ms)
                  .slideX(begin: 0.05, end: 0, duration: 340.ms, curve: Curves.easeOutCubic),
            ),
        ],
      ],
    );
  }

  Widget _pill(IconData icon, String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(14)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: Colors.white),
            const SizedBox(width: 5),
            Flexible(child: Text(text, style: GoogleFonts.dmSans(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white))),
          ],
        ),
      );

  Widget _legend(Color c, String label) {
    final p = AppPalette.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 9, height: 9, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 4),
        Text(label, style: GoogleFonts.dmSans(fontSize: 10.5, fontWeight: FontWeight.w700, color: p.inkMuted)),
      ],
    );
  }
}

class _SessionRow extends StatelessWidget {
  final Session session;
  final Color tone;
  const _SessionRow({required this.session, required this.tone});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final d = session.date;
    final absent = session.status == SessionStatus.absent;
    final label = switch (session.status) {
      SessionStatus.present => 'Present',
      SessionStatus.absent => 'Absent',
      SessionStatus.onDuty => 'On duty',
    };
    final icon = switch (session.status) {
      SessionStatus.present => Icons.check_rounded,
      SessionStatus.absent => Icons.close_rounded,
      SessionStatus.onDuty => Icons.work_outline_rounded,
    };
    final detail = [if (session.slot.isNotEmpty) session.slot, if (session.time.isNotEmpty) session.time].join('  ·  ');

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
      decoration: BoxDecoration(
        color: absent ? tone.withValues(alpha: p.isDark ? 0.14 : 0.09) : p.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: absent ? tone.withValues(alpha: 0.4) : p.line),
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: BoxDecoration(color: tone.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(16)),
            child: Column(
              children: [
                Text(d == null ? '–' : '${d.day}', style: GoogleFonts.bricolageGrotesque(fontSize: 21, fontWeight: FontWeight.w800, height: 1, color: tone)),
                const SizedBox(height: 2),
                Text(d == null ? '' : DateFormat('EEE', 'en_US').format(d).toUpperCase(), style: GoogleFonts.dmSans(fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: tone)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d == null ? session.rawDate : DateFormat('d MMMM yyyy', 'en_US').format(d),
                  style: GoogleFonts.bricolageGrotesque(fontSize: 15, fontWeight: FontWeight.w700, color: p.ink),
                ),
                if (detail.isNotEmpty) Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontSize: 12, color: p.inkMuted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: tone.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(14)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: tone),
                const SizedBox(width: 4),
                Text(label, style: GoogleFonts.dmSans(fontSize: 12, fontWeight: FontWeight.w800, color: tone)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
