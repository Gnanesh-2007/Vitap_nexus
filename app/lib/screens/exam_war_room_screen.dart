import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../providers/vtop_providers.dart';
import '../services/storage_service.dart';
import '../services/war_room_store.dart';
import '../services/widget_sync_service.dart';
import '../theme/app_theme.dart';
import '../utils/study_plan.dart';
import '../widgets/nebula_background.dart';
import '../widgets/sheet_kit.dart';
import 'focus_timer_screen.dart';

/// Reads VTOP's exam list (groups of subjects, or an old flat list) into plain exams.
List<StudyExam> examsFromVtop(List<dynamic> raw) {
  final out = <StudyExam>[];
  final seen = <String>{};
  for (final m in WidgetSyncService.flattenExams(raw)) {
    final dt = WidgetSyncService.parseExamDate((m['exam_date'] ?? '').toString());
    if (dt == null) continue;
    final code = (m['course_code'] ?? '').toString().trim();
    final day = dateOnly(dt);
    if (!seen.add('$code|${dayKey(day)}')) continue;
    out.add(StudyExam(code: code, name: (m['course_name'] ?? code).toString().trim(), date: day, type: (m['_type'] ?? m['exam_type'] ?? '').toString().trim()));
  }
  out.sort((a, b) => a.date.compareTo(b.date));
  return out;
}

class ExamWarRoomScreen extends ConsumerStatefulWidget {
  const ExamWarRoomScreen({super.key});

  @override
  ConsumerState<ExamWarRoomScreen> createState() => _ExamWarRoomScreenState();
}

class _ExamWarRoomScreenState extends ConsumerState<ExamWarRoomScreen> {
  Map<String, List<WarTopic>> _topics = {};
  Map<String, int> _focus = {};
  int _daily = 180;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final t = await WarRoomStore.loadTopics();
    final f = await WarRoomStore.loadFocus();
    final d = await WarRoomStore.loadDailyMinutes();
    if (!mounted) return;
    setState(() {
      _topics = t;
      _focus = f;
      _daily = d;
      _loaded = true;
    });
  }

  List<dynamic> _list(AsyncValue<List<dynamic>> a, String cacheKey) {
    final v = a.valueOrNull;
    if (v != null && v.isNotEmpty) return v;
    final mem = StorageService.getMemoryCache(cacheKey);
    if (mem is List && mem.isNotEmpty) return List<dynamic>.from(mem);
    return const [];
  }

  Future<void> _startFocus(String subject, String? topic, int minutes) async {
    HapticFeedback.mediumImpact();
    final done = await Navigator.of(context).push<int>(MaterialPageRoute(builder: (_) => FocusTimerScreen(subject: subject, topic: topic, minutes: minutes)));
    if (done == null || done <= 0) return;
    final f = await WarRoomStore.addFocus(done);
    if (!mounted) return;
    setState(() => _focus = f);
    nexusToast(context, '$done minutes logged. Streak: ${computeStreak(f, DateTime.now())} days');
  }

  Future<void> _editTopics(StudyExam e) async {
    final current = [...(_topics[e.code] ?? const <WarTopic>[])];
    await showNexusSheet<void>(context, (_) => _TopicsSheet(
          title: e.name,
          topics: current,
          onChanged: (list) async {
            _topics[e.code] = list;
            await WarRoomStore.saveTopics(e.code, list);
            if (mounted) setState(() {});
          },
        ));
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final accent = Theme.of(context).colorScheme.primary;
    final exams = examsFromVtop(_list(ref.watch(examScheduleProvider), 'exam_schedule'));
    final strength = strengthFromMarks(_list(ref.watch(marksProvider), 'marks'));
    final now = DateTime.now();
    final today = dateOnly(now);
    final upcoming = [for (final e in exams) if (!e.date.isBefore(today)) e];
    final plan = buildPlan(exams: upcoming, today: today, dailyMinutes: _daily, strength: strength, topics: WarRoomStore.pending(_topics));
    final streak = computeStreak(_focus, now);
    final todayDone = _focus[dayKey(today)] ?? 0;
    final next = upcoming.isEmpty ? null : upcoming.first;
    final daysToNext = next?.date.difference(today).inDays;

    TextStyle label() => GoogleFonts.dmSans(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: p.inkMuted);

    return Scaffold(
      backgroundColor: p.paper,
      body: ListView(
        padding: EdgeInsets.zero,
        physics: const BouncingScrollPhysics(),
        children: [
          // ---- hero
          SizedBox(
            height: 270,
            child: Stack(children: [
              Positioned.fill(
                child: NebulaBackground(
                  c1: const Color(0xFFD02A3A),
                  c2: const Color(0xFF1C0710),
                  c3: const Color(0xFFFF8A65),
                  energy: next == null ? 0.3 : (1 - ((daysToNext ?? 30) / 30).clamp(0.0, 1.0)) * 0.7 + 0.25,
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 20, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.arrow_back_rounded, color: Colors.white)),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(left: 12, bottom: 18),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('War room', style: GoogleFonts.bricolageGrotesque(fontSize: 38, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -1)),
                        const SizedBox(height: 2),
                        Text(
                          next == null
                              ? 'No exams coming up. Pull to sync your exam schedule first.'
                              : daysToNext == 0
                                  ? '${next.name} is TODAY. Good luck.'
                                  : '${next.name} in $daysToNext ${daysToNext == 1 ? 'day' : 'days'}',
                          style: GoogleFonts.dmSans(fontSize: 14.5, fontWeight: FontWeight.w700, color: Colors.white.withValues(alpha: 0.9)),
                        ),
                        const SizedBox(height: 12),
                        Row(children: [
                          _Pill(icon: Icons.local_fire_department_rounded, text: '$streak day${streak == 1 ? '' : 's'} streak'),
                          const SizedBox(width: 8),
                          _Pill(icon: Icons.timer_outlined, text: '$todayDone min today'),
                        ]),
                      ]),
                    ),
                  ]),
                ),
              ),
            ]),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 60),
            child: !_loaded
                ? const SizedBox(height: 120)
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (plan.isEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(28), border: Border.all(color: p.line)),
                        child: Text('When your exam schedule is synced, a day-by-day plan appears here.', style: GoogleFonts.dmSans(fontSize: 14, color: p.inkMuted, height: 1.4)),
                      ),
                    ] else ...[
                      Text('TODAY', style: label()),
                      const SizedBox(height: 10),
                      if (plan.first.sessions.isEmpty)
                        _Card(child: Text(plan.first.exams.isNotEmpty ? 'Exam day. Breathe, then go win it.' : 'Nothing to study today.', style: GoogleFonts.dmSans(fontSize: 14, color: p.inkMuted)))
                      else
                        for (final s in plan.first.sessions)
                          _SessionCard(session: s, accent: accent, onStart: () => _startFocus(s.name, s.topic, s.minutes > 50 ? 50 : s.minutes)),
                      const SizedBox(height: 26),
                      Text('STUDY TIME PER DAY', style: label()),
                      const SizedBox(height: 10),
                      Wrap(spacing: 8, children: [
                        for (final m in const [120, 180, 240, 300])
                          ChoiceChip(
                            label: Text('${m ~/ 60} h'),
                            selected: _daily == m,
                            onSelected: (_) async {
                              HapticFeedback.selectionClick();
                              setState(() => _daily = m);
                              await WarRoomStore.saveDailyMinutes(m);
                            },
                          ),
                      ]),
                      const SizedBox(height: 26),
                      Text('SUBJECTS', style: label()),
                      const SizedBox(height: 10),
                      for (final e in upcoming) _SubjectRow(exam: e, strength: strength[e.code], topics: _topics[e.code] ?? const [], onTap: () => _editTopics(e)),
                      const SizedBox(height: 26),
                      Text('THE ROAD AHEAD', style: label()),
                      const SizedBox(height: 10),
                      for (final d in plan.skip(1).take(14)) _DayRow(day: d),
                    ],
                  ]),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Pill({required this.icon, required this.text});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: Colors.white),
          const SizedBox(width: 6),
          Text(text, style: GoogleFonts.dmSans(fontSize: 12.5, fontWeight: FontWeight.w800, color: Colors.white)),
        ]),
      );
}

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});
  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(24), border: Border.all(color: p.line)),
      child: child,
    );
  }
}

class _SessionCard extends StatelessWidget {
  final PlannedSession session;
  final Color accent;
  final VoidCallback onStart;
  const _SessionCard({required this.session, required this.accent, required this.onStart});
  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return _Card(
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(session.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: GoogleFonts.bricolageGrotesque(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink, height: 1.1)),
            const SizedBox(height: 4),
            Text('${session.minutes} min${session.revision ? '  ·  revision' : ''}', style: GoogleFonts.dmSans(fontSize: 12, fontWeight: FontWeight.w700, color: p.inkMuted)),
            if (session.topic != null) ...[
              const SizedBox(height: 4),
              Text(session.topic!, maxLines: 3, overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontSize: 13, color: p.ink)),
            ],
          ]),
        ),
        const SizedBox(width: 10),
        FilledButton(onPressed: onStart, child: const Text('Focus')),
      ]),
    );
  }
}

class _SubjectRow extends StatelessWidget {
  final StudyExam exam;
  final double? strength;
  final List<WarTopic> topics;
  final VoidCallback onTap;
  const _SubjectRow({required this.exam, required this.strength, required this.topics, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final done = topics.where((t) => t.done).length;
    final (String tag, Color tone) = strength == null
        ? ('No marks yet', p.inkMuted)
        : strength! < 0.5
            ? ('Needs work', p.orange)
            : strength! < 0.75
                ? ('Okay', p.blue)
                : ('Strong', p.green);
    return GestureDetector(
      onTap: onTap,
      child: _Card(
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(exam.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontSize: 15, fontWeight: FontWeight.w800, color: p.ink)),
              const SizedBox(height: 3),
              Text('${DateFormat('d MMM').format(exam.date)}${exam.type.isEmpty ? '' : '  ·  ${exam.type}'}  ·  ${topics.isEmpty ? 'add topics' : '$done/${topics.length} topics'}',
                  style: GoogleFonts.dmSans(fontSize: 12, color: p.inkMuted)),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: tone.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
            child: Text(tag, style: GoogleFonts.dmSans(fontSize: 11.5, fontWeight: FontWeight.w800, color: tone)),
          ),
        ]),
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  final PlanDay day;
  const _DayRow({required this.day});
  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final exam = day.exams.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 56,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(DateFormat('EEE').format(day.day), style: GoogleFonts.dmSans(fontSize: 11.5, fontWeight: FontWeight.w800, color: p.inkMuted)),
            Text(DateFormat('d MMM').format(day.day), style: GoogleFonts.dmSans(fontSize: 13, fontWeight: FontWeight.w800, color: p.ink)),
          ]),
        ),
        Expanded(
          child: exam
              ? Text('EXAM: ${day.exams.map((e) => e.name).join(', ')}', style: GoogleFonts.dmSans(fontSize: 13.5, fontWeight: FontWeight.w800, color: p.red))
              : day.sessions.isEmpty
                  ? Text('Rest', style: GoogleFonts.dmSans(fontSize: 13.5, color: p.inkMuted))
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      for (final s in day.sessions)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Text('${s.name}  ·  ${s.minutes} min${s.topic == null ? '' : '  ·  ${s.topic}'}', maxLines: 2, overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontSize: 13, color: p.ink)),
                        ),
                    ]),
        ),
      ]),
    );
  }
}

class _TopicsSheet extends StatefulWidget {
  final String title;
  final List<WarTopic> topics;
  final Future<void> Function(List<WarTopic>) onChanged;
  const _TopicsSheet({required this.title, required this.topics, required this.onChanged});
  @override
  State<_TopicsSheet> createState() => _TopicsSheetState();
}

class _TopicsSheetState extends State<_TopicsSheet> {
  late final List<WarTopic> _topics = [...widget.topics];
  final _paste = TextEditingController();

  @override
  void dispose() {
    _paste.dispose();
    super.dispose();
  }

  void _commit() => widget.onChanged([..._topics]);

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Topics', style: GoogleFonts.bricolageGrotesque(fontSize: 26, fontWeight: FontWeight.w800, color: p.ink, letterSpacing: -0.6)),
      Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontSize: 13, fontWeight: FontWeight.w600, color: p.inkMuted)),
      const SizedBox(height: 12),
      for (var i = 0; i < _topics.length; i++)
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _topics[i].done,
          title: Text(_topics[i].title, style: GoogleFonts.dmSans(fontSize: 14, fontWeight: FontWeight.w600, color: p.ink, decoration: _topics[i].done ? TextDecoration.lineThrough : null)),
          secondary: IconButton(
            icon: Icon(Icons.close_rounded, size: 18, color: p.inkMuted),
            onPressed: () {
              setState(() => _topics.removeAt(i));
              _commit();
            },
          ),
          onChanged: (_) {
            HapticFeedback.selectionClick();
            setState(() => _topics[i] = _topics[i].toggled());
            _commit();
          },
        ),
      const SizedBox(height: 8),
      TextField(
        controller: _paste,
        minLines: 3,
        maxLines: 6,
        decoration: InputDecoration(
          hintText: 'Paste or type topics, one per line',
          filled: true,
          fillColor: p.soft,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        ),
      ),
      const SizedBox(height: 10),
      SizedBox(
        width: double.infinity,
        child: FilledButton.tonal(
          onPressed: () {
            final add = parseTopics(_paste.text);
            if (add.isEmpty) return;
            final have = _topics.map((t) => t.title.toLowerCase()).toSet();
            setState(() {
              for (final t in add) {
                if (have.add(t.toLowerCase())) _topics.add(WarTopic(t));
              }
              _paste.clear();
            });
            _commit();
          },
          child: const Text('Add topics'),
        ),
      ),
    ]);
  }
}
