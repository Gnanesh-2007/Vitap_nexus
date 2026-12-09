import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitap_nexus_app/widgets/offline_note.dart';
import 'package:vitap_nexus_app/widgets/skeleton.dart';

void main() {
  testWidgets('the offline line appears only while VTOP cannot be reached', (t) async {
    SharedPreferences.setMockInitialValues({});
    vtopUnreachable.value = false;
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: OfflineNote(cacheKey: 'marks'))));
    expect(find.byIcon(Icons.cloud_off_rounded), findsNothing);
    vtopUnreachable.value = true;
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);
    vtopUnreachable.value = false;
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.cloud_off_rounded), findsNothing);
  });

  testWidgets('placeholders fit a small screen', (t) async {
    t.view.physicalSize = const Size(320, 480);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: SkeletonList())));
    await t.pump(const Duration(milliseconds: 500));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
