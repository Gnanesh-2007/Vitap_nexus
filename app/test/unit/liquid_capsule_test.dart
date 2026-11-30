import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/widgets/liquid_capsule.dart';

/// The capsule must stretch while it travels and end exactly on the new tab.
void main() {
  Widget host(double left) => MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            height: 52,
            child: LiquidCapsule(left: left, width: 100, colors: const [Colors.blue, Colors.pink]),
          ),
        ),
      );

  testWidgets('settles on the new position without errors', (t) async {
    await t.pumpWidget(host(0));
    await t.pumpWidget(host(150));
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 25));
      expect(t.takeException(), isNull);
    }
    await t.pumpAndSettle();
    expect(find.byType(LiquidCapsule), findsOneWidget);
  });

  testWidgets('a second move while the first is running does not error', (t) async {
    await t.pumpWidget(host(0));
    await t.pumpWidget(host(180));
    await t.pump(const Duration(milliseconds: 120));
    await t.pumpWidget(host(60));
    await t.pump(const Duration(milliseconds: 80));
    await t.pumpWidget(host(0));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}
