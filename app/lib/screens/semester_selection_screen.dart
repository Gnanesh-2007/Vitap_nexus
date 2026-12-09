import 'package:flutter/material.dart';
import '../widgets/motion/nexus_motion.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../providers/auth_provider.dart';
import '../providers/vtop_providers.dart';
import '../screens/main_nav_screen.dart';
import '../theme/app_theme.dart';
import '../utils/semester_info.dart';
import '../widgets/auth/auth_kit.dart';
import '../widgets/nexus_logo_anim.dart';
import '../widgets/sheet_kit.dart';

/// Shown right after signing in: pick the semester to open, grouped by academic year.
class SemesterSelectionScreen extends ConsumerStatefulWidget {
  final String registrationNumber;
  final String password;
  final List<Map<String, String>> initialSemesters;

  const SemesterSelectionScreen({
    super.key,
    required this.registrationNumber,
    required this.password,
    this.initialSemesters = const [],
  });

  @override
  ConsumerState<SemesterSelectionScreen> createState() => _SemesterSelectionScreenState();
}

class _SemesterSelectionScreenState extends ConsumerState<SemesterSelectionScreen> {
  String? _selectedId;
  bool _submitting = false;

  List<Map<String, dynamic>> _semesters() {
    final fromState = ref.read(authProvider).availableSemesters;
    if (fromState.isNotEmpty) return fromState;
    return [for (final s in widget.initialSemesters) Map<String, dynamic>.from(s)];
  }

  @override
  void initState() {
    super.initState();
    final list = _semesters();
    if (list.isNotEmpty) _selectedId = '${list.first['id']}'; // VTOP lists the newest first
  }

  Future<void> _enter(SemesterInfo chosen) async {
    if (_submitting) return;
    setState(() => _submitting = true);
    HapticFeedback.mediumImpact();
    try {
      await ref.read(authProvider.notifier).selectSemesterAndEnter(
            username: widget.registrationNumber,
            password: widget.password,
            semesterId: chosen.id,
            semesterName: chosen.name,
          );
      resetAllVtopProviders(ref);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const MainNavScreen()), (route) => false);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      nexusToast(context, 'Could not save that semester. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final auth = ref.watch(authProvider);
    final list = auth.availableSemesters.isNotEmpty ? auth.availableSemesters : _semesters();
    final groups = groupSemesters(list, regNo: widget.registrationNumber);
    final latestId = list.isEmpty ? null : '${list.first['id']}';
    final all = groups.expand((g) => g.semesters).toList();
    SemesterInfo? chosen;
    for (final s in all) {
      if (s.id == _selectedId) chosen = s;
    }

    var index = 0; // for the staggered entrance

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: p.paper,
        body: AuthBackdrop(
          child: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
                    children: [
                      Row(
                        children: [
                          const NexusLogoAnimated(size: 52),
                          const SizedBox(width: 14),
                          if (widget.registrationNumber.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(14)),
                              child: Text(widget.registrationNumber.toUpperCase(), style: GoogleFonts.dmSans(fontSize: 12.5, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: p.inkSoft)),
                            ),
                        ],
                      ).animate().fadeIn(duration: 400.ms),
                      const SizedBox(height: 26),
                      Text('Which semester?', style: GoogleFonts.bricolageGrotesque(fontSize: 40, fontWeight: FontWeight.w800, height: 1.02, letterSpacing: -1.2, color: p.ink))
                          .animate()
                          .fadeIn(delay: 120.ms, duration: 450.ms)
                          .slideY(begin: 0.15, end: 0, delay: 120.ms, duration: 500.ms, curve: Curves.easeOutCubic),
                      const SizedBox(height: 8),
                      Text(
                        'Pick the one to open. You can switch any time from Settings.',
                        style: GoogleFonts.dmSans(fontSize: 14.5, height: 1.4, color: p.inkSoft),
                      ).animate().fadeIn(delay: 220.ms, duration: 450.ms),
                      const SizedBox(height: 26),
                      if (groups.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 40),
                          child: Text('No semesters were found for this account.', style: GoogleFonts.dmSans(color: p.inkMuted)),
                        ),
                      for (final g in groups) ...[
                        _YearHeader(group: g).animate().fadeIn(delay: (300 + 70 * index).ms, duration: 380.ms),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            for (final s in g.semesters)
                              Builder(builder: (_) {
                                final i = index++;
                                return _SemesterCard(
                                  info: s,
                                  selected: s.id == _selectedId,
                                  latest: s.id == latestId,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setState(() => _selectedId = s.id);
                                  },
                                )
                                    .animate()
                                    .fadeIn(delay: (340 + 70 * i).ms, duration: 380.ms)
                                    .scale(begin: const Offset(0.9, 0.9), end: const Offset(1, 1), delay: (340 + 70 * i).ms, duration: 480.ms, curve: Curves.easeOutBack);
                              }),
                          ],
                        ),
                        const SizedBox(height: 26),
                      ],
                    ],
                  ),
                ),
                // the button stays put while the list scrolls
                Container(
                  padding: const EdgeInsets.fromLTRB(22, 12, 22, 18),
                  decoration: BoxDecoration(
                    color: p.paper.withValues(alpha: 0.92),
                    border: Border(top: BorderSide(color: p.line)),
                  ),
                  child: _EnterButton(
                    label: chosen == null ? 'Pick a semester' : 'Open ${chosen.shortName}${chosen.yearLabel == null ? '' : '  ·  ${chosen.yearLabel}'}',
                    busy: _submitting,
                    enabled: chosen != null,
                    onTap: chosen == null ? null : () => _enter(chosen!),
                  ),
                ).animate().fadeIn(delay: 500.ms, duration: 400.ms).slideY(begin: 0.4, end: 0, delay: 500.ms, duration: 450.ms, curve: Curves.easeOutCubic),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _YearHeader extends StatelessWidget {
  final YearGroup group;
  const _YearHeader({required this.group});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Row(
      children: [
        Text(group.label, style: GoogleFonts.bricolageGrotesque(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: p.ink)),
        if (group.studyYear != null) ...[
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: p.blue.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
            child: Text('Year ${group.studyYear}', style: GoogleFonts.dmSans(fontSize: 12, fontWeight: FontWeight.w800, color: p.isDark ? Colors.white : p.blue)),
          ),
        ],
        const SizedBox(width: 12),
        Expanded(child: Divider(color: p.line, thickness: 1)),
      ],
    );
  }
}

({IconData icon, Color color}) _look(SemesterKind k) => switch (k) {
      SemesterKind.fall => (icon: Icons.eco_rounded, color: const Color(0xFFB77F58)),
      SemesterKind.winter => (icon: Icons.ac_unit_rounded, color: const Color(0xFF6FA8C1)),
      SemesterKind.summer => (icon: Icons.wb_sunny_rounded, color: const Color(0xFFBCA363)),
      SemesterKind.inter => (icon: Icons.bolt_rounded, color: const Color(0xFF9786CB)),
      SemesterKind.other => (icon: Icons.event_rounded, color: const Color(0xFF94A3B8)),
    };

class _SemesterCard extends StatelessWidget {
  final SemesterInfo info;
  final bool selected;
  final bool latest;
  final VoidCallback onTap;
  const _SemesterCard({required this.info, required this.selected, required this.latest, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final look = _look(info.kind);
    final width = (MediaQuery.sizeOf(context).width - 44 - 12) / 2;
    final fg = selected ? Colors.white : p.ink;
    return NexusSpringPress(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        width: width,
        padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          color: selected ? null : p.surface,
          gradient: selected ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [look.color, Color.lerp(look.color, const Color(0xFF1B1238), 0.55)!]) : null,
          border: selected ? null : Border.all(color: p.line),
          boxShadow: selected ? [BoxShadow(color: look.color.withValues(alpha: 0.35), blurRadius: 18, offset: const Offset(0, 9))] : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: selected ? Colors.white.withValues(alpha: 0.2) : look.color.withValues(alpha: 0.16), shape: BoxShape.circle),
                  child: Icon(look.icon, size: 22, color: selected ? Colors.white : look.color),
                ),
                const Spacer(),
                AnimatedScale(
                  scale: selected ? 1 : 0,
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutBack,
                  child: const Icon(Icons.check_circle_rounded, color: Colors.white, size: 24),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(info.shortName, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.bricolageGrotesque(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: fg)),
            const SizedBox(height: 2),
            Text(
              latest ? 'Latest' : (info.yearLabel ?? info.name),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.dmSans(fontSize: 12.5, fontWeight: latest ? FontWeight.w800 : FontWeight.w600, color: selected ? Colors.white.withValues(alpha: 0.85) : (latest ? look.color : p.inkMuted)),
            ),
          ],
        ),
      ),
    );
  }
}

class _EnterButton extends StatelessWidget {
  final String label;
  final bool busy;
  final bool enabled;
  final VoidCallback? onTap;
  const _EnterButton({required this.label, required this.busy, required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hsl = HSLColor.fromColor(cs.primary);
    final base = hsl.withLightness(hsl.lightness.clamp(0.0, 0.42)).withSaturation(hsl.saturation.clamp(0.5, 1.0)).toColor();
    return GestureDetector(
      onTap: busy ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        height: 60,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          gradient: enabled ? LinearGradient(colors: [base, Color.lerp(base, const Color(0xFFCA829C), 0.5)!]) : null,
          color: enabled ? null : cs.surfaceContainerHigh,
          boxShadow: enabled ? [BoxShadow(color: base.withValues(alpha: 0.4), blurRadius: 18, offset: const Offset(0, 8))] : null,
        ),
        child: busy
            ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white))
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.bricolageGrotesque(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: enabled ? Colors.white : cs.onSurfaceVariant))),
                  if (enabled) ...[
                    const SizedBox(width: 10),
                    const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 22),
                  ],
                ],
              ),
      ),
    );
  }
}
