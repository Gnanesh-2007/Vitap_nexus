import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitap_nexus_app/screens/semester_selection_screen.dart';
import 'package:vitap_nexus_app/theme/app_theme.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('opens on the latest semester and follows the tap', (t) async {
    FlutterError.onError = (d) {
      // Missing web fonts are expected in a unit test; anything else is a real error.
      if (!d.exceptionAsString().contains('google_fonts')) FlutterError.presentError(d);
    };
    await t.pumpWidget(ProviderScope(
      child: MaterialApp(
        theme: AppTheme.getThemeData(seedTheme: NexusSeedTheme.blue, isDarkMode: true),
        home: const SemesterSelectionScreen(
          registrationNumber: '24BCE0001',
          password: 'x',
          initialSemesters: [
            {'id': 'A', 'name': 'Winter Semester 2025-26'},
            {'id': 'B', 'name': 'Fall Semester 2025-26'},
            {'id': 'C', 'name': 'Fall Semester 2024-25'},
          ],
        ),
      ),
    ));
    await t.pump(const Duration(seconds: 3));

    // Newest first in the list: the first one is the default.
    expect(find.textContaining('Open Winter'), findsOneWidget);
    expect(find.text('Year 2'), findsOneWidget);
    expect(find.text('Year 1'), findsOneWidget);

    // Tap the Fall card of 2025-26 (the first "Fall").
    await t.tap(find.text('Fall').first);
    await t.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Open Fall'), findsOneWidget);
    expect(find.textContaining('2025–26'), findsWidgets);
  });
}
