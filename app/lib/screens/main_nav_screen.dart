import '../widgets/offline_note.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/storage_service.dart';
import '../social/message_alerts.dart';
import '../theme/app_theme.dart';
import '../widgets/mode_switch.dart';
import 'social_screen.dart';
import 'attendance_screen.dart';
import 'today_screen.dart';
import 'marks_screen.dart';
import 'exam_schedule.dart';
import 'timetable_screen.dart';

class MainNavScreen extends StatefulWidget {
  const MainNavScreen({super.key});

  @override
  State<MainNavScreen> createState() => _MainNavScreenState();
}

class _MainNavScreenState extends State<MainNavScreen> with WidgetsBindingObserver {
  int _currentIndex = 0;
  final List<int> _tabRevisions = [0, 0, 0, 0, 0];
  late final List<Widget> _screens;

  static const _navItems = [
    _NavTabItem(Icons.home_outlined, Icons.home_rounded, 'Home', 'HOME'),
    _NavTabItem(Icons.pie_chart_outline_rounded, Icons.pie_chart_rounded, 'Attendance', 'ATTEND'),
    _NavTabItem(Icons.calendar_today_outlined, Icons.calendar_today_rounded, 'Timetable', 'SCHEDULE'),
    _NavTabItem(Icons.bar_chart_outlined, Icons.bar_chart_rounded, 'Marks', 'MARKS'),
    _NavTabItem(Icons.event_note_outlined, Icons.event_note_rounded, 'Exams', 'EXAMS'),
  ];

  @override
  void initState() {
    super.initState();
    _screens = [
      _buildScreen(0),
      const SizedBox.shrink(),
      const SizedBox.shrink(),
      const SizedBox.shrink(),
      const SizedBox.shrink(),
    ];
    WidgetsBinding.instance.addObserver(this);
    _openIfFromAlert();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _openIfFromAlert();
  }

  /// Tapping a friend-message alert opens the app on the Social side.
  Future<void> _openIfFromAlert() async {
    if (await MessageAlerts.openedFromAlert() && StorageService.socialEnabled.value && mounted) {
      AppMode.social.value = true;
    }
  }

  Widget _buildScreen(int index) {
    switch (index) {
      case 0:
        return TodayScreen(
          key: ValueKey('today_${_tabRevisions[0]}'),
          onNavigateTab: _onTabSelected,
        );
      case 1:
        return AttendanceScreen(
          key: ValueKey('attendance_${_tabRevisions[1]}'),
        );
      case 2:
        return TimetableScreen(
          key: ValueKey('timetable_${_tabRevisions[2]}'),
        );
      case 3:
        return MarksScreen(
          key: ValueKey('marks_${_tabRevisions[3]}'),
        );
      case 4:
        return ExamScheduleScreen(
          key: ValueKey('exams_${_tabRevisions[4]}'),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  void _onTabSelected(int index) {
    if (index < 0 || index >= _navItems.length) return;

    HapticFeedback.selectionClick();

    setState(() {
      // Increment revision so page resets to the top
      _tabRevisions[index]++;
      _screens[index] = _buildScreen(index);
      _currentIndex = index;
    });
  }

  Widget _getScreen(int index) {
    if (_screens[index] is SizedBox) {
      _screens[index] = _buildScreen(index);
    }
    return _screens[index];
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: AppMode.social,
      builder: (context, social, _) => PopScope(
        canPop: !social && _currentIndex == 0,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          // Back from Social returns to Campus; back from another tab returns to Home.
          if (social) {
            AppMode.social.value = false;
          } else if (_currentIndex != 0) {
            _onTabSelected(0);
          }
        },
        child: Scaffold(
          backgroundColor: palette.paper,
          body: Column(children: [
            // The switch shows on Home, and in Social so there is a way back.
            SafeArea(
              bottom: false,
              child: social || _currentIndex == 0
                  ? const Padding(padding: EdgeInsets.fromLTRB(16, 6, 16, 4), child: Align(alignment: Alignment.centerLeft, child: ModeSwitch()))
                  : const SizedBox(width: double.infinity),
            ),
            if (!social) OfflineNote(cacheKey: const ['all_data', 'attendance', 'timetable', 'marks', 'exam_schedule'][_currentIndex]),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                // Campus stays alive underneath; Social is only built while it is showing, so
                // nothing talks to the server while you are on Campus.
                child: IndexedStack(
                  index: social ? 1 : 0,
                  children: [
                    _TabFade(
                      index: _currentIndex,
                      child: IndexedStack(
                        index: _currentIndex,
                        children: List.generate(_navItems.length, (i) => _getScreen(i)),
                      ),
                    ),
                    social ? const SocialScreen() : const SizedBox.shrink(),
                  ],
                ),
              ),
            ),
          ]),
          bottomNavigationBar: social ? null : _buildNavigationBar(palette),
        ),
      ),
    );
  }

  Widget _buildNavigationBar(AppPalette palette) {
    final pill = _floatingBar(palette);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: pill,
      ),
    );
  }

  /// A quiet bar: icons only, the chosen one lifts, and a short line stretches over to it.
  Widget _floatingBar(AppPalette palette) {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      height: 62,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: palette.line),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth / _navItems.length;
          return Stack(children: [
            _Underline(index: _currentIndex, slot: w, color: accent),
            Row(children: [for (var i = 0; i < _navItems.length; i++) Expanded(child: _dockItem(i, _navItems[i]))]),
          ]);
        },
      ),
    );
  }

  Widget _dockItem(int index, _NavTabItem item) {
    final selected = _currentIndex == index;
    final p = AppPalette.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _onTabSelected(index),
        child: SizedBox.expand(
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: selected ? 1 : 0),
            duration: const Duration(milliseconds: 360),
            curve: Curves.easeOutBack,
            builder: (context, t, _) => Transform.translate(
              offset: Offset(0, -4 * t),
              child: Icon(
                selected ? item.activeIcon : item.icon,
                size: 23 + 2 * t,
                color: Color.lerp(p.inkMuted, Theme.of(context).colorScheme.primary, t.clamp(0.0, 1.0)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The line under the chosen icon. Its front end runs ahead and its back end catches up, so it
/// stretches on the way over.
class _Underline extends StatefulWidget {
  final int index;
  final double slot;
  final Color color;
  const _Underline({required this.index, required this.slot, required this.color});

  @override
  State<_Underline> createState() => _UnderlineState();
}

class _UnderlineState extends State<_Underline> with SingleTickerProviderStateMixin {
  static const _length = 18.0;
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);
  late int _from = widget.index;

  @override
  void didUpdateWidget(_Underline old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _from = old.index;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _leftOf(int i) => i * widget.slot + (widget.slot - _length) / 2;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final a = _leftOf(_from), b = _leftOf(widget.index);
          final fast = Curves.easeOutCubic.transform(_c.value);
          final slow = Curves.easeInCubic.transform(_c.value);
          final right = b > a;
          final left = a + (b - a) * (right ? slow : fast);
          final end = a + _length + (b - a) * (right ? fast : slow);
          return Positioned(
            left: left,
            width: end - left,
            bottom: 8,
            height: 4,
            child: DecoratedBox(decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2))),
          );
        },
      );
}

/// The new tab slides in from its side. The child stays mounted, so tabs keep their state.
class _TabFade extends StatefulWidget {
  final int index;
  final Widget child;
  const _TabFade({required this.index, required this.child});

  @override
  State<_TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<_TabFade> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 380), value: 1);
  late final _a = CurvedAnimation(parent: _c, curve: Curves.easeOutQuart);
  double _side = 1;

  @override
  void didUpdateWidget(_TabFade old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _side = widget.index > old.index ? 1 : -1;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _a.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _a,
        child: widget.child,
        builder: (_, child) => Opacity(
          opacity: (0.35 + 0.65 * _a.value).clamp(0.0, 1.0),
          child: FractionalTranslation(translation: Offset(0.14 * _side * (1 - _a.value), 0), child: child),
        ),
      );
}

class _NavTabItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final String shortLabel;

  const _NavTabItem(
    this.icon,
    this.activeIcon,
    this.label,
    this.shortLabel,
  );
}
