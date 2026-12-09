import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/screens/attendance_planner_screen.dart';
import 'package:vitap_nexus_app/widgets/attendance_summary.dart';

void main() {
  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(360, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Future<void> run(WidgetTester t) async {
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 60));
    }
  }

  testWidgets('the tank shows the bunks in hand and follows the counters', (t) async {
    phone(t);
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: AttendanceSummary(attended: 18, total: 20, percentage: 90))));
    await run(t);
    expect(find.text('4 bunks in the bank'), findsOneWidget);
    expect(find.byIcon(Icons.favorite_rounded), findsNWidgets(4));
    for (var i = 0; i < 5; i++) {
      await t.tap(find.byTooltip('More Skip'));
      await t.pump();
    }
    await run(t);
    expect(find.text('Attend 3 in a row to escape'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('picking a day on the calendar shows what it costs', (t) async {
    phone(t);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: LeavePlanner(
          today: DateTime(2026, 12, 7),
          calendar: const {},
          timetable: const {
            'Wednesday': [
              {'course_code': 'CSE1', 'slot': 'A1', 'course_type': 'ETH', 'start_time': '09:00', 'end_time': '09:50'}
            ]
          },
          attendance: const [
            {'course_code': 'CSE1', 'course_slot': 'A1', 'course_type': 'ETH', 'course_name': 'Code', 'attended_classes': '15', 'total_classes': '20'}
          ],
        ),
      ),
    ));
    await t.pumpAndSettle();
    await t.tap(find.text('9'));
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView), const Offset(0, -300));
    await t.pumpAndSettle();
    expect(find.text('1 subject falls below 75%'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
