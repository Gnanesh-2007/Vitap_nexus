import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/screens/app_pages.dart';
import 'package:vitap_nexus_app/utils/app_info.dart';

void main() {
  test('the version shown in the app is the one being built', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('version: ${AppInfo.version}+'));
    expect(AppInfo.changes.first.version, AppInfo.version);
  });

  testWidgets('every information page fits a small phone', (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final page in const [HelpPage(), FaqPage(), PrivacyPage(), WhatsNewPage(), AboutPage()]) {
      await t.pumpWidget(MaterialApp(key: UniqueKey(), home: page));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: '$page');
    }
    await t.pumpWidget(MaterialApp(key: UniqueKey(), home: const FaqPage()));
    await t.tap(find.text('Is my password safe?'));
    await t.pumpAndSettle();
    expect(find.textContaining('secure storage'), findsOneWidget);
  });
}
