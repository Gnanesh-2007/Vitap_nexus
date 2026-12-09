import 'attendance_planner_screen.dart';
import '../widgets/grow_route.dart';
import '../widgets/command_palette_modal.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../providers/auth_provider.dart';
import '../providers/vtop_providers.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../utils/today_logic.dart';
import '../utils/vtop_helpers.dart';
import '../widgets/character_badge.dart';
import '../utils/attendance_warnings.dart';
import '../widgets/motion/reveal.dart';
import '../widgets/nebula_background.dart';
import '../widgets/motion/nexus_motion.dart';
import '../widgets/tilt_card.dart';
import 'academic_calendar_screen.dart';
import 'assignments_screen.dart';
import 'biometric_screen.dart';
import 'cgpa_calculator_screen.dart';
import 'courses_screen.dart';
import 'faculty_screen.dart';
import 'goal_screen.dart';
import 'grades_screen.dart';
import 'mentor_screen.dart';
import 'outings_screen.dart';
import 'payments_screen.dart';
import 'profile_screen.dart';
import 'vtop_webview_screen.dart';

/// Nexus "Today": the home screen, built around how the day feels right now.
class TodayScreen extends ConsumerStatefulWidget {
  final void Function(int)? onNavigateTab;
  const TodayScreen({super.key, this.onNavigateTab});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> with WidgetsBindingObserver {
  final ValueNotifier<DateTime> _now = ValueNotifier(DateTime.now());
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _now.value = DateTime.now());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!ref.read(dashboardProvider).hasData) {
        ref.read(dashboardProvider.notifier).reloadForCurrentUser();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _now.value = DateTime.now();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _now.dispose();
    super.dispose();
  }

  void _push(Widget screen) {
    HapticFeedback.selectionClick();
    Navigator.of(context).push(growRoute<void>(screen));
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final dash = ref.watch(dashboardProvider);
    final profileAsync = ref.watch(profileProvider);
    final ttAsync = ref.watch(timetableProvider);
    final attAsync = ref.watch(attendanceProvider);

    final data = dash.data ?? {};
    Map<String, dynamic> pick(AsyncValue<Map<String, dynamic>> a, String key) {
      final v = a.valueOrNull;
      if (v != null && v.isNotEmpty) return v;
      return (data[key] as Map<String, dynamic>?) ?? (StorageService.getMemoryCache(key) as Map<String, dynamic>? ?? {});
    }

    final profile = pick(profileAsync, 'profile');
    final timetable = pick(ttAsync, 'timetable');
    final attendance = (attAsync.valueOrNull != null && attAsync.valueOrNull!.isNotEmpty)
        ? attAsync.valueOrNull!
        : ((data['attendance'] as List<dynamic>?) ?? (StorageService.getMemoryCache('attendance') as List<dynamic>? ?? const []));

    final rawName = profile['student_name']?.toString() ?? profile['name']?.toString() ?? auth.username ?? 'Student';
    final name = VtopHelpers.extractCallingName(rawName, auth.username);
    final pfp = profile['base64_pfp']?.toString() ?? profile['photo']?.toString() ?? profile['picture']?.toString();

    final p = AppPalette.of(context);
    return Scaffold(
      backgroundColor: p.paper,
      body: SafeArea(
        bottom: false,
        child: ValueListenableBuilder<DateTime>(
            valueListenable: _now,
            builder: (context, now, _) {
              final classes = timetable.isEmpty ? <ClassOccurrence>[] : VtopHelpers.classesOn(timetable, now);
              final state = TodayState.from(classes, now);
              final accent = Theme.of(context).colorScheme.primary;
              Color colorOf(String code) => accent;

              final sections = <Widget>[
                _Header(now: now, name: name, line: dayLine(state, now), pfp: pfp, onAvatar: () => _push(const ProfileScreen())),
                _Hero(state: state, now: now),
                if (attendanceWarnings(attendance).isNotEmpty)
                  _Warnings(items: attendanceWarnings(attendance), onTap: () => widget.onNavigateTab?.call(1)),
                if (state.next != null || state.ongoing != null)
                  _SkipCard(
                    cls: state.next ?? state.ongoing!,
                    verdict: skipVerdictFor(state.next ?? state.ongoing!, attendance),
                    isNext: state.next != null,
                    onTap: () => widget.onNavigateTab?.call(1),
                  ),
                if (classes.isNotEmpty) _DayStrip(classes: classes, now: now, colorOf: colorOf),
                _Jump(
                  items: [
                    _Tile('Exams', Icons.event_note_rounded, const Color(0xFFCB9386), () => widget.onNavigateTab?.call(4)),
                    _Tile('Leave', Icons.luggage_rounded, const Color(0xFF8A86CB), () => _push(const AttendancePlannerScreen())),
                    _Tile('Grades', Icons.auto_graph_rounded, const Color(0xFF8A86CB), () => _push(GradesScreen(initialData: data['grade_history'] as Map<String, dynamic>?))),
                    _Tile('Goals', Icons.flag_rounded, const Color(0xFFB77F58), () => _push(GoalScreen(initialData: data['grade_history'] as Map<String, dynamic>?))),
                    _Tile('Courses', Icons.auto_stories_rounded, const Color(0xFF3E9088), () => _push(const CoursesScreen())),
                    _Tile('Assignments', Icons.task_alt_rounded, const Color(0xFFBA975F), () => _push(const AssignmentsScreen())),
                    _Tile('Calendar', Icons.calendar_month_rounded, const Color(0xFFC37392), () => _push(const AcademicCalendarScreen())),
                    _Tile('CGPA lab', Icons.calculate_rounded, const Color(0xFF708FC2), () => _push(const CgpaCalculatorScreen())),
                    _Tile('Faculty', Icons.groups_rounded, const Color(0xFF9B86CB), () => _push(const FacultyScreen())),
                    _Tile('Mentor', Icons.support_agent_rounded, const Color(0xFF3D8F86), () => _push(const MentorScreen())),
                    _Tile('Outings', Icons.directions_walk_rounded, const Color(0xFFC58677), () => _push(const OutingsScreen())),
                    _Tile('Payments', Icons.account_balance_wallet_rounded, const Color(0xFF3A8867), () => _push(const PaymentsScreen())),
                    _Tile('Biometric', Icons.fingerprint_rounded, const Color(0xFF64748B), () => _push(const BiometricScreen())),
                    _Tile('VTOP', Icons.public_rounded, const Color(0xFF4A8EAD), () => _push(const VtopWebViewScreen())),
                  ],
                ),
                if (attendance.isNotEmpty) _Rings(attendance: attendance, onTap: () => widget.onNavigateTab?.call(1)),
              ];

              return ListView(
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
                children: [
                  for (var i = 0; i < sections.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: Reveal(key: ValueKey('sec$i'), index: i, child: sections[i]),
                    ),
                ],
              );
            },
          ),
      ),
    );
  }
}

TextStyle _display(double size, {Color? color, FontWeight weight = FontWeight.w800, double? height, double spacing = -0.5}) =>
    GoogleFonts.bricolageGrotesque(fontSize: size, fontWeight: weight, color: color, height: height, letterSpacing: spacing);

// ---------------------------------------------------------------------------

class _Header extends StatelessWidget {
  final DateTime now;
  final String name;
  final String line;
  final String? pfp;
  final VoidCallback onAvatar;
  const _Header({required this.now, required this.name, required this.line, required this.pfp, required this.onAvatar});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final h = now.hour;
    final hello = h < 5 ? 'Still up' : h < 12 ? 'Good morning' : h < 17 ? 'Good afternoon' : h < 21 ? 'Good evening' : 'Night owl';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${DateFormat('d MMM').format(now).toUpperCase()}  ·  $hello, $name',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1, color: p.inkMuted)),
              const SizedBox(height: 2),
              Text(DateFormat('EEEE').format(now), style: _display(44, color: p.ink, height: 1.05)),
              const SizedBox(height: 4),
              Text(line, style: GoogleFonts.dmSans(fontSize: 13.5, color: p.inkSoft, height: 1.3)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filledTonal(tooltip: 'Search', onPressed: () => NexusCommandPaletteModal.show(context), icon: const Icon(Icons.search_rounded)),
        const SizedBox(width: 6),
        _Avatar(name: name, pfp: pfp, onTap: onAvatar),
      ],
    );
  }
}

/// The photo in the header. It remembers the decoded picture, so the once-a-second
/// refresh of the screen does not rebuild (and flicker) the image, and it follows the
/// avatar chosen in Profile.
class _Avatar extends StatefulWidget {
  final String name;
  final String? pfp;
  final VoidCallback onTap;
  const _Avatar({required this.name, required this.pfp, required this.onTap});

  @override
  State<_Avatar> createState() => _AvatarState();
}

class _AvatarState extends State<_Avatar> {
  ImageProvider? _image;
  String? _builtFor;

  @override
  void initState() {
    super.initState();
    StorageService.avatarChanged.addListener(_refresh);
    _resolve();
  }

  @override
  void didUpdateWidget(_Avatar old) {
    super.didUpdateWidget(old);
    if (old.pfp != widget.pfp) _resolve();
  }

  @override
  void dispose() {
    StorageService.avatarChanged.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(_resolve);
  }

  /// Chosen avatar first, then the VTOP photo, otherwise the initial.
  void _resolve() {
    final custom = StorageService.getCustomAvatarPathSync();
    final key = custom != null && custom.isNotEmpty ? 'asset:$custom' : 'pfp:${widget.pfp?.hashCode}';
    if (key == _builtFor) return;
    _builtFor = key;
    if (custom != null && custom.isNotEmpty) {
      _image = AssetImage(custom);
      return;
    }
    final pfp = widget.pfp;
    _image = null;
    if (pfp != null && pfp.length > 100) {
      try {
        _image = MemoryImage(base64Decode(pfp.contains(',') ? pfp.split(',').last : pfp));
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: p.soft,
          border: Border.all(color: p.line, width: 1.5),
          image: _image == null ? null : DecorationImage(image: _image!, fit: BoxFit.cover),
        ),
        alignment: Alignment.center,
        child: _image == null
            ? Text(widget.name.isEmpty ? '?' : widget.name[0].toUpperCase(), style: _display(22, color: p.ink))
            : null,
      ),
    );
  }
}

// ---------------------------------------------------------------------------

/// How lively the nebula is for each kind of moment: calm when you are done, busier before class.
double _moodEnergy(DayMood m) => switch (m) {
      DayMood.inClass => 0.55,
      DayMood.soon => 0.95,
      DayMood.free => 0.4,
      DayMood.done => 0.2,
      DayMood.noClasses => 0.25,
    };

String _moodLabel(DayMood m) => switch (m) {
      DayMood.inClass => 'IN CLASS',
      DayMood.soon => 'STARTING SOON',
      DayMood.free => 'NEXT UP',
      DayMood.done => 'ALL DONE',
      DayMood.noClasses => 'FREE DAY',
    };

String _clock(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

/// The one thing Home is for: what is on now or next, where it is, and how long is left.
class _Hero extends StatelessWidget {
  final TodayState state;
  final DateTime now;
  const _Hero({required this.state, required this.now});

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    // deep enough for white text in both themes
    final hsl = HSLColor.fromColor(accent);
    final top = hsl.withLightness(0.30).withSaturation(hsl.saturation.clamp(0.0, 0.5)).toColor();
    final bottom = hsl.withLightness(0.15).withSaturation(hsl.saturation.clamp(0.0, 0.45)).toColor();
    final cls = state.ongoing ?? state.next;
    String title;
    String left;
    String when;
    String room = '';
    double? progress;
    switch (state.mood) {
      case DayMood.inClass:
        title = cls!.courseName;
        left = '${_clock(cls.remainingAt(now) ?? Duration.zero)} left';
        when = 'until ${DateFormat('h:mm a').format(cls.end ?? now)}';
        room = cls.venue;
        progress = cls.progressAt(now);
      case DayMood.soon:
      case DayMood.free:
        title = cls!.courseName;
        left = 'in ${_clock(cls.startsInAt(now) ?? Duration.zero)}';
        when = VtopHelpers.formatItemTimeRange(cls.info);
        room = cls.venue;
      case DayMood.done:
        title = 'That is a wrap for today';
        left = 'Done';
        when = '${state.total} classes finished';
      case DayMood.noClasses:
        title = 'Nothing on the timetable';
        left = 'Free';
        when = 'Use the time well';
    }
    final soon = state.mood == DayMood.soon;
    return TiltCard(
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [top, bottom]),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(children: [
          Positioned.fill(
            child: NebulaBackground(c1: top, c2: bottom, c3: Color.lerp(top, Colors.white, 0.2)!, energy: (_moodEnergy(state.mood) * 0.4).clamp(0.0, 1.0)),
          ),
          Positioned(right: 6, top: 6, child: CharacterBadge(mood: state.mood, size: 78)),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_moodLabel(state.mood),
                  style: GoogleFonts.dmSans(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: soon ? const Color(0xFFF2C287) : Colors.white70)),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(right: 70),
                child: Text(title,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: _display(24, color: Colors.white, height: 1.1, spacing: -0.5)),
              ),
              const SizedBox(height: 16),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    FittedBox(fit: BoxFit.scaleDown, child: Text(left, style: _display(34, color: Colors.white, height: 1, spacing: -0.8))),
                    const SizedBox(height: 4),
                    Text(when, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontSize: 12.5, color: Colors.white70)),
                  ]),
                ),
                if (room.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  Container(
                    constraints: const BoxConstraints(maxWidth: 140),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(16)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text('ROOM', style: GoogleFonts.dmSans(fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: Colors.white60)),
                      FittedBox(fit: BoxFit.scaleDown, child: Text(room, style: _display(19, color: Colors.white, spacing: -0.2))),
                    ]),
                  ),
                ],
              ]),
              if (progress != null) ...[
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 4,
                    backgroundColor: Colors.white.withValues(alpha: 0.2),
                    valueColor: const AlwaysStoppedAnimation(Colors.white),
                  ),
                ),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}

/// It stays faint and to the right so the countdown on the left stays easy to read.
class HeroSkyPainter extends CustomPainter {
  final DateTime now;
  const HeroSkyPainter(this.now);

  static final _stars = List.generate(18, (i) {
    final r = math.Random(31 + i * 17);
    return Offset(r.nextDouble(), r.nextDouble());
  });

  @override
  void paint(Canvas canvas, Size size) {
    final secOfDay = now.hour * 3600 + now.minute * 60 + now.second;
    final h = secOfDay / 3600.0;
    final isDay = h >= 6 && h < 18;
    final p = (isDay ? h - 6 : (h >= 18 ? h - 18 : h + 6)) / 12.0; // 0..1 across the sky
    final left = size.width * 0.58, right = size.width * 0.93;
    final arc = math.sin(math.pi * p).clamp(0.0, 1.0);
    final center = Offset(left + (right - left) * p, size.height * (0.40 - 0.28 * arc));

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(size.width * 0.42, 0, size.width * 0.58, size.height));

    // clouds drifting right, very slowly
    for (var i = 0; i < 3; i++) {
      final fx = ((i / 3.0 + secOfDay / 1500.0) % 1.3) - 0.15;
      final cx = size.width * (0.35 + fx * 0.8);
      final cy = size.height * [0.2, 0.34, 0.1][i];
      // fade in from the left edge of the sky and out at the right, so clouds never get cut off
      final edge = (((cx / size.width) - 0.5) / 0.14).clamp(0.0, 1.0) * ((1.0 - cx / size.width) / 0.1).clamp(0.0, 1.0);
      final cloud = Paint()..color = Colors.white.withValues(alpha: 0.11 * edge);
      canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy), width: 46, height: 13), cloud);
      canvas.drawOval(Rect.fromCenter(center: Offset(cx - 12, cy - 6), width: 26, height: 14), cloud);
      canvas.drawOval(Rect.fromCenter(center: Offset(cx + 10, cy - 4), width: 22, height: 12), cloud);
    }

    if (isDay) {
      final glow = 0.16 + 0.22 * arc;
      canvas.drawCircle(center, 30, Paint()..color = const Color(0xFFCBB686).withValues(alpha: glow)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
      canvas.drawCircle(center, 11.5, Paint()..color = const Color(0xFFCBB986).withValues(alpha: 0.5 + 0.4 * arc));
    } else {
      // stars twinkle; they fade in a little after sunset and out before sunrise
      final dark = arc.clamp(0.25, 1.0);
      for (var i = 0; i < _stars.length; i++) {
        final tw = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(now.second * 0.9 + now.minute * 0.3 + i * 1.7));
        final pos = Offset(left - 28 + (right - left + 40) * _stars[i].dx, size.height * (0.05 + 0.42 * _stars[i].dy));
        canvas.drawCircle(pos, i % 4 == 0 ? 1.7 : 1.1, Paint()..color = Colors.white.withValues(alpha: 0.65 * tw * dark));
      }
      final moon = Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: center, radius: 12)),
        Path()..addOval(Rect.fromCircle(center: center + const Offset(6, -3.5), radius: 10.5)),
      );
      canvas.drawCircle(center, 26, Paint()..color = const Color(0xFFE6E9FF).withValues(alpha: 0.12 + 0.12 * arc)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
      canvas.drawPath(moon, Paint()..color = const Color(0xFFF1F3FF).withValues(alpha: 0.55 + 0.4 * arc));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(HeroSkyPainter old) => old.now.second != now.second || old.now.minute != now.minute;
}

// ---------------------------------------------------------------------------

class _DayStrip extends StatelessWidget {
  final List<ClassOccurrence> classes;
  final DateTime now;
  final Color Function(String) colorOf;
  const _DayStrip({required this.classes, required this.now, required this.colorOf});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final timed = classes.where((c) => c.start != null && c.end != null).toList();
    if (timed.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('YOUR DAY', style: GoogleFonts.dmSans(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: p.inkMuted)),
        const SizedBox(height: 10),
        SizedBox(
          height: 46,
          child: CustomPaint(
            size: const Size(double.infinity, 46),
            painter: _StripPainter(timed, now, colorOf, p.soft, p.ink),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(DateFormat('h:mm a').format(timed.first.start!), style: GoogleFonts.dmSans(fontSize: 11, color: p.inkMuted)),
            Text(DateFormat('h:mm a').format(timed.last.end!), style: GoogleFonts.dmSans(fontSize: 11, color: p.inkMuted)),
          ],
        ),
      ],
    );
  }
}

class _StripPainter extends CustomPainter {
  final List<ClassOccurrence> classes;
  final DateTime now;
  final Color Function(String) colorOf;
  final Color track;
  final Color ink;
  _StripPainter(this.classes, this.now, this.colorOf, this.track, this.ink);

  @override
  void paint(Canvas canvas, Size size) {
    final start = classes.first.start!.subtract(const Duration(minutes: 15));
    final end = classes.last.end!.add(const Duration(minutes: 15));
    final span = end.difference(start).inSeconds.toDouble();
    double x(DateTime t) => (t.difference(start).inSeconds / span).clamp(0.0, 1.0) * size.width;
    final trackRect = RRect.fromRectAndRadius(Rect.fromLTWH(0, 12, size.width, 22), const Radius.circular(11));
    canvas.drawRRect(trackRect, Paint()..color = track);
    for (final c in classes) {
      final r = RRect.fromRectAndRadius(
        Rect.fromLTRB(x(c.start!) + 1, 12, x(c.end!) - 1, 34),
        const Radius.circular(11),
      );
      final done = c.phaseAt(now) == ClassPhase.completed;
      canvas.drawRRect(r, Paint()..color = colorOf(c.courseCode).withValues(alpha: done ? 0.38 : 1));
    }
    final nx = x(now);
    if (now.isAfter(start) && now.isBefore(end)) {
      canvas.drawLine(Offset(nx, 4), Offset(nx, 42), Paint()..color = ink..strokeWidth = 2.4..strokeCap = StrokeCap.round);
      canvas.drawCircle(Offset(nx, 5), 4.2, Paint()..color = ink);
    }
  }

  @override
  bool shouldRepaint(_StripPainter old) => old.now.minute != now.minute || old.now.second ~/ 5 != now.second ~/ 5;
}

// ---------------------------------------------------------------------------

class _SkipCard extends StatelessWidget {
  final ClassOccurrence cls;
  final SkipVerdict verdict;
  final bool isNext;
  final VoidCallback onTap;
  const _SkipCard({required this.cls, required this.verdict, required this.isNext, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final v = verdict;
    final Color tone;
    final String headline;
    final String detail;
    if (!v.known) {
      tone = p.inkMuted;
      headline = 'No attendance data yet';
      detail = 'Open the attendance tab once to sync.';
    } else if (v.safeToSkipNext) {
      tone = p.green;
      headline = 'Safe to skip';
      detail = 'You can miss ${v.count} more and stay above 75%.';
    } else if (v.safe) {
      tone = p.orange;
      headline = 'Right on the edge';
      detail = 'Skip it and you drop under 75%. Better go.';
    } else {
      tone = p.red;
      headline = 'Do not skip';
      detail = 'Attend the next ${v.count} to climb back to 75%.';
    }
    return NexusSpringPress(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: tone.withValues(alpha: 0.5), width: 1.4),
        ),
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(color: tone.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(18)),
              alignment: Alignment.center,
              child: Text(v.known ? '${v.percent.round()}%' : '?', style: _display(18, color: tone)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${isNext ? 'NEXT' : 'NOW'}  ·  ${cls.courseName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.dmSans(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.9, color: p.inkMuted)),
                  const SizedBox(height: 3),
                  Text(headline, style: _display(20, color: tone, spacing: -0.3)),
                  const SizedBox(height: 2),
                  Text(detail, style: GoogleFonts.dmSans(fontSize: 12.5, color: p.inkSoft, height: 1.3)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

/// Only the subjects that need something, in words.
class _Warnings extends StatelessWidget {
  final List<AttendanceWarning> items;
  final VoidCallback onTap;
  const _Warnings({required this.items, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return NexusSpringPress(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.orange.withValues(alpha: 0.5))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Attendance below 75%', style: _display(15, color: p.ink, weight: FontWeight.w700, spacing: -0.1)),
          const SizedBox(height: 10),
          for (final w in items.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Row(children: [
                SizedBox(width: 42, child: Text('${w.percent}%', style: GoogleFonts.dmSans(fontSize: 13, fontWeight: FontWeight.w800, color: p.orange))),
                Expanded(child: Text(w.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontSize: 13, fontWeight: FontWeight.w700, color: p.ink))),
                const SizedBox(width: 8),
                Text('attend next ${w.mustAttend}', style: GoogleFonts.dmSans(fontSize: 12, color: p.inkMuted)),
              ]),
            ),
          if (items.length > 3)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Text('and ${items.length - 3} more', style: GoogleFonts.dmSans(fontSize: 12, color: p.inkMuted)),
            ),
        ]),
      ),
    );
  }
}

class _Rings extends StatefulWidget {
  final List<dynamic> attendance;
  final VoidCallback onTap;
  const _Rings({required this.attendance, required this.onTap});

  @override
  State<_Rings> createState() => _RingsState();
}

class _RingsState extends State<_Rings> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    // pct is null for a subject VTOP lists but has not counted any class for yet
    final rows = <({String code, String name, double? pct})>[];
    for (final r in widget.attendance) {
      if (r is! Map) continue;
      final a = int.tryParse(r['attended_classes']?.toString() ?? '') ?? 0;
      final t = int.tryParse(r['total_classes']?.toString() ?? '') ?? 0;
      rows.add((code: (r['course_code'] ?? '').toString(), name: (r['course_name'] ?? r['course_title'] ?? '').toString(), pct: t > 0 ? a * 100 / t : null));
    }
    rows.sort((a, b) => (a.pct ?? 1000.0).compareTo(b.pct ?? 1000.0));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Text('EVERY SUBJECT', style: GoogleFonts.dmSans(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: p.inkMuted)),
              const Spacer(),
              AnimatedRotation(turns: _open ? 0.5 : 0, duration: const Duration(milliseconds: 280), child: Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: p.inkMuted)),
            ]),
          ),
        ),
        if (!_open)
          const SizedBox.shrink()
        else if (rows.isEmpty)
          NexusSpringPress(
            onTap: widget.onTap,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(24), border: Border.all(color: p.line)),
              child: Row(children: [
                Icon(Icons.pie_chart_outline_rounded, color: p.inkMuted),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Attendance has not loaded yet. Pull down to refresh, or tap to open Attendance.',
                      style: GoogleFonts.dmSans(fontSize: 13, color: p.inkMuted, height: 1.35)),
                ),
              ]),
            ),
          )
        else
        SizedBox(
          height: 118,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: rows.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final r = rows[i];
              final known = r.pct != null;
              final pct = r.pct ?? 0.0;
              final tone = !known ? p.inkMuted : (pct >= 85 ? p.green : pct >= 75 ? p.orange : p.red);
              return NexusSpringPress(
                onTap: widget.onTap,
                child: Container(
                  width: 92,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(24), border: Border.all(color: p.line)),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 58,
                        height: 58,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: (pct / 100).clamp(0, 1)),
                          duration: Duration(milliseconds: 900 + i * 80),
                          curve: Curves.easeOutCubic,
                          builder: (_, v, _) => Stack(
                            alignment: Alignment.center,
                            children: [
                              SizedBox.expand(
                                child: CircularProgressIndicator(
                                  value: v,
                                  strokeWidth: 6,
                                  strokeCap: StrokeCap.round,
                                  backgroundColor: tone.withValues(alpha: 0.16),
                                  valueColor: AlwaysStoppedAnimation(tone),
                                ),
                              ),
                              Text(known ? '${(v * 100).round()}' : '–', style: _display(17, color: known ? p.ink : p.inkMuted)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(r.code, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontSize: 11, fontWeight: FontWeight.w700, color: p.inkSoft)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------

class _Tile {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _Tile(this.label, this.icon, this.color, this.onTap);
}

class _Jump extends StatefulWidget {
  final List<_Tile> items;
  const _Jump({required this.items});

  @override
  State<_Jump> createState() => _JumpState();
}

class _JumpState extends State<_Jump> {
  static const _twoRows = 6;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('JUMP TO', style: GoogleFonts.dmSans(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: p.inkMuted)),
        const SizedBox(height: 10),
        AnimatedSize(
          duration: const Duration(milliseconds: 340),
          curve: Curves.easeInOutCubic,
          alignment: Alignment.topCenter,
          child: Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final t in _all ? widget.items : widget.items.take(_twoRows))
              Builder(builder: (tile) => NexusSpringPress(
                onTap: () {
                  growFrom(tile);
                  t.onTap();
                },
                child: Container(
                  width: (MediaQuery.sizeOf(context).width - 40 - 20) / 3,
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
                  decoration: BoxDecoration(
                    color: p.surface,
                    border: Border.all(color: p.line),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(t.icon, size: 24, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(height: 14),
                      Text(t.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: _display(13.5, color: p.ink, weight: FontWeight.w700, spacing: -0.1)),
                    ],
                  ),
                ),
              )),
          ],
        )),
        if (widget.items.length > _twoRows)
          Center(
            child: TextButton.icon(
              onPressed: () => setState(() => _all = !_all),
              icon: AnimatedRotation(
                turns: _all ? 0.5 : 0,
                duration: const Duration(milliseconds: 340),
                child: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
              ),
              label: Text(_all ? 'Show less' : '${widget.items.length - _twoRows} more'),
            ),
          ),
      ],
    );
  }
}
