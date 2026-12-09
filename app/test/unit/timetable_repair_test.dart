import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/utils/timetable_repair.dart';

void main() {
  Map<String, dynamic> broken(String code) => {
        'course_code': code, 'course_type': 'TH', 'course_name': '', 'faculty': 'Faculty Not Available', 'venue': '215-CB-ALL',
      };

  test('names and faculty come back from the saved week or from attendance', () {
    final out = repairTimetable(
      {'Wednesday': [broken('FRL1001'), broken('CSE4005'), broken('NEW1')]},
      saved: {'Monday': [{'course_code': 'FRL1001', 'course_type': 'TH', 'course_name': 'Basic French', 'faculty': 'D K'}]},
      attendance: [{'course_code': 'CSE4005', 'course_name': 'Data Mining', 'faculty': 'S J'}],
    );
    final day = out['Wednesday'] as List;
    expect((day[0]['course_name'], day[0]['faculty']), ('Basic French', 'D K'));
    expect((day[1]['course_name'], day[1]['faculty']), ('Data Mining', 'S J'));
    // nothing known: the code stands in for the name, and no scary placeholder
    expect((day[2]['course_name'], day[2]['faculty']), ('NEW1', ''));
    expect(day[0]['venue'], '215-CB-ALL');
  });

  test('what VTOP sent is never overwritten', () {
    final out = repairTimetable(
      {'Monday': [{'course_code': 'A', 'course_name': 'New name', 'faculty': 'New teacher'}]},
      saved: {'Monday': [{'course_code': 'A', 'course_name': 'Old', 'faculty': 'Old'}]},
    );
    expect((out['Monday'] as List).first['faculty'], 'New teacher');
  });
}
