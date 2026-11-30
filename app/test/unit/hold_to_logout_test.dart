import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/screens/profile_screen.dart';
import 'package:vitap_nexus_app/theme/app_theme.dart';

/// Logging out must need a deliberate hold: a tap or a short press does nothing.
void main() {
  Future<int> pump(WidgetTester t, Future<void> Function(Finder) act) async {
    var calls = 0;
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.getThemeData(seedTheme: NexusSeedTheme.blue, isDarkMode: true),
      home: Scaffold(body: Center(child: HoldToLogout(onConfirmed: () async => calls++))),
    ));
    await act(find.byType(HoldToLogout));
    return calls;
  }

  testWidgets('a quick tap does not log out', (t) async {
    final calls = await pump(t, (f) async {
      await t.tap(f);
      await t.pump(const Duration(seconds: 2));
    });
    expect(calls, 0);
    await t.pumpAndSettle(const Duration(seconds: 4));
  });

  testWidgets('letting go early does not log out', (t) async {
    final calls = await pump(t, (f) async {
      final g = await t.startGesture(t.getCenter(f));
      for (var i = 0; i < 14; i++) {
        await t.pump(const Duration(milliseconds: 50)); // 700 ms: well short of the full hold
      }
      await g.up();
      for (var i = 0; i < 40; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    });
    expect(calls, 0);
  });

  testWidgets('holding all the way logs out once', (t) async {
    final calls = await pump(t, (f) async {
      final g = await t.startGesture(t.getCenter(f));
      for (var i = 0; i < 32; i++) {
        await t.pump(const Duration(milliseconds: 50)); // 1.6 s: past the full hold
      }
      await g.up();
      await t.pump(const Duration(seconds: 1));
    });
    expect(calls, 1);
  });
}
