import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';

/// A full-screen countdown for one study block. It returns the minutes actually studied
/// (rounded down) when the person finishes or stops early.
class FocusTimerScreen extends StatefulWidget {
  final String subject;
  final String? topic;
  final int minutes;
  const FocusTimerScreen({super.key, required this.subject, this.topic, required this.minutes});

  @override
  State<FocusTimerScreen> createState() => _FocusTimerScreenState();
}

class _FocusTimerScreenState extends State<FocusTimerScreen> with WidgetsBindingObserver {
  late final DateTime _end = DateTime.now().add(Duration(minutes: widget.minutes));
  late final DateTime _start = DateTime.now();
  Timer? _tick;
  Duration _left = Duration.zero;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _left = _end.difference(DateTime.now());
    // time comes from the clock, not from counting ticks, so it stays right if the app is paused
    _tick = Timer.periodic(const Duration(milliseconds: 500), (_) => _update());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _update();
  }

  void _update() {
    if (!mounted || _finished) return;
    final left = _end.difference(DateTime.now());
    if (left <= Duration.zero) {
      _finished = true;
      _tick?.cancel();
      HapticFeedback.heavyImpact();
      setState(() => _left = Duration.zero);
      return;
    }
    if (left.inSeconds != _left.inSeconds) setState(() => _left = left);
  }

  int get _studied => math.min(widget.minutes, DateTime.now().difference(_start).inMinutes);

  void _close() => Navigator.of(context).pop(_finished ? widget.minutes : _studied);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final accent = Theme.of(context).colorScheme.primary;
    final total = widget.minutes * 60;
    final progress = _finished ? 1.0 : 1 - (_left.inSeconds / total).clamp(0.0, 1.0);
    final mm = _left.inMinutes.toString().padLeft(2, '0');
    final ss = (_left.inSeconds % 60).toString().padLeft(2, '0');

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: p.paper,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Spacer(),
                Text(widget.subject, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: GoogleFonts.bricolageGrotesque(fontSize: 26, fontWeight: FontWeight.w800, color: p.ink, letterSpacing: -0.6)),
                if (widget.topic != null) ...[
                  const SizedBox(height: 6),
                  Text(widget.topic!, textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontSize: 14, fontWeight: FontWeight.w600, color: p.inkMuted)),
                ],
                const SizedBox(height: 36),
                SizedBox(
                  width: 260,
                  height: 260,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: progress),
                    duration: const Duration(milliseconds: 600),
                    builder: (_, v, _) => CustomPaint(
                      painter: _RingPainter(v, accent, p.line),
                      child: Center(
                        child: _finished
                            ? Column(mainAxisSize: MainAxisSize.min, children: [
                                Icon(Icons.local_fire_department_rounded, size: 54, color: accent),
                                Text('Done', style: GoogleFonts.bricolageGrotesque(fontSize: 34, fontWeight: FontWeight.w800, color: p.ink)),
                              ])
                            : Text('$mm:$ss', style: GoogleFonts.bricolageGrotesque(fontSize: 58, fontWeight: FontWeight.w800, color: p.ink, letterSpacing: -2)),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton(
                    onPressed: _close,
                    child: Text(_finished ? 'Log ${widget.minutes} minutes' : 'Stop and keep $_studied min', style: GoogleFonts.dmSans(fontWeight: FontWeight.w800, fontSize: 15)),
                  ),
                ),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color track;
  const _RingPainter(this.progress, this.color, this.track);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 12;
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, r, base..color = track);
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, 2 * math.pi * progress, false, base..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress || old.color != color;
}
