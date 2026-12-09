import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Screens glide in: the new page fades up from slightly below and settles, while the page
/// under it eases back a little. It reads smoother than the default zoom.
class NexusPageTransitions extends PageTransitionsBuilder {
  const NexusPageTransitions();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final enter = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    final under = CurvedAnimation(parent: secondaryAnimation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return FadeTransition(
      opacity: Tween<double>(begin: 0, end: 1).animate(enter),
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.035), end: Offset.zero).animate(enter),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.985, end: 1).animate(enter),
          child: FadeTransition(
            opacity: Tween<double>(begin: 1, end: 0.55).animate(under),
            child: ScaleTransition(scale: Tween<double>(begin: 1, end: 0.97).animate(under), child: child),
          ),
        ),
      ),
    );
  }
}

/// All 7 Material 3 dynamic seed themes matching the reference app:
/// Blue, Sakura, Forest, Lemonade, Vapour Wave, Nightfall, Cocoa.
enum NexusSeedTheme {
  blue('Monsoon', Color(0xFF4E7396)),
  sakura('Rosewood', Color(0xFFA9677A)),
  forest('Sage', Color(0xFF6F8F72)),
  lime('Saffron milk', Color(0xFFB99355)),
  vapourWave('Lagoon', Color(0xFF4C8C8A)),
  nightfall('Iris dusk', Color(0xFF6E6A9E)),
  cocoa('Clay', Color(0xFFB07259)),
  /// Hidden: only offered after the secret gesture has been found.
  hokage('Ember', Color(0xFFAB6B49));

  const NexusSeedTheme(this.displayName, this.seedColor);

  final String displayName;
  final Color seedColor;

  static NexusSeedTheme fromName(String? name) {
    if (name == null) return NexusSeedTheme.blue;
    return NexusSeedTheme.values.firstWhere(
      (theme) => theme.name == name,
      orElse: () => NexusSeedTheme.blue,
    );
  }
}

/// AppPalette provides unified, responsive color tokens that dynamically adapt
/// to the active Material 3 seed theme, Dark Mode, and AMOLED Mode.
class AppPalette {
  final Color paper;
  final Color surface;
  final Color soft;
  final Color line;
  final Color ink;
  final Color inkSoft;
  final Color inkMuted;
  final Color navy;
  final Color blue;
  final Color green;
  final Color orange;
  final Color red;
  final bool isDark;

  const AppPalette({
    required this.paper,
    required this.surface,
    required this.soft,
    required this.line,
    required this.ink,
    required this.inkSoft,
    required this.inkMuted,
    required this.navy,
    required this.blue,
    required this.green,
    required this.orange,
    required this.red,
    required this.isDark,
  });

  /// Default Light Palette
  static const light = AppPalette(
    paper: Color(0xFFF8F9FC),
    surface: Color(0xFFFFFFFF),
    soft: Color(0xFFEEF1F7),
    line: Color(0xFFE0E5EE),
    ink: Color(0xFF17202A),
    inkSoft: Color(0xFF47525E),
    inkMuted: Color(0xFF68737E),
    navy: Color(0xFF395A85),
    blue: Color(0xFF5876B8),
    green: Color(0xFF378167),
    orange: Color(0xFFBE8369),
    red: Color(0xFFB65B55),
    isDark: false,
  );

  /// Default Dark Palette
  static const dark = AppPalette(
    paper: Color(0xFF0E131B),
    surface: Color(0xFF171E29),
    soft: Color(0xFF202938),
    line: Color(0xFF2A3649),
    ink: Color(0xFFF8FAFC),
    inkSoft: Color(0xFFB4C3D6),
    inkMuted: Color(0xFF8496AE),
    navy: Color(0xFF86A6CB),
    blue: Color(0xFF86A5CB),
    green: Color(0xFF3C8D72),
    orange: Color(0xFFC39874),
    red: Color(0xFFC27171),
    isDark: true,
  );

  /// Dynamically derives the palette from the active Theme's ColorScheme and AMOLED mode
  static AppPalette of(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isAmoled = isDark && theme.scaffoldBackgroundColor == Colors.black;
    return AppPalette(
      paper: isAmoled ? Colors.black : cs.surface,
      surface: isAmoled
          ? const Color(0xFF121212)
          : (isDark ? cs.surfaceContainer : cs.surfaceContainerLow),
      soft: isAmoled ? const Color(0xFF1C1C1E) : cs.surfaceContainerHigh,
      line: cs.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.65),
      ink: cs.onSurface,
      inkSoft: cs.onSurfaceVariant,
      inkMuted: cs.outline,
      navy: cs.primary,
      blue: cs.primary,
      green: isDark ? const Color(0xFF3C8D72) : const Color(0xFF378167),
      orange: isDark ? const Color(0xFFC39874) : const Color(0xFFBE8369),
      red: cs.error,
      isDark: isDark,
    );
  }

  // Convenient aliases
  Color get background => paper;
  Color get muted => inkMuted;
  Color get cream => soft;
  Color get success => green;
  Color get warning => orange;
  Color get danger => red;
  Color get info => blue;
  Color get onNavy => isDark ? const Color(0xFF0F172A) : Colors.white;
  Color get heroBg => isDark ? surface : navy;
  Color get buttonBg => blue;

  // Surface Hierarchy
  Color get surfaceSubtle => soft;
  Color get surfaceElevated => surface;

  // Academic status colors
  Color get attendanceSafe => green;
  Color get attendanceWarning => orange;
  Color get attendanceCritical => red;

  Color attendanceColor(double percentage) {
    if (percentage >= 85.0) return green;
    if (percentage >= 75.0) return blue;
    if (percentage >= 65.0) return orange;
    return red;
  }

  // Shadows
  List<BoxShadow> get cardShadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.04),
          blurRadius: 10,
          offset: const Offset(0, 2),
        ),
      ];

  List<BoxShadow> get elevatedShadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.08),
          blurRadius: 20,
          offset: const Offset(0, 6),
        ),
      ];

  // Motion Presets
  static const Duration fastDuration = Duration(milliseconds: 140);
  static const Duration normalDuration = Duration(milliseconds: 220);
  static const Duration smoothDuration = Duration(milliseconds: 360);
  static const Curve springCurve = Curves.easeOutCubic;
  static const Curve bounceCurve = Curves.elasticOut;
}

class AppTheme {
  // ───────────────────────────────────────────────────────────────────────────
  // Backward compatibility static color getters
  // ───────────────────────────────────────────────────────────────────────────

  static const Color background = Color(0xFFF4F2ED);
  static const Color surface = Color(0xFFFFFEFB);
  static const Color surfaceLight = Color(0xFFF8F7F3);
  static const Color surfaceElevated = Color(0xFFFFFFFF);

  static const Color ink = Color(0xFF17202A);
  static const Color navy = Color(0xFF172B4D);
  static const Color muted = Color(0xFF6E7681);
  static const Color mutedLight = Color(0xFF98A0AA);

  static const Color cardBorder = Color(0xFFE2DED5);
  static const Color cardBorderLight = Color(0xFFEAE7E0);

  static const Color primary = Color(0xFF607BBB);
  static const Color primaryAccent = Color(0xFF607BBB);
  static const Color cyanAccent = Color(0xFF607BBB);

  static const Color emeraldAccent = Color(0xFF378167);
  static const Color amberAccent = Color(0xFFBE8369);
  static const Color roseAccent = Color(0xFFB65B55);
  static const Color purpleAccent = Color(0xFF172B4D);

  static const Color success = Color(0xFF378167);
  static const Color warning = Color(0xFFBE8369);
  static const Color error = Color(0xFFB65B55);

  static const LinearGradient primaryGradient = LinearGradient(
    colors: [primary, primary],
  );

  static const LinearGradient cardGradient = LinearGradient(
    colors: [surface, surface],
  );

  static const LinearGradient heroGradient = LinearGradient(
    colors: [navy, navy],
  );

  static const LinearGradient accentGradient = LinearGradient(
    colors: [primary, primary],
  );

  static const LinearGradient glassHighlight = LinearGradient(
    colors: [Colors.transparent, Colors.transparent],
  );

  static List<BoxShadow> get primaryGlow => [
        BoxShadow(
          color: primary.withValues(alpha: 0.08),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ];

  static List<BoxShadow> get cardShadow => [
        BoxShadow(
          color: ink.withValues(alpha: 0.05),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ];

  static List<BoxShadow> get cyanGlow => primaryGlow;

  /// Bricolage Grotesque for headings, DM Sans for everything you read.
  static TextTheme _nexusTextTheme(TextTheme base, Color color) {
    final body = GoogleFonts.dmSansTextTheme(base).apply(bodyColor: color, displayColor: color);
    TextStyle? head(TextStyle? s) => GoogleFonts.bricolageGrotesque(textStyle: s, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: color);
    return body.copyWith(
      displayLarge: head(body.displayLarge),
      displayMedium: head(body.displayMedium),
      displaySmall: head(body.displaySmall),
      headlineLarge: head(body.headlineLarge),
      headlineMedium: head(body.headlineMedium),
      headlineSmall: head(body.headlineSmall),
      titleLarge: head(body.titleLarge),
    );
  }

  /// Builds a complete Material 3 ThemeData from a [NexusSeedTheme], [isDarkMode], and [isAmoled]
  static ThemeData getThemeData({
    required NexusSeedTheme seedTheme,
    required bool isDarkMode,
    bool isAmoled = false,
  }) {
    final brightness = isDarkMode ? Brightness.dark : Brightness.light;
    final cs = ColorScheme.fromSeed(
      seedColor: seedTheme.seedColor,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      brightness: brightness,
    );

    final base = isDarkMode ? ThemeData.dark(useMaterial3: true) : ThemeData.light(useMaterial3: true);
    final scaffoldBg = (isDarkMode && isAmoled) ? Colors.black : cs.surface;
    final cardBg = (isDarkMode && isAmoled)
        ? const Color(0xFF121212)
        : (isDarkMode ? cs.surfaceContainer : cs.surfaceContainerLow);

    return base.copyWith(
      brightness: brightness,
      colorScheme: cs,
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: NexusPageTransitions(),
        TargetPlatform.iOS: NexusPageTransitions(),
        TargetPlatform.windows: NexusPageTransitions(),
      }),
      scaffoldBackgroundColor: scaffoldBg,
      canvasColor: scaffoldBg,
      primaryColor: cs.primary,
      textTheme: _nexusTextTheme(base.textTheme, cs.onSurface),
      appBarTheme: AppBarTheme(
        titleTextStyle: GoogleFonts.bricolageGrotesque(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: cs.onSurface,
          letterSpacing: -0.5,
        ),
        backgroundColor: scaffoldBg,
        foregroundColor: cs.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: cs.onSurface),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), minimumSize: const Size(0, 46)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
      ),
      chipTheme: base.chipTheme.copyWith(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
      sliderTheme: base.sliderTheme.copyWith(trackHeight: 5),
      dialogTheme: DialogThemeData(backgroundColor: cardBg, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
      popupMenuTheme: PopupMenuThemeData(color: cardBg, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
      cardTheme: CardThemeData(
        color: cardBg,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: cs.outlineVariant.withValues(alpha: isDarkMode ? 0.35 : 0.5),
            width: 1,
          ),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: cs.outlineVariant.withValues(alpha: isDarkMode ? 0.45 : 0.65),
        thickness: 1,
        space: 1,
      ),
      iconTheme: IconThemeData(
        color: cs.onSurface,
        size: 22,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardBg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: cs.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: cs.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: cs.primary, width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: cs.primary,
          foregroundColor: cs.onPrimary,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cardBg,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: cardBg,
        elevation: 8,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
    );
  }

  static final ThemeData lightTheme = getThemeData(
    seedTheme: NexusSeedTheme.blue,
    isDarkMode: false,
  );

  static final ThemeData darkTheme = getThemeData(
    seedTheme: NexusSeedTheme.blue,
    isDarkMode: true,
  );

  static ThemeData get appTheme => lightTheme;
}
