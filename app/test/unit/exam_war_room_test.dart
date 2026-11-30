import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitap_nexus_app/providers/vtop_providers.dart';
import 'package:vitap_nexus_app/screens/exam_war_room_screen.dart';
import 'package:vitap_nexus_app/screens/focus_timer_screen.dart';
import 'package:vitap_nexus_app/services/storage_service.dart';
import 'package:vitap_nexus_app/services/war_room_store.dart';

String _d(int plus) => DateFormat('dd-MMM-yyyy', 'en_US').format(DateTime.now().add(Duration(days: plus)));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the war room shows the next exam, today\'s focus blocks and subjects', (t) async {
    SharedPreferences.setMockInitialValues({});
    StorageService.calmMode.value = true; // no moving background in tests
    t.view.physicalSize = const Size(1000, 3000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final exams = [
      {
        'exam_type': 'CAT 2',
        'subjects': [
          {'course_code': 'CSE1', 'course_name': 'Operating Systems', 'exam_date': _d(4)},
          {'course_code': 'MAT1', 'course_name': 'Calculus', 'exam_date': _d(7)},
        ],
      },
    ];
    final marks = [
      {'course_code': 'MAT1', 'details': [{'weightage': '20', 'weightage_mark': '5'}]},
    ];
    await t.pumpWidget(ProviderScope(
      overrides: [
        examScheduleProvider.overrideWith((ref) async => exams),
        marksProvider.overrideWith((ref) async => marks),
      ],
      child: const MaterialApp(home: ExamWarRoomScreen()),
    ));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('War room'), findsOneWidget);
    expect(find.textContaining('Operating Systems in 4 days'), findsOneWidget);
    expect(find.text('Focus'), findsWidgets);
    expect(find.text('Needs work'), findsOneWidget); // Calculus: 5 of 20
    expect(t.takeException(), isNull);
  });

  testWidgets('the focus timer returns the minutes when stopped', (t) async {
    int? result;
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () async => result = await Navigator.of(c).push<int>(MaterialPageRoute(builder: (_) => const FocusTimerScreen(subject: 'Calculus', minutes: 25))),
          child: const Text('go'),
        ),
      ),
    ));
    await t.tap(find.text('go'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 700));
    expect(find.text('Calculus'), findsOneWidget);
    expect(find.textContaining('24:'), findsOneWidget);
    await t.tap(find.textContaining('Stop and keep'));
    await t.pumpAndSettle();
    expect(result, 0);
  });

  test('focus minutes add up per day and topics survive a restart', () async {
    SharedPreferences.setMockInitialValues({});
    final day = DateTime(2026, 12, 1);
    await WarRoomStore.addFocus(20, now: day);
    final f = await WarRoomStore.addFocus(15, now: day);
    expect(f['2026-12-01'], 35);
    await WarRoomStore.saveTopics('CSE1', [const WarTopic('Deadlocks'), const WarTopic('Paging', done: true)]);
    final back = await WarRoomStore.loadTopics();
    expect(back['CSE1']!.map((e) => e.title), ['Deadlocks', 'Paging']);
    expect(back['CSE1']![1].done, isTrue);
    expect(WarRoomStore.pending(back)['CSE1'], ['Deadlocks']);
  });
}
