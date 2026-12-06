import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';

/// Which side of the app is showing. The app always starts on Campus; the server is only ever
/// contacted while Social is showing (and only if the person has turned social mode on).
class AppMode {
  AppMode._();

  /// True while the Social side is showing.
  static final ValueNotifier<bool> social = ValueNotifier<bool>(false);
}

/// A small two-way switch, Campus | Social, that sits at the top of the app.
class ModeSwitch extends StatelessWidget {
  const ModeSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final accent = Theme.of(context).colorScheme.primary;
    final onAccent = Theme.of(context).colorScheme.onPrimary;
    return ValueListenableBuilder<bool>(
      valueListenable: AppMode.social,
      builder: (context, social, _) {
        Widget side(String label, IconData icon, bool selected, bool value) => Expanded(
              child: Semantics(
                button: true,
                selected: selected,
                label: label,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (AppMode.social.value == value) return;
                    HapticFeedback.selectionClick();
                    AppMode.social.value = value;
                  },
                  child: Center(
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(icon, size: 16, color: selected ? onAccent : p.inkMuted),
                      const SizedBox(width: 6),
                      Text(label, style: GoogleFonts.dmSans(fontSize: 13, fontWeight: FontWeight.w800, color: selected ? onAccent : p.inkMuted)),
                    ]),
                  ),
                ),
              ),
            );
        return SizedBox(
          width: 230,
          height: 40,
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.line)),
            child: Stack(children: [
              AnimatedAlign(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                alignment: social ? Alignment.centerRight : Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: 0.5,
                  heightFactor: 1,
                  child: DecoratedBox(decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(16))),
                ),
              ),
              Row(children: [
                side('Campus', Icons.school_rounded, !social, false),
                side('Social', Icons.forum_rounded, social, true),
              ]),
            ]),
          ),
        );
      },
    );
  }
}
