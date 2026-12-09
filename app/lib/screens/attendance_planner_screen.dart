import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../providers/auth_provider.dart';
import '../providers/vtop_providers.dart';
import '../services/api_client.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../utils/leave_plan.dart';
import '../widgets/nexus_app_bar.dart';

TextStyle _big(double s, Color c) => GoogleFonts.bricolageGrotesque(fontSize: s, fontWeight: FontWeight.w800, color: c, height: 1.1);
TextStyle _small(double s, Color c, [FontWeight w = FontWeight.w600]) => GoogleFonts.dmSans(fontSize: s, color: c, fontWeight: w);

/// "74.9", never rounded up to a line it has not reached.
String _pct(double v) => ((v * 10).floor() / 10).toStringAsFixed(1);

/// Tap the day you leave and the day you are back; every subject's fate shows underneath.
class AttendancePlannerScreen extends ConsumerStatefulWidget {
  const AttendancePlannerScreen({super.key});

  @override
  ConsumerState<AttendancePlannerScreen> createState() => _PlannerState();
}

class _PlannerState extends ConsumerState<AttendancePlannerScreen> {
  Map<String, DayInfo> _calendar = const {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadCalendar();
  }

  Future<void> _loadCalendar() async {
    try {
      final auth = ref.read(authProvider);
      final user = auth.username;
      final sem = auth.activeSemesterId ?? '';
      final saved = await StorageService.getCache('academic_calendar', username: user, semesterId: sem);
      var days = calendarDays(saved is Map ? Map<String, dynamic>.from(saved) : null);
      if (days.isNotEmpty && mounted) setState(() => _calendar = days);
      final creds = await StorageService.getCredentials();
      final fresh = await apiService.fetchAcademicCalendar(
        username: user ?? creds['username'] ?? '',
        password: auth.password ?? creds['password'] ?? '',
        semSubId: sem,
      );
      days = calendarDays(fresh);
      if (days.isNotEmpty) {
        await StorageService.setCache('academic_calendar', fresh, username: user, semesterId: sem);
        if (mounted) setState(() => _calendar = days);
      }
    } catch (_) {
      // the header says when it is working without the calendar
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final attendance = ref.watch(attendanceProvider).valueOrNull ?? (StorageService.getMemoryCache('attendance') as List?) ?? const [];
    final timetable = ref.watch(timetableProvider).valueOrNull ?? (StorageService.getMemoryCache('timetable') as Map<String, dynamic>?) ?? const <String, dynamic>{};
    return Scaffold(
      backgroundColor: p.paper,
      appBar: NexusAppBar(
        title: 'Plan a leave',
        subtitle: _calendar.isNotEmpty
            ? 'Synced with your VTOP calendar'
            : (_loading ? 'Reading your VTOP calendar...' : 'No VTOP calendar: holidays unknown'),
      ),
      body: LeavePlanner(attendance: attendance, timetable: timetable, calendar: _calendar),
    );
  }
}

class LeavePlanner extends StatefulWidget {
  final List<dynamic> attendance;
  final Map<String, dynamic> timetable;
  final Map<String, DayInfo> calendar;

  /// Replaceable for tests.
  final DateTime? today;
  const LeavePlanner({super.key, required this.attendance, required this.timetable, required this.calendar, this.today});

  @override
  State<LeavePlanner> createState() => _LeavePlannerState();
}

class _LeavePlannerState extends State<LeavePlanner> {
  late final DateTime _today = DateUtils.dateOnly(widget.today ?? DateTime.now());
  late DateTime _month = DateTime(_today.year, _today.month);
  DateTime? _from;
  DateTime? _to;
  int _turn = 1;

  void _tap(DateTime d) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_from == null || _to != null || d.isBefore(_from!)) {
        _from = d;
        _to = null;
      } else {
        _to = d;
      }
    });
  }

  void _go(int by) => setState(() {
        _turn = by;
        _month = DateTime(_month.year, _month.month + by);
      });

  Widget _day(AppPalette p, Color accent, DateTime d) {
    final info = dayInfo(widget.calendar, d);
    final past = d.isBefore(_today);
    final classes = classesOnDay(widget.timetable, widget.calendar, d);
    final end = _to ?? _from;
    final inside = _from != null && !d.isBefore(_from!) && !d.isAfter(end!);
    final edge = inside && (DateUtils.isSameDay(d, _from) || DateUtils.isSameDay(d, end));
    final holiday = info.follows == null && info.known;
    final fg = edge ? Theme.of(context).colorScheme.onPrimary : (past ? p.inkMuted.withValues(alpha: 0.45) : (holiday ? p.green : p.ink));
    return Semantics(
      button: !past,
      selected: inside,
      label: '${DateFormat('d MMMM').format(d)}, ${holiday ? 'holiday' : '$classes classes'}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: past ? null : () => _tap(d),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: edge ? accent : (inside ? accent.withValues(alpha: 0.22) : (holiday && !past ? p.green.withValues(alpha: 0.12) : null)),
            borderRadius: BorderRadius.circular(14),
            border: DateUtils.isSameDay(d, _today) && !edge ? Border.all(color: accent, width: 1.4) : null,
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('${d.day}', style: _small(14, fg, FontWeight.w800)),
            const SizedBox(height: 2),
            // one dot for each class, up to four
            SizedBox(
              height: 4,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < (past ? 0 : classes.clamp(0, 4)); i++)
                  Container(width: 4, height: 4, margin: const EdgeInsets.symmetric(horizontal: 0.8), decoration: BoxDecoration(shape: BoxShape.circle, color: edge ? fg : p.inkMuted)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _calendarCard(AppPalette p, Color accent) {
    final lead = _month.weekday - 1;
    final count = DateUtils.getDaysInMonth(_month.year, _month.month);
    final first = _month.year == _today.year && _month.month == _today.month;
    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v < -200) _go(1);
        if (v > 200 && !first) _go(-1);
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(24), border: Border.all(color: p.line)),
        child: Column(children: [
          Row(children: [
            IconButton(tooltip: 'Previous month', onPressed: first ? null : () => _go(-1), icon: const Icon(Icons.chevron_left_rounded)),
            Expanded(child: Text(DateFormat('MMMM yyyy').format(_month), textAlign: TextAlign.center, style: _big(17, p.ink))),
            IconButton(tooltip: 'Next month', onPressed: () => _go(1), icon: const Icon(Icons.chevron_right_rounded)),
          ]),
          Row(children: [for (final d in ['M', 'T', 'W', 'T', 'F', 'S', 'S']) Expanded(child: Center(child: Text(d, style: _small(11, p.inkMuted, FontWeight.w800))))]),
          const SizedBox(height: 4),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(position: Tween(begin: Offset(0.12 * _turn, 0), end: Offset.zero).animate(a), child: child),
              ),
              child: GridView.count(
                key: ValueKey(_month),
                crossAxisCount: 7,
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (var i = 0; i < lead; i++) const SizedBox(),
                  for (var d = 1; d <= count; d++) _day(p, accent, DateTime(_month.year, _month.month, d)),
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final accent = Theme.of(context).colorScheme.primary;
    final from = _from;
    final days = from == null ? <DateTime>[] : daysBetween(from, _to ?? from);
    final impact = leaveImpact(widget.timetable, widget.attendance, days, widget.calendar);
    final bad = impact.where((i) => i.drops).length;
    final missed = impact.fold(0, (a, i) => a + i.missed);
    final off = days.where((d) => classesOnDay(widget.timetable, widget.calendar, d) == 0).length;
    final holidays = <String>{for (final d in days) ?dayInfo(widget.calendar, d).why};
    final unknown = widget.calendar.isNotEmpty && days.any((d) => !dayInfo(widget.calendar, d).known);
    final f = DateFormat('d MMM');
    final tone = bad == 0 ? p.green : p.orange;

    return ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 40), children: [
      _calendarCard(p, accent),
      const SizedBox(height: 8),
      Text('Dots are classes. Green days are holidays.', textAlign: TextAlign.center, style: _small(11.5, p.inkMuted)),
      const SizedBox(height: 14),
      if (from == null)
        Text('Tap the day you leave, then the day you are back.', textAlign: TextAlign.center, style: _big(16, p.ink))
      else ...[
        AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: tone.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(24), border: Border.all(color: tone.withValues(alpha: 0.5))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_to == null ? f.format(from) : '${f.format(from)} → ${f.format(_to!)}', style: _small(12.5, p.inkMuted, FontWeight.w800)),
            const SizedBox(height: 6),
            Text(
              missed == 0
                  ? 'Free ride. No classes missed.'
                  : bad == 0
                      ? 'Go for it. Everything stays safe.'
                      : '$bad ${bad == 1 ? 'subject falls' : 'subjects fall'} below 75%',
              style: _big(21, tone),
            ),
            const SizedBox(height: 6),
            Text('$missed ${missed == 1 ? 'class' : 'classes'} missed  ·  $off ${off == 1 ? 'day' : 'days'} with no class', style: _small(12.5, p.ink)),
            if (holidays.isNotEmpty) Text(holidays.take(3).join(', '), style: _small(12, p.inkMuted)),
            if (unknown) Text('Some dates are not on the VTOP calendar yet, so they are counted as normal days.', style: _small(11.5, p.inkMuted)),
          ]),
        ),
        const SizedBox(height: 12),
        for (final (n, i) in impact.indexed)
          TweenAnimationBuilder<double>(
            key: ValueKey('${i.name}$from$_to'),
            tween: Tween(begin: 0, end: 1),
            duration: Duration(milliseconds: 260 + 60 * n.clamp(0, 8)),
            curve: Curves.easeOutCubic,
            builder: (_, t, child) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 16 * (1 - t)), child: child)),
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: i.drops ? p.orange.withValues(alpha: 0.6) : p.line)),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(i.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: _small(13.5, p.ink, FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text('misses ${i.missed}  ·  now ${_pct(i.before)}%', style: _small(12, p.inkMuted)),
                  ]),
                ),
                const SizedBox(width: 10),
                Text('${_pct(i.after)}%', style: _big(22, i.drops ? p.orange : p.ink)),
              ]),
            ),
          ),
      ],
    ]);
  }
}
