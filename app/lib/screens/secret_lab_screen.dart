import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/nebula_background.dart';

/// The hidden room. It only opens after the secret gesture, and it shows what the app is doing
/// right now plus the dials for the living background.
class SecretLabScreen extends StatefulWidget {
  const SecretLabScreen({super.key});

  @override
  State<SecretLabScreen> createState() => _SecretLabScreenState();
}

class _SecretLabScreenState extends State<SecretLabScreen> {
  double _fps = 0;
  double _worstMs = 0;
  int _rssMb = 0;
  late final TimingsCallback _cb;

  @override
  void initState() {
    super.initState();
    _cb = (timings) {
      if (!mounted || timings.isEmpty) return;
      var total = 0.0, worst = 0.0;
      for (final t in timings) {
        final ms = t.totalSpan.inMicroseconds / 1000;
        total += ms;
        if (ms > worst) worst = ms;
      }
      final avg = total / timings.length;
      setState(() {
        _fps = avg <= 0 ? 0 : (1000 / avg).clamp(0, 120);
        _worstMs = worst;
        _rssMb = ProcessInfo.currentRss ~/ (1024 * 1024);
      });
    };
    SchedulerBinding.instance.addTimingsCallback(_cb);
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_cb);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final accent = Theme.of(context).colorScheme.primary;
    TextStyle label() => GoogleFonts.dmSans(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: p.inkMuted);
    Widget stat(String name, String value) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(24), border: Border.all(color: p.line)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name.toUpperCase(), style: label()),
              const SizedBox(height: 6),
              Text(value, style: GoogleFonts.bricolageGrotesque(fontSize: 26, fontWeight: FontWeight.w800, color: p.ink)),
            ]),
          ),
        );

    return Scaffold(
      backgroundColor: p.paper,
      body: Stack(children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 260,
          child: ValueListenableBuilder<double>(
            valueListenable: StorageService.nebulaEnergy,
            builder: (_, e, _) => NebulaBackground(c1: accent, c2: Color.lerp(accent, const Color(0xFF14102E), 0.7)!, c3: Color.lerp(accent, Colors.white, 0.35)!, energy: e),
          ),
        ),
        SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              Row(children: [
                IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.arrow_back_rounded, color: Colors.white)),
              ]),
              const SizedBox(height: 70),
              Text('The Lab', style: GoogleFonts.bricolageGrotesque(fontSize: 40, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -1)),
              const SizedBox(height: 4),
              Text('You found it. Nobody told you where it was.', style: GoogleFonts.dmSans(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.85))),
              const SizedBox(height: 70),
              Text('LIVE', style: label()),
              const SizedBox(height: 10),
              Row(children: [stat('Frames', '${_fps.round()} /s'), const SizedBox(width: 12), stat('Slowest', '${_worstMs.toStringAsFixed(1)} ms')]),
              const SizedBox(height: 12),
              Row(children: [
                stat('Memory', '$_rssMb MB'),
                const SizedBox(width: 12),
                stat('Background', StorageService.calmMode.value ? 'Calm' : 'Live'),
              ]),
              const SizedBox(height: 28),
              Text('DIALS', style: label()),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(28), border: Border.all(color: p.line)),
                child: Column(children: [
                  Row(children: [
                    Text('Nebula energy', style: GoogleFonts.dmSans(fontSize: 15, fontWeight: FontWeight.w700, color: p.ink)),
                    const Spacer(),
                    ValueListenableBuilder<double>(
                      valueListenable: StorageService.nebulaEnergy,
                      builder: (_, e, _) => Text('${(e * 100).round()}%', style: GoogleFonts.dmSans(fontWeight: FontWeight.w800, color: accent)),
                    ),
                  ]),
                  ValueListenableBuilder<double>(
                    valueListenable: StorageService.nebulaEnergy,
                    builder: (_, e, _) => Slider(value: e, onChanged: (v) => StorageService.setNebulaEnergy(v)),
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: StorageService.calmMode,
                    builder: (_, calm, _) => SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Calm mode', style: GoogleFonts.dmSans(fontSize: 15, fontWeight: FontWeight.w700, color: p.ink)),
                      subtitle: Text('Freezes the background to save battery', style: GoogleFonts.dmSans(fontSize: 12.5, color: p.inkMuted)),
                      value: calm,
                      onChanged: (v) => StorageService.setCalmMode(v),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 28),
              Center(
                child: TextButton(
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    StorageService.setSecretUnlocked(false);
                    Navigator.of(context).maybePop();
                  },
                  child: Text('Hide the secret again', style: GoogleFonts.dmSans(fontWeight: FontWeight.w700, color: p.inkMuted)),
                ),
              ),
            ],
          ),
        ),
      ]),
    );
  }
}
