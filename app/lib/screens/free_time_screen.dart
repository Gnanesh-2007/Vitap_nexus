import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../social/free_time.dart';
import '../social/social_backend.dart';
import '../social/social_session.dart';
import '../social/social_widgets.dart';
import '../theme/app_theme.dart';
import '../widgets/sheet_kit.dart';

/// When you and one friend are both free. Each person chooses whether to share their class
/// hours (only the hours, never subjects or rooms), and the gaps are worked out on the phone.
class FreeTimeScreen extends StatefulWidget {
  final SocialSession session;
  final SocialProfile friend;
  const FreeTimeScreen({super.key, required this.session, required this.friend});

  @override
  State<FreeTimeScreen> createState() => _FreeTimeScreenState();
}

class _FreeTimeScreenState extends State<FreeTimeScreen> {
  static const _names = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

  BusyWeek _mine = BusyWeek.empty;
  FriendSchedule? _theirs;
  bool _sharing = false;
  bool _loading = true;
  bool _busy = false;
  late int _day = DateTime.now().weekday % 7;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final mine = await BusyWeek.mine();
    final sharing = (await widget.session.sharingWith()).contains(widget.friend.username);
    FriendSchedule? theirs;
    try {
      theirs = await widget.session.friendSchedule(widget.friend);
    } catch (_) {
      // offline: show what we can
    }
    if (!mounted) return;
    setState(() {
      _mine = mine;
      _sharing = sharing;
      _theirs = theirs;
      _loading = false;
    });
  }

  Future<void> _toggle(bool on) async {
    if (_busy) return;
    if (on && _mine.isEmpty) {
      nexusToast(context, 'Open the Timetable once so the app knows your classes, then try again.');
      return;
    }
    setState(() => _busy = true);
    try {
      if (on) {
        await widget.session.startSharing(widget.friend, _mine);
      } else {
        await widget.session.stopSharing(widget.friend);
      }
      if (mounted) setState(() => _sharing = on);
    } on SocialException catch (e) {
      if (mounted) nexusToast(context, e.message, error: true);
    } catch (_) {
      if (mounted) nexusToast(context, 'Something went wrong. Please try again.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 2) return 'just now';
    if (d.inHours < 1) return '${d.inMinutes} minutes ago';
    if (d.inDays < 1) return '${d.inHours} hours ago';
    return '${d.inDays} days ago';
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final accent = Theme.of(context).colorScheme.primary;
    final f = widget.friend.username;
    return Scaffold(
      backgroundColor: p.paper,
      appBar: AppBar(
        backgroundColor: p.paper,
        surfaceTintColor: Colors.transparent,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Free time', style: GoogleFonts.bricolageGrotesque(fontSize: 19, fontWeight: FontWeight.w800, color: p.ink)),
          Text('with @$f', style: GoogleFonts.dmSans(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.inkMuted)),
        ]),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
              FadeSlideIn(child: _statusCard(p, f)),
              const SizedBox(height: 12),
              _shareCard(p, f, accent),
              const SizedBox(height: 18),
              Text('Free together', style: GoogleFonts.bricolageGrotesque(fontSize: 19, fontWeight: FontWeight.w800, color: p.ink)),
              const SizedBox(height: 10),
              _dayChips(p, accent),
              const SizedBox(height: 12),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                transitionBuilder: (child, anim) => FadeTransition(opacity: anim, child: child),
                layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
                child: Column(key: ValueKey(_day), crossAxisAlignment: CrossAxisAlignment.stretch, children: _slots(p, f)),
              ),
            ]),
    );
  }

  Widget _card(AppPalette p, Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: p.line)),
        child: child,
      );

  Widget _statusCard(AppPalette p, String f) {
    final theirs = _theirs;
    if (theirs == null) {
      return _card(
        p,
        Row(children: [
          Icon(Icons.visibility_off_outlined, color: p.inkMuted),
          const SizedBox(width: 12),
          Expanded(
            child: Text('@$f has not shared their class hours with you yet. Once they switch it on, you will see here when they are free.',
                style: GoogleFonts.dmSans(fontSize: 13.5, color: p.inkMuted, height: 1.35)),
          ),
        ]),
      );
    }
    final s = theirs.week.statusAt(DateTime.now());
    final color = s.free ? p.green : p.orange;
    return _card(
      p,
      Row(children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('@$f', style: GoogleFonts.dmSans(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.inkMuted)),
            Text(s.label, style: GoogleFonts.bricolageGrotesque(fontSize: 21, fontWeight: FontWeight.w800, color: p.ink, letterSpacing: -0.3)),
            Text('Updated ${_ago(theirs.updatedAt)}', style: GoogleFonts.dmSans(fontSize: 11.5, color: p.inkMuted)),
          ]),
        ),
      ]),
    );
  }

  Widget _shareCard(AppPalette p, String f, Color accent) => _card(
        p,
        Row(children: [
          Icon(Icons.lock_outline_rounded, color: p.green),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Share my class hours with @$f', style: GoogleFonts.dmSans(fontSize: 14.5, fontWeight: FontWeight.w800, color: p.ink)),
              const SizedBox(height: 3),
              Text('Only the hours you are busy, never subjects or rooms. They are encrypted on your phone, so even the server cannot read them. Switch off any time.',
                  style: GoogleFonts.dmSans(fontSize: 12, color: p.inkMuted, height: 1.35)),
            ]),
          ),
          Switch(value: _sharing, activeThumbColor: accent, onChanged: _busy ? null : _toggle),
        ]),
      );

  Widget _dayChips(AppPalette p, Color accent) {
    final today = DateTime.now().weekday % 7;
    // Monday first, the way a college week reads
    const order = [1, 2, 3, 4, 5, 6, 0];
    return SizedBox(
      height: 40,
      child: ListView(scrollDirection: Axis.horizontal, children: [
        for (final d in order)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(d == today ? 'Today' : _names[d].substring(0, 3)),
              selected: _day == d,
              showCheckmark: false,
              selectedColor: accent,
              labelStyle: GoogleFonts.dmSans(fontWeight: FontWeight.w800, color: _day == d ? Colors.white : p.ink),
              onSelected: (_) => setState(() => _day = d),
            ),
          ),
      ]),
    );
  }

  List<Widget> _slots(AppPalette p, String f) {
    final theirs = _theirs;
    Widget note(String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(text, textAlign: TextAlign.center, style: GoogleFonts.dmSans(color: p.inkMuted, height: 1.4)),
        );
    if (theirs == null) return [note('This fills in when @$f shares their class hours.')];
    if (_mine.isEmpty) return [note('Open the Timetable tab once so the app knows your classes, then come back.')];

    final now = DateTime.now();
    final isToday = _day == now.weekday % 7;
    final from = isToday ? math.max(480, ((now.hour * 60 + now.minute) ~/ 5 + 1) * 5) : 480;
    final slots = BusyWeek.together(_mine, theirs.week, _day, from: from);
    if (slots.isEmpty) {
      return [note(isToday ? 'No shared gap left today.' : 'No shared gap on ${_names[_day]}. You are never both free for 30 minutes or more.')];
    }
    return [
      for (final (i, s) in slots.indexed)
        FadeSlideIn(
         delay: Duration(milliseconds: 45 * (i > 6 ? 6 : i)),
         child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.line)),
          child: Row(children: [
            Container(width: 4, height: 38, decoration: BoxDecoration(color: p.green, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${fmtMinutes(s.$1)} – ${fmtMinutes(s.$2)}', style: GoogleFonts.dmSans(fontSize: 15, fontWeight: FontWeight.w800, color: p.ink)),
                Text('${fmtLength(s.$2 - s.$1)} together', style: GoogleFonts.dmSans(fontSize: 12, color: p.inkMuted)),
              ]),
            ),
          ]),
         ),
        ),
    ];
  }
}
