import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/utils/exam_next.dart';

void main() {
  test('the soonest exam that has not passed', () {
    final groups = [
      {'exam_type': 'CAT 1', 'subjects': [{'course_name': 'Old', 'exam_date': '01-DEC-2026'}]},
      {'exam_type': 'FAT', 'subjects': [
        {'course_name': 'Later', 'exam_date': '20-DEC-2026', 'seat_number': '9'},
        {'course_name': 'Soon', 'exam_date': '12-DEC-2026', 'venue': 'B-101', 'seat_location': 'R1C2', 'seat_number': '14'},
      ]},
    ];
    final next = nextExam(groups, DateTime(2026, 12, 9, 15))!;
    expect(next.name, 'Soon');
    expect(next.days, 3);
    expect(next.type, 'FAT');
    expect(next.seat, '14');
    expect(nextExam(groups, DateTime(2027, 1, 1)), isNull);
    expect(nextExam([], DateTime(2026, 12, 9)), isNull);
  });
}
