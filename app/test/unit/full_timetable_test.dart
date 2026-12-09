import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/screens/full_timetable_screen.dart';

void main() {
  testWidgets('lists each course once and fills the grid', (t) async {
    Map<String, String> c(String slot, String start) => {
          'course_code': 'CSE1008', 'course_name': 'Theory of Computation', 'course_type': 'TH',
          'slot': slot, 'venue': 'G11-CB', 'faculty': 'Teacher', 'start_time': start, 'end_time': '',
        };
    await t.pumpWidget(MaterialApp(
      home: FullTimetableScreen(timetable: {
        'Tuesday': [c('B2', '16:00')],
        'Wednesday': [c('TB2', '17:00')],
      }),
    ));
    expect(find.text('CSE1008 - Theory of Computation'), findsOneWidget);
    expect(find.text('B2+TB2'), findsOneWidget);
    expect(find.text('B2\nCSE1008\nG11-CB'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
  });
}
