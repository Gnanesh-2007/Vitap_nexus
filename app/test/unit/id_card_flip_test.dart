import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitap_nexus_app/widgets/id_card_flip.dart';

void main() {
  testWidgets('a sideways swipe turns the pass over, and another turns it back', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: IdCardFlip(
            user: '24BCE0000',
            locate: (_) async => File('no-such-id-card'),
            front: Container(width: 320, height: 380, color: Colors.blue, child: const Text('PASS')),
          ),
        ),
      ),
    ));
    expect(find.text('Add your ID card'), findsNothing);

    // a vertical scroll must not flip it
    await t.fling(find.text('PASS'), const Offset(10, -200), 800);
    await t.pumpAndSettle();
    expect(find.text('Add your ID card'), findsNothing);

    await t.drag(find.byType(IdCardFlip), const Offset(160, 0));
    await t.pumpAndSettle();
    expect(find.text('Add your ID card'), findsOneWidget);

    await t.drag(find.byType(IdCardFlip), const Offset(-160, 0));
    await t.pumpAndSettle();
    expect(find.text('Add your ID card'), findsNothing);
  });
}
