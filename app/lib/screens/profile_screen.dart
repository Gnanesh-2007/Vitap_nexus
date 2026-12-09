import '../widgets/grow_route.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../widgets/motion/nexus_motion.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';

import '../providers/auth_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/vtop_providers.dart';
import '../services/biometric_service.dart';
import '../services/reminder_service.dart';
import '../services/storage_service.dart';
import '../services/widget_character.dart';
import '../theme/app_theme.dart';
import '../utils/semester_info.dart';
import '../utils/app_info.dart';
import '../widgets/id_card_flip.dart';
import '../widgets/nexus_app_bar.dart';
import '../widgets/reminders_sheet.dart';
import '../widgets/sheet_kit.dart';
import '../widgets/sync_tile.dart';
import '../widgets/tilt_card.dart';
import '../widgets/widget_character_sheet.dart';
import 'cgpa_calculator_screen.dart';
import 'app_pages.dart';
import 'credits_screen.dart';
import 'goal_screen.dart';
import 'exam_war_room_screen.dart';
import '../utils/secret_gesture.dart';
import 'login_screen.dart';
import 'attendance_planner_screen.dart';
import 'vtop_webview_screen.dart';

// ============================================================================
// SETTINGS: "the control room"
//
// A student pass at the top, a board of switches, the colour palette, a few tools,
// and a hold-to-confirm log out. Everything the old settings list did is still here.
// ============================================================================

TextStyle _display(double size, Color color, {FontWeight w = FontWeight.w800, double spacing = -0.4}) =>
    GoogleFonts.bricolageGrotesque(fontSize: size, fontWeight: w, color: color, letterSpacing: spacing, height: 1.08);

Color _deep(Color c, [double lightness = 0.42]) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withLightness(hsl.lightness.clamp(0.0, lightness)).withSaturation(hsl.saturation.clamp(0.5, 1.0)).toColor();
}

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _isPrivacyEnabled = false;
  bool _settingsOpen = false;
  bool _isSyncing = false;
  bool _biometricEnabled = false;
  String? _appLockPin;
  String? _customAvatarPath;
  List<Map<String, dynamic>> _localSemesters = [];
  bool _remindersOn = false;
  String _characterLabel = 'None';
  final List<Offset> _trail = [];
  final TapCounter _taps = TapCounter();
  List<NexusSeedTheme> get _themes =>
      [for (final t in NexusSeedTheme.values) if (t != NexusSeedTheme.hokage || StorageService.secretUnlocked.value) t];

  void _unlockSecret() {
    if (StorageService.secretUnlocked.value) return;
    HapticFeedback.heavyImpact();
    StorageService.setSecretUnlocked(true);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Something hidden just opened. Look in Settings, under Colours.')));
    setState(() {});
  }

  static const List<String> _avatarAssets = [
    'assets/images/pfp/man.png',
    'assets/images/pfp/man_1.png',
    'assets/images/pfp/woman.png',
    'assets/images/pfp/woman_1.png',
    'assets/images/pfp/astronaut.png',
    'assets/images/pfp/ninja.png',
    'assets/images/pfp/masked.png',
    'assets/images/pfp/cat.png',
    'assets/images/pfp/dog.png',
    'assets/images/pfp/panda.png',
    'assets/images/pfp/bear.png',
    'assets/images/pfp/duck.png',
    'assets/images/pfp/chicken.png',
    'assets/images/pfp/default.png',
  ];

  @override
  void initState() {
    super.initState();
    _isPrivacyEnabled = StorageService.isPrivacyModeEnabledSync();
    _biometricEnabled = StorageService.isBiometricEnabledSync();
    _appLockPin = StorageService.getAppLockPinSync();
    _customAvatarPath = StorageService.getCustomAvatarPathSync();
    _loadLocalSemesters();
    _loadExtras();
  }

  Future<void> _loadLocalSemesters() async {
    final sems = await StorageService.getAvailableSemesters();
    if (mounted && sems.isNotEmpty) setState(() => _localSemesters = sems);
  }

  /// Reads the two settings that live outside this screen, for the labels on their tiles.
  Future<void> _loadExtras() async {
    try {
      final on = await ReminderService.enabled();
      final mode = await WidgetCharacter.mode();
      final label = mode == WidgetCharacter.custom ? 'Your picture' : 'None';
      if (mounted) {
        setState(() {
          _remindersOn = on;
          _characterLabel = label;
        });
      }
    } catch (_) {}
  }

  void _togglePrivacyMode(bool val) {
    HapticFeedback.selectionClick();
    setState(() => _isPrivacyEnabled = val);
    StorageService.setPrivacyModeEnabled(val);
  }

  Future<void> _handleSync() async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);
    try {
      final auth = ref.read(authProvider);
      final user = auth.username ?? StorageService.currentUsername;
      if (user != null) await StorageService.removeCache('profile', username: user);
      ref.invalidate(profileProvider);
      ref.invalidate(allDataProvider);
      await Future.wait([
        ref.refresh(profileProvider.future),
        ref.read(dashboardProvider.notifier).syncAll(isUserInitiated: true),
      ]);
      if (mounted) nexusToast(context, 'Everything is up to date.');
    } catch (_) {
      if (mounted) nexusToast(context, 'Offline: showing what is saved.');
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  Future<void> _toggleBiometrics(bool enable) async {
    final available = await BiometricService.isBiometricAvailable();
    if (!available && enable) {
      if (!mounted) return;
      nexusToast(context, 'No fingerprint or face is set up on this phone. Use a PIN instead.');
      return;
    }
    if (available) {
      final verified = await BiometricService.authenticate(
        title: enable ? 'Turn on app lock' : 'Turn off app lock',
        subtitle: 'Verify with your fingerprint or face',
      );
      if (!verified || !mounted) return;
    }
    await StorageService.setBiometricEnabled(enable);
    if (!mounted) return;
    HapticFeedback.selectionClick();
    setState(() => _biometricEnabled = enable);
    nexusToast(context, enable ? 'App lock is on.' : 'App lock is off.');
  }

  Future<void> _showAppPinDialog() async {
    await showNexusSheet<void>(
      context,
      (ctx) => _PinSheet(
        current: _appLockPin,
        onChanged: (pin) async {
          await StorageService.setAppLockPin(pin);
          if (mounted) setState(() => _appLockPin = pin);
        },
      ),
    );
  }

  Future<void> _logout() async {
    await ref.read(authProvider.notifier).logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (route) => false);
  }

  void _showAvatarPickerSheet(String? base64Pfp) {
    final cs = Theme.of(context).colorScheme;
    showNexusSheet<void>(
      context,
      (sheetCtx) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Pick your face', style: _display(26, cs.onSurface, spacing: -0.6)),
          const SizedBox(height: 4),
          Text('Shown on the Today screen and your pass.', style: GoogleFonts.dmSans(fontSize: 13, color: cs.onSurfaceVariant)),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 5,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              if (base64Pfp != null && base64Pfp.isNotEmpty)
                _avatarChoice(
                  cs,
                  MemoryImage(base64Decode(base64Pfp.contains(',') ? base64Pfp.split(',').last : base64Pfp)),
                  _customAvatarPath == null,
                  () async {
                    await StorageService.setCustomAvatarPath(null);
                    if (mounted) setState(() => _customAvatarPath = null);
                    if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                  },
                  badge: 'VTOP',
                ),
              for (final asset in _avatarAssets)
                _avatarChoice(cs, AssetImage(asset), _customAvatarPath == asset, () async {
                  await StorageService.setCustomAvatarPath(asset);
                  if (mounted) setState(() => _customAvatarPath = asset);
                  if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                }),
            ],
          ),
        ],
      ),
    );
  }

  Widget _avatarChoice(ColorScheme cs, ImageProvider image, bool selected, VoidCallback onTap, {String? badge}) => GestureDetector(
        onTap: onTap,
        child: Stack(
          children: [
            Positioned.fill(
              child: Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: selected ? cs.primary : Colors.transparent, width: 2.5)),
                child: CircleAvatar(backgroundImage: image),
              ),
            ),
            if (badge != null)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                    decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(8)),
                    child: Text(badge, style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: cs.onPrimary)),
                  ),
                ),
              ),
          ],
        ),
      );

  void _showSemesterSheet() {
    final cs = Theme.of(context).colorScheme;
    final semesters = _localSemesters.isNotEmpty ? _localSemesters : ref.read(authProvider).availableSemesters;
    final groups = groupSemesters(semesters, regNo: ref.read(authProvider).username);
    showNexusSheet<void>(
      context,
      (sheetCtx) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Which semester?', style: _display(26, cs.onSurface, spacing: -0.6)),
          Text('Everything in the app follows your pick.', style: GoogleFonts.dmSans(fontSize: 13, color: cs.onSurfaceVariant)),
          const SizedBox(height: 8),
          for (final g in groups) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
              child: Row(
                children: [
                  Text(g.label, style: _display(17, cs.onSurface, spacing: -0.3)),
                  if (g.studyYear != null) ...[
                    const SizedBox(width: 8),
                    Text('Year ${g.studyYear}', style: GoogleFonts.dmSans(fontSize: 12, fontWeight: FontWeight.w800, color: cs.primary)),
                  ],
                ],
              ),
            ),
            for (final s in g.semesters)
              Builder(builder: (_) {
                final current = s.id == ref.read(authProvider).activeSemesterId;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: current ? cs.primary.withValues(alpha: 0.16) : cs.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(22),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
                      title: Text(s.shortName, style: GoogleFonts.bricolageGrotesque(fontSize: 16, fontWeight: FontWeight.w700, color: current ? cs.primary : cs.onSurface)),
                      subtitle: s.name == s.shortName ? null : Text(s.name, style: GoogleFonts.dmSans(fontSize: 12, color: cs.onSurfaceVariant)),
                      trailing: current ? Icon(Icons.check_circle_rounded, color: cs.primary) : null,
                      onTap: () async {
                        Navigator.of(sheetCtx).pop();
                        await ref.read(authProvider.notifier).changeSemester(s.id, s.name);
                        ref.invalidate(allDataProvider);
                        ref.invalidate(profileProvider);
                        ref.invalidate(attendanceProvider);
                        ref.invalidate(timetableProvider);
                        ref.invalidate(marksProvider);
                        ref.read(dashboardProvider.notifier).syncAll(isUserInitiated: true);
                      },
                    ),
                  ),
                );
              }),
          ],
        ],
      ),
    );
  }

  /// Overall attendance from the saved attendance list, or null if there is none yet.
  double? _overallAttendance() {
    final list = ref.watch(attendanceProvider).valueOrNull ?? (StorageService.getMemoryCache('attendance') as List?) ?? const [];
    var a = 0, t = 0;
    for (final r in list) {
      if (r is! Map) continue;
      a += int.tryParse(r['attended_classes']?.toString() ?? '') ?? 0;
      t += int.tryParse(r['total_classes']?.toString() ?? '') ?? 0;
    }
    return t == 0 ? null : a * 100 / t;
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final cs = Theme.of(context).colorScheme;
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    final isAmoled = ref.watch(amoledModeProvider);
    final seed = ref.watch(seedThemeProvider);
    final profileAsync = ref.watch(profileProvider);
    final allData = ref.watch(allDataProvider);
    final auth = ref.watch(authProvider);

    String cgpa = '—';
    String credits = '—';
    allData.whenData((data) {
      final gh = data['grade_history'] as Map<String, dynamic>?;
      if (gh != null) {
        cgpa = gh['cgpa']?.toString() ?? '—';
        credits = gh['credits_earned']?.toString().split('.').first ?? '—';
      }
    });

    final profile = profileAsync.valueOrNull ?? (StorageService.getMemoryCache('profile') as Map<String, dynamic>? ?? <String, dynamic>{});
    final name = (profile['student_name'] ?? profile['name'] ?? auth.username ?? 'Student').toString();
    final regNo = (auth.username ?? profile['application_number'] ?? '').toString();
    final base64Pfp = profile['base64_pfp'] as String?;
    final semester = auth.activeSemesterName ?? 'Pick a semester';
    final attendance = _overallAttendance();

    ImageProvider avatar;
    if (_customAvatarPath != null && _customAvatarPath!.isNotEmpty) {
      avatar = AssetImage(_customAvatarPath!);
    } else if (base64Pfp != null && base64Pfp.isNotEmpty) {
      avatar = MemoryImage(base64Decode(base64Pfp.contains(',') ? base64Pfp.split(',').last : base64Pfp));
    } else {
      avatar = const AssetImage('assets/images/pfp/default.png');
    }

    final accent = _deep(cs.primary);

    Widget heading(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 26, 4, 12),
          child: Text(text.toUpperCase(), style: GoogleFonts.dmSans(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: p.inkMuted)),
        );

    return Scaffold(
      backgroundColor: p.paper,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _handleSync,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 40),
            children: [
              // ---- title row
              Row(
                children: [
                  if (Navigator.of(context).canPop()) ...[
                    _RoundButton(icon: Icons.arrow_back_rounded, onTap: () => Navigator.of(context).maybePop()),
                    const SizedBox(width: 12),
                  ],
                  Expanded(child: Text('You', style: _display(38, p.ink, spacing: -1.2))),
                  _RoundButton(icon: Icons.sync_rounded, spinning: _isSyncing, onTap: _isSyncing ? null : _handleSync, tooltip: 'Sync now'),
                ],
              ),
              const SizedBox(height: 14),

              // ---- the pass
              Listener(
                onPointerDown: (e) => _trail..clear()..add(e.localPosition),
                onPointerMove: (e) => _trail.add(e.localPosition),
                onPointerUp: (_) {
                  if (recognizesN(_trail)) _unlockSecret();
                  _trail.clear();
                },
                child: IdCardFlip(
                user: regNo,
                front: _StudentPass(
                name: name,
                regNo: regNo,
                cgpa: cgpa,
                credits: credits,
                attendance: attendance,
                hidden: _isPrivacyEnabled,
                avatar: avatar,
                semester: semester,
                accent: accent,
                onTogglePrivacy: () => _togglePrivacyMode(!_isPrivacyEnabled),
                onAvatar: () => _showAvatarPickerSheet(base64Pfp),
                onSemester: _showSemesterSheet,
              ))),

              const SizedBox(height: 14),
              const SyncTile(),

              // ---- tools
              heading('Tools'),
              GridView.count(
                crossAxisCount: 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.98,
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _ToolTile(icon: Icons.local_fire_department_rounded, label: 'Exam war room', onTap: () => _open(const ExamWarRoomScreen())),
                  _ToolTile(icon: Icons.donut_large_rounded, label: 'Credits', onTap: () => _open(const CreditsScreen())),
                  _ToolTile(icon: Icons.flag_rounded, label: 'Goals', onTap: () => _open(GoalScreen(initialData: _gradeHistory()))),
                  _ToolTile(icon: Icons.calculate_rounded, label: 'CGPA lab', onTap: () => _open(const CgpaCalculatorScreen())),
                  _ToolTile(icon: Icons.public_rounded, label: 'VTOP', onTap: () => _open(const VtopWebViewScreen())),
                  _ToolTile(icon: Icons.luggage_rounded, label: 'Leave planner', onTap: () => _open(const AttendancePlannerScreen())),
                ],
              ),

              // ---- settings, folded into one card
              const SizedBox(height: 22),
              _WideTile(
                icon: _settingsOpen ? Icons.expand_less_rounded : Icons.tune_rounded,
                title: 'Settings',
                subtitle: _settingsOpen ? 'Tap to close' : 'Theme, lock, reminders, colours',
                accent: accent,
                onTap: () => setState(() => _settingsOpen = !_settingsOpen),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeInOutCubic,
                alignment: Alignment.topCenter,
                child: !_settingsOpen
                    ? const SizedBox(width: double.infinity)
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // ---- the board of switches
              GestureDetector(behavior: HitTestBehavior.opaque, onTap: () { if (_taps.hit()) _unlockSecret(); }, child: heading('Switches')),
              GridView.count(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.32,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _SwitchTile(
                    icon: isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                    title: 'Dark mode',
                    status: isDark ? 'On' : 'Off',
                    on: isDark,
                    accent: accent,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ref.read(themeModeProvider.notifier).setTheme(isDark ? ThemeMode.light : ThemeMode.dark);
                    },
                  ),
                  _SwitchTile(
                    icon: Icons.brightness_1_rounded,
                    title: 'Pure black',
                    status: isDark ? (isAmoled ? 'On' : 'Off') : 'Needs dark mode',
                    on: isDark && isAmoled,
                    enabled: isDark,
                    accent: accent,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ref.read(amoledModeProvider.notifier).setAmoledMode(!isAmoled);
                    },
                  ),
                  _SwitchTile(
                    icon: _isPrivacyEnabled ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                    title: 'Hide numbers',
                    status: _isPrivacyEnabled ? 'CGPA is hidden' : 'CGPA is visible',
                    on: _isPrivacyEnabled,
                    accent: accent,
                    onTap: () => _togglePrivacyMode(!_isPrivacyEnabled),
                  ),
                  _SwitchTile(
                    icon: Icons.fingerprint_rounded,
                    title: 'App lock',
                    status: _biometricEnabled ? 'Fingerprint or face' : 'Off',
                    on: _biometricEnabled,
                    accent: accent,
                    onTap: () => _toggleBiometrics(!_biometricEnabled),
                  ),
                  _SwitchTile(
                    icon: Icons.pin_outlined,
                    title: 'PIN',
                    status: _appLockPin != null ? 'Set' : 'Not set',
                    on: _appLockPin != null,
                    accent: accent,
                    chevron: true,
                    onTap: _showAppPinDialog,
                  ),
                  _SwitchTile(
                    icon: Icons.notifications_active_outlined,
                    title: 'Reminders',
                    status: _remindersOn ? 'On' : 'Off',
                    on: _remindersOn,
                    accent: accent,
                    chevron: true,
                    onTap: () async {
                      await showRemindersSheet(context);
                      _loadExtras();
                    },
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: StorageService.calmMode,
                    builder: (_, calm, _) => _SwitchTile(
                      icon: Icons.spa_outlined,
                      title: 'Calm mode',
                      status: calm ? 'Background is still' : 'Background moves',
                      on: calm,
                      accent: accent,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        StorageService.setCalmMode(!calm);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _WideTile(
                icon: Icons.emoji_emotions_outlined,
                title: 'Widget picture',
                subtitle: _characterLabel,
                accent: accent,
                onTap: () async {
                  await showWidgetCharacterSheet(context);
                  _loadExtras();
                },
              ),

              // ---- colours
              heading('Colours'),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.line)),
                child: SizedBox(
                  height: 96,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: _themes.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 14),
                    itemBuilder: (_, i) {
                      final t = _themes[i];
                      return _Swatch(
                        theme: t,
                        dark: isDark,
                        selected: t == seed,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          ref.read(seedThemeProvider.notifier).setSeedTheme(t);
                        },
                      );
                    },
                  ),
                ),
              ),
                      ]),
              ),

              // ---- account
              heading('Account'),
              _WideTile(
                icon: Icons.badge_outlined,
                title: 'Personal details',
                subtitle: 'Name, email, blood group, mentor',
                accent: accent,
                onTap: () => _open(ProfileDetailPage(
                  profileData: profile,
                  regNo: regNo,
                  customAvatarPath: _customAvatarPath,
                  base64Pfp: base64Pfp,
                  onChangeAvatar: () => _showAvatarPickerSheet(base64Pfp),
                )),
              ),
              const SizedBox(height: 12),
              _WideTile(
                icon: Icons.key_rounded,
                title: 'VTOP sign-in',
                subtitle: 'Change the saved password',
                accent: accent,
                onTap: () => _open(ManageCredentialsPage(authState: auth, localSemesters: _localSemesters)),
              ),
              // ---- the app itself
              heading('Nexus'),
              Wrap(alignment: WrapAlignment.spaceBetween, runSpacing: 14, children: [
                _Bubble(icon: Icons.support_agent_rounded, label: 'Help', onTap: () => _open(const HelpPage())),
                _Bubble(icon: Icons.quiz_rounded, label: 'FAQ', onTap: () => _open(const FaqPage())),
                _Bubble(
                  icon: Icons.ios_share_rounded,
                  label: 'Share',
                  onTap: () => SharePlus.instance.share(ShareParams(text: 'VITAP Nexus, a VTOP app for VIT-AP students: ${AppInfo.releases}')),
                ),
                _Bubble(icon: Icons.shield_rounded, label: 'Privacy', onTap: () => _open(const PrivacyPage())),
                _Bubble(icon: Icons.new_releases_rounded, label: "What's new", onTap: () => _open(const WhatsNewPage())),
                _Bubble(icon: Icons.info_rounded, label: 'About', onTap: () => _open(const AboutPage())),
              ]),
              const SizedBox(height: 26),
              HoldToLogout(onConfirmed: _logout),

              // ---- footer
              const SizedBox(height: 28),
              Center(
                child: GestureDetector(
                  onTap: () => _open(const AboutPage()),
                  child: Column(
                    children: [
                      Text('VITAP Nexus', style: _display(15, p.inkSoft, spacing: -0.2)),
                      const SizedBox(height: 2),
                      Text('Version ${AppInfo.version}  ·  Not affiliated with VIT-AP University', style: GoogleFonts.dmSans(fontSize: 11.5, color: p.inkMuted)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Map<String, dynamic>? _gradeHistory() {
    final data = ref.read(allDataProvider).valueOrNull;
    final gh = data?['grade_history'];
    return gh is Map<String, dynamic> ? gh : null;
  }

  void _open(Widget screen) {
    HapticFeedback.selectionClick();
    Navigator.of(context).push(growRoute<void>(screen));
  }
}

// ============================================================================
// Pieces
// ============================================================================

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final bool spinning;
  final String? tooltip;
  const _RoundButton({required this.icon, this.onTap, this.spinning = false, this.tooltip});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final child = GestureDetector(
      onTap: onTap,
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(color: p.soft, shape: BoxShape.circle),
        child: spinning
            ? Padding(padding: const EdgeInsets.all(13), child: CircularProgressIndicator(strokeWidth: 2.2, color: p.ink))
            : Icon(icon, size: 21, color: p.ink),
      ),
    );
    return tooltip == null ? child : Tooltip(message: tooltip!, child: child);
  }
}

/// A student pass: lanyard slot, photo, name, a barcode made from the registration number.
class _StudentPass extends StatelessWidget {
  final String name;
  final String regNo;
  final String cgpa;
  final String credits;
  final double? attendance;
  final bool hidden;
  final ImageProvider avatar;
  final String semester;
  final Color accent;
  final VoidCallback onTogglePrivacy;
  final VoidCallback onAvatar;
  final VoidCallback onSemester;

  const _StudentPass({
    required this.name,
    required this.regNo,
    required this.cgpa,
    required this.credits,
    required this.attendance,
    required this.hidden,
    required this.avatar,
    required this.semester,
    required this.accent,
    required this.onTogglePrivacy,
    required this.onAvatar,
    required this.onSemester,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final band = Color.lerp(accent, const Color(0xFF1B1238), 0.55)!;

    Widget stat(String value, String label) => Expanded(
          child: Column(
            children: [
              hidden
                  ? Icon(Icons.visibility_off_rounded, size: 22, color: p.inkMuted)
                  : Text(value, style: _display(24, p.ink, spacing: -0.6)),
              const SizedBox(height: 2),
              Text(label, style: GoogleFonts.dmSans(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: p.inkMuted)),
            ],
          ),
        );

    return TiltCard(
      strength: 0.8,
      child: Container(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: p.line),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: p.isDark ? 0.4 : 0.1), blurRadius: 26, offset: const Offset(0, 14))],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            // the lanyard band
            Container(
              height: 74,
              width: double.infinity,
              decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [accent, band])),
              child: Stack(
                children: [
                  Positioned(
                    top: 12,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        width: 58,
                        height: 12,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 20,
                    bottom: 12,
                    child: Text('STUDENT PASS', style: GoogleFonts.dmSans(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 2, color: Colors.white70)),
                  ),
                  Positioned(
                    right: 12,
                    bottom: 8,
                    child: GestureDetector(
                      onTap: onTogglePrivacy,
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), shape: BoxShape.circle),
                        child: Icon(hidden ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 19, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: onAvatar,
                    child: Container(
                      width: 86,
                      height: 86,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(26),
                        border: Border.all(color: p.line, width: 2),
                        image: DecorationImage(image: avatar, fit: BoxFit.cover),
                      ),
                      child: Align(
                        alignment: Alignment.bottomRight,
                        child: Container(
                          margin: const EdgeInsets.all(4),
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                          child: const Icon(Icons.edit_rounded, size: 12, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: _display(22, p.ink, spacing: -0.5)),
                        const SizedBox(height: 6),
                        if (regNo.isNotEmpty) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(10)),
                            child: Text(regNo.toUpperCase(), style: GoogleFonts.dmSans(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: p.inkSoft)),
                          ),
                          const SizedBox(height: 8),
                        ],
                        GestureDetector(
                          onTap: onSemester,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(child: Text(semester, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontSize: 12.5, fontWeight: FontWeight.w700, color: accent))),
                              const SizedBox(width: 2),
                              Icon(Icons.unfold_more_rounded, size: 16, color: accent),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            // perforation
            Row(
              children: [
                Container(width: 12, height: 22, decoration: BoxDecoration(color: p.paper, borderRadius: const BorderRadius.horizontal(right: Radius.circular(12)))),
                Expanded(child: LayoutBuilder(builder: (_, c) => CustomPaint(size: Size(c.maxWidth, 1), painter: _DashPainter(p.line)))),
                Container(width: 12, height: 22, decoration: BoxDecoration(color: p.paper, borderRadius: const BorderRadius.horizontal(left: Radius.circular(12)))),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Row(
                children: [
                  stat(cgpa, 'CGPA'),
                  stat(credits, 'CREDITS'),
                  stat(attendance == null ? '—' : '${attendance!.round()}%', 'ATTENDANCE'),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: Column(
                children: [
                  SizedBox(height: 30, width: double.infinity, child: CustomPaint(painter: _BarcodePainter(regNo, p.ink.withValues(alpha: 0.82)))),
                  const SizedBox(height: 4),
                  Text(regNo.isEmpty ? 'VITAP NEXUS' : regNo.toUpperCase(), style: GoogleFonts.dmSans(fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 4, color: p.inkMuted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  final Color color;
  const _DashPainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color..strokeWidth = 1.4;
    for (double x = 4; x < size.width - 4; x += 9) {
      canvas.drawLine(Offset(x, 0.5), Offset(x + 5, 0.5), paint);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

/// Bars derived from the registration number, so the barcode is yours.
class _BarcodePainter extends CustomPainter {
  final String code;
  final Color color;
  const _BarcodePainter(this.code, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final seed = code.isEmpty ? 'VITAPNEXUS' : code.toUpperCase();
    final paint = Paint()..color = color;
    var x = 0.0;
    var i = 0;
    while (x < size.width) {
      final c = seed.codeUnitAt(i % seed.length) + i * 7;
      final w = 1.2 + (c % 4) * 0.9;
      final gap = 1.2 + ((c ~/ 4) % 3) * 0.9;
      if (x + w > size.width) break;
      canvas.drawRect(Rect.fromLTWH(x, 0, w, size.height), paint);
      x += w + gap;
      i++;
    }
  }

  @override
  bool shouldRepaint(_BarcodePainter old) => old.code != code || old.color != color;
}

/// One switch on the board: it lights up in the accent colour when on.
class _SwitchTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String status;
  final bool on;
  final bool enabled;
  final bool chevron;
  final Color accent;
  final VoidCallback onTap;

  const _SwitchTile({
    required this.icon,
    required this.title,
    required this.status,
    required this.on,
    required this.accent,
    required this.onTap,
    this.enabled = true,
    this.chevron = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final fg = on ? Colors.white : p.ink;
    final sub = on ? Colors.white.withValues(alpha: 0.8) : p.inkMuted;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: NexusSpringPress(
        onTap: enabled ? onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            color: on ? null : p.surface,
            gradient: on ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [accent, Color.lerp(accent, const Color(0xFF1B1238), 0.5)!]) : null,
            border: on ? null : Border.all(color: p.line),
            boxShadow: on ? [BoxShadow(color: accent.withValues(alpha: 0.3), blurRadius: 16, offset: const Offset(0, 8))] : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(color: on ? Colors.white.withValues(alpha: 0.2) : p.soft, shape: BoxShape.circle),
                    child: Icon(icon, size: 20, color: fg),
                  ),
                  const Spacer(),
                  if (chevron) Icon(Icons.chevron_right_rounded, color: sub) else _Dot(on: on, color: fg),
                ],
              ),
              const Spacer(),
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _display(17, fg, spacing: -0.3)),
              const SizedBox(height: 2),
              Text(status, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontSize: 12, fontWeight: FontWeight.w600, color: sub)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final bool on;
  final Color color;
  const _Dot({required this.on, required this.color});
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        width: 10,
        height: 10,
        decoration: BoxDecoration(shape: BoxShape.circle, color: on ? Colors.white : Colors.transparent, border: Border.all(color: color.withValues(alpha: 0.55), width: 1.6)),
      );
}

class _WideTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback onTap;
  const _WideTile({required this.icon, required this.title, required this.subtitle, required this.accent, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return NexusSpringPress(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.line)),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: accent.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(16)),
              child: Icon(icon, color: p.isDark ? Colors.white : accent, size: 23),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: _display(17, p.ink, spacing: -0.3)),
                  const SizedBox(height: 2),
                  Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontSize: 12.5, color: p.inkMuted)),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_rounded, color: p.inkMuted, size: 20),
          ],
        ),
      ),
    );
  }
}

class _ToolTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ToolTile({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final color = Theme.of(context).colorScheme.primary;
    return NexusSpringPress(
      onTap: () {
        growFrom(context);
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.line)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: color.withValues(alpha: p.isDark ? 0.24 : 0.16), borderRadius: BorderRadius.circular(15)),
              child: Icon(icon, size: 21, color: color),
            ),
            const SizedBox(height: 9),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.ink)),
          ],
        ),
      ),
    );
  }
}

/// A round button with its name underneath, three to a row.
class _Bubble extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Bubble({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return LayoutBuilder(
      builder: (context, _) => SizedBox(
        width: ((MediaQuery.sizeOf(context).width - 40) / 3).floorToDouble(),
        child: NexusSpringPress(
          onTap: () {
            growFrom(context);
            onTap();
          },
          child: Column(children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(shape: BoxShape.circle, color: p.surface, border: Border.all(color: p.line)),
              child: Icon(icon, size: 23, color: Theme.of(context).colorScheme.primary),
            ),
            const SizedBox(height: 7),
            Text(label, style: GoogleFonts.dmSans(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.ink)),
          ]),
        ),
      ),
    );
  }
}

/// A theme colour shown as a small rounded square split into its three main colours.
class _Swatch extends StatelessWidget {
  final NexusSeedTheme theme;
  final bool dark;
  final bool selected;
  final VoidCallback onTap;
  const _Swatch({required this.theme, required this.dark, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final scheme = ColorScheme.fromSeed(
      seedColor: theme.seedColor,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      brightness: dark ? Brightness.dark : Brightness.light,
    );
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: 62,
            height: 62,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: selected ? p.ink : Colors.transparent, width: 2.4),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: scheme.primary),
                  ClipPath(clipper: _Diagonal(), child: ColoredBox(color: scheme.tertiary)),
                  Align(
                    alignment: Alignment.bottomLeft,
                    child: Container(width: 26, height: 20, decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: const BorderRadius.only(topRight: Radius.circular(14)))),
                  ),
                  if (selected) const Center(child: Icon(Icons.check_rounded, color: Colors.white, size: 24)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(theme.displayName, style: GoogleFonts.dmSans(fontSize: 10.5, fontWeight: selected ? FontWeight.w800 : FontWeight.w600, color: selected ? p.ink : p.inkMuted)),
        ],
      ),
    );
  }
}

class _Diagonal extends CustomClipper<Path> {
  @override
  Path getClip(Size s) => Path()
    ..moveTo(s.width, 0)
    ..lineTo(s.width, s.height)
    ..lineTo(s.width * 0.25, s.height)
    ..close();
  @override
  bool shouldReclip(covariant CustomClipper<Path> old) => false;
}

/// Logging out needs a deliberate hold, so it never happens by accident.
class HoldToLogout extends StatefulWidget {
  final Future<void> Function() onConfirmed;
  const HoldToLogout({super.key, required this.onConfirmed});

  @override
  State<HoldToLogout> createState() => HoldToLogoutState();
}

class HoldToLogoutState extends State<HoldToLogout> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) async {
      if (s == AnimationStatus.completed && !_done) {
        _done = true;
        HapticFeedback.heavyImpact();
        await widget.onConfirmed();
        if (mounted) {
          _done = false;
          _c.value = 0;
        }
      }
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _release() {
    if (!_done) _c.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Semantics(
      button: true,
      label: 'Log out. Press and hold to confirm.',
      child: RawGestureDetector(
        gestures: {
          LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
            () => LongPressGestureRecognizer(duration: const Duration(milliseconds: 150)),
            (r) => r
              ..onLongPressStart = (_) {
                HapticFeedback.selectionClick();
                _c.forward();
              }
              ..onLongPressEnd = (_) {
                _release();
              }
              ..onLongPressCancel = () {
                _release();
              },
          ),
          TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
            () => TapGestureRecognizer(),
            (r) => r.onTap = () => nexusToast(context, 'Press and hold to log out.'),
          ),
        },
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) => ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: Container(
              height: 60,
              decoration: BoxDecoration(color: p.red.withValues(alpha: 0.1), border: Border.all(color: p.red.withValues(alpha: 0.45)), borderRadius: BorderRadius.circular(28)),
              child: Stack(
                children: [
                  FractionallySizedBox(widthFactor: _c.value, child: Container(color: p.red.withValues(alpha: 0.85))),
                  Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.logout_rounded, size: 20, color: _c.value > 0.5 ? Colors.white : p.red),
                        const SizedBox(width: 10),
                        Text(
                          _c.value > 0.02 ? 'Keep holding…' : 'Hold to log out',
                          style: _display(16.5, _c.value > 0.5 ? Colors.white : p.red, spacing: -0.2),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PinSheet extends StatefulWidget {
  final String? current;
  final Future<void> Function(String? pin) onChanged;
  const _PinSheet({required this.current, required this.onChanged});

  @override
  State<_PinSheet> createState() => _PinSheetState();
}

class _PinSheetState extends State<_PinSheet> {
  late final TextEditingController _ctrl = TextEditingController(text: widget.current ?? '');
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('A PIN for the app', style: _display(26, cs.onSurface, spacing: -0.6)),
        const SizedBox(height: 4),
        Text('4 to 8 digits. It opens the app when fingerprint or face is not available.', style: GoogleFonts.dmSans(fontSize: 13, height: 1.35, color: cs.onSurfaceVariant)),
        const SizedBox(height: 16),
        TextField(
          controller: _ctrl,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
          decoration: InputDecoration(
            hintText: 'Enter a PIN',
            errorText: _error,
            filled: true,
            fillColor: cs.surfaceContainerHigh,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            if (widget.current != null) ...[
              Expanded(
                child: NexusButton(
                  label: 'Remove PIN',
                  icon: Icons.delete_outline_rounded,
                  onTap: () async {
                    await widget.onChanged(null);
                    if (context.mounted) Navigator.of(context).pop();
                  },
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: NexusButton(
                label: 'Save PIN',
                icon: Icons.check_rounded,
                filled: true,
                onTap: () async {
                  final v = _ctrl.text.trim();
                  if (v.length < 4) {
                    setState(() => _error = 'Use at least 4 digits');
                    return;
                  }
                  await widget.onChanged(v);
                  if (context.mounted) Navigator.of(context).pop();
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ============================================================================
// PERSONAL DETAILS: a dossier
// ============================================================================

class ProfileDetailPage extends StatelessWidget {
  final Map<String, dynamic> profileData;
  final String regNo;
  final String? customAvatarPath;
  final String? base64Pfp;
  final VoidCallback onChangeAvatar;

  const ProfileDetailPage({
    super.key,
    required this.profileData,
    required this.regNo,
    required this.customAvatarPath,
    required this.base64Pfp,
    required this.onChangeAvatar,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final accent = _deep(Theme.of(context).colorScheme.primary);
    String field(String key) => (profileData[key] ?? '').toString();
    final name = (profileData['student_name'] ?? profileData['name'] ?? regNo).toString();
    final mentor = profileData['mentor_details'] as Map<String, dynamic>?;

    ImageProvider avatar;
    if (customAvatarPath != null && customAvatarPath!.isNotEmpty) {
      avatar = AssetImage(customAvatarPath!);
    } else if (base64Pfp != null && base64Pfp!.isNotEmpty) {
      avatar = MemoryImage(base64Decode(base64Pfp!.contains(',') ? base64Pfp!.split(',').last : base64Pfp!));
    } else {
      avatar = const AssetImage('assets/images/pfp/default.png');
    }

    Widget group(String title, List<_Row> rows) {
      final shown = rows.where((r) => r.value.trim().isNotEmpty && r.value != 'N/A').toList();
      if (shown.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: Text(title.toUpperCase(), style: GoogleFonts.dmSans(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: p.inkMuted)),
            ),
            Container(
              decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.line)),
              child: Column(
                children: [
                  for (var i = 0; i < shown.length; i++) ...[
                    if (i > 0) Divider(height: 1, indent: 68, endIndent: 16, color: p.line),
                    _InfoRow(shown[i], accent),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: p.paper,
      appBar: const NexusAppBar(title: 'Details', subtitle: 'Tap a row to copy it'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [accent, Color.lerp(accent, const Color(0xFF1B1238), 0.6)!]),
            ),
            child: Row(
              children: [
                Container(
                  width: 78,
                  height: 78,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(26), border: Border.all(color: Colors.white, width: 2.5), image: DecorationImage(image: avatar, fit: BoxFit.cover)),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: _display(22, Colors.white, spacing: -0.5)),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: onChangeAvatar,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(14)),
                          child: Text('Change photo', style: GoogleFonts.dmSans(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          group('Identity', [
            _Row(Icons.person_outline_rounded, 'Full name', name, copy: true),
            _Row(Icons.badge_outlined, 'Registration number', regNo, copy: true),
            _Row(Icons.confirmation_number_outlined, 'Application number', (profileData['application_number'] ?? regNo).toString(), copy: true),
          ]),
          group('About you', [
            _Row(Icons.mail_outline_rounded, 'Email', field('email'), copy: true),
            _Row(Icons.cake_outlined, 'Date of birth', field('dob')),
            _Row(Icons.bloodtype_outlined, 'Blood group', field('blood_group')),
            _Row(Icons.wc_rounded, 'Gender', field('gender')),
          ]),
          if (mentor != null)
            group('Your mentor', [
              _Row(Icons.support_agent_rounded, 'Name', (mentor['name'] ?? mentor['mentor_name'] ?? '').toString(), copy: true),
              _Row(Icons.mail_outline_rounded, 'Email', (mentor['email'] ?? '').toString(), copy: true),
              _Row(Icons.meeting_room_outlined, 'Cabin', (mentor['cabin'] ?? mentor['room_no'] ?? '').toString()),
            ]),
        ],
      ),
    );
  }
}

class _Row {
  final IconData icon;
  final String label;
  final String value;
  final bool copy;
  const _Row(this.icon, this.label, this.value, {this.copy = false});
}

class _InfoRow extends StatelessWidget {
  final _Row row;
  final Color accent;
  const _InfoRow(this.row, this.accent);

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return InkWell(
      onTap: row.copy
          ? () async {
              await Clipboard.setData(ClipboardData(text: row.value.trim()));
              if (context.mounted) nexusToast(context, '${row.label} copied');
            }
          : null,
      borderRadius: BorderRadius.circular(28),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: accent.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(14)),
              child: Icon(row.icon, size: 20, color: p.isDark ? Colors.white : accent),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(row.label.toUpperCase(), style: GoogleFonts.dmSans(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: p.inkMuted)),
                  const SizedBox(height: 2),
                  Text(row.value.trim(), style: GoogleFonts.bricolageGrotesque(fontSize: 16, fontWeight: FontWeight.w700, color: p.ink)),
                ],
              ),
            ),
            if (row.copy) Icon(Icons.copy_rounded, size: 17, color: p.inkMuted),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// VTOP SIGN-IN
// ============================================================================

class ManageCredentialsPage extends StatefulWidget {
  final AuthState authState;
  final List<Map<String, dynamic>> localSemesters;

  const ManageCredentialsPage({super.key, required this.authState, required this.localSemesters});

  @override
  State<ManageCredentialsPage> createState() => _ManageCredentialsPageState();
}

class _ManageCredentialsPageState extends State<ManageCredentialsPage> {
  late TextEditingController _regNoCtrl;
  late TextEditingController _passwordCtrl;
  bool _obscurePassword = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final creds = StorageService.getCredentialsSync();
    _regNoCtrl = TextEditingController(text: creds['username'] ?? widget.authState.username ?? '');
    _passwordCtrl = TextEditingController(text: creds['password'] ?? widget.authState.password ?? '');
  }

  @override
  void dispose() {
    _regNoCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveCredentials() async {
    final reg = _regNoCtrl.text.trim().toUpperCase();
    final pass = _passwordCtrl.text.trim();
    if (reg.isEmpty || pass.isEmpty) return;
    setState(() => _saving = true);
    try {
      await StorageService.saveCredentials(
        username: reg,
        password: pass,
        semesterId: widget.authState.activeSemesterId,
        semesterName: widget.authState.activeSemesterName,
      );
      if (mounted) {
        nexusToast(context, 'Sign-in details updated.');
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final accent = _deep(Theme.of(context).colorScheme.primary);

    InputDecoration deco(String label, IconData icon, {Widget? suffix}) => InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          suffixIcon: suffix,
          filled: true,
          fillColor: p.soft,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: accent, width: 1.6)),
        );

    return Scaffold(
      backgroundColor: p.paper,
      appBar: const NexusAppBar(title: 'Sign-in', subtitle: 'Stored only on this phone'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [accent, Color.lerp(accent, const Color(0xFF1B1238), 0.6)!]),
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), shape: BoxShape.circle),
                  child: const Icon(Icons.lock_rounded, color: Colors.white),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'Your password is kept in your phone\'s locked storage and is only sent to VTOP when the app signs in for you.',
                    style: GoogleFonts.dmSans(fontSize: 13, height: 1.4, color: Colors.white.withValues(alpha: 0.9)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          TextField(controller: _regNoCtrl, textCapitalization: TextCapitalization.characters, decoration: deco('Registration number', Icons.person_outline_rounded)),
          const SizedBox(height: 14),
          TextField(
            controller: _passwordCtrl,
            obscureText: _obscurePassword,
            decoration: deco(
              'VTOP password',
              Icons.lock_outline_rounded,
              suffix: IconButton(
                icon: Icon(_obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
          ),
          const SizedBox(height: 26),
          GestureDetector(
            onTap: _saving ? null : _saveCredentials,
            child: Container(
              height: 58,
              alignment: Alignment.center,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(29), gradient: LinearGradient(colors: [accent, Color.lerp(accent, const Color(0xFFCA829C), 0.45)!])),
              child: _saving
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  : Text('Save', style: _display(17, Colors.white, spacing: -0.2)),
            ),
          ),
        ],
      ),
    );
  }
}
