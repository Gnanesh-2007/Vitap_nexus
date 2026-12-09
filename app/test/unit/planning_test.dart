import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/utils/leave_plan.dart';
import 'package:vitap_nexus_app/utils/planning.dart';

void main() {
  test('attendance after skipping or attending', () {
    expect(attendanceAfter(15, 20, 5, attend: false), 60);
    expect(attendanceAfter(15, 20, 5, attend: true), 80);
    expect(attendanceAfter(0, 0, 0, attend: true), 0);
  });

  test('a target counts only what has been marked', () {
    final t = MarkTarget.from([
      {'weightage': '15', 'weightage_mark': '12'},
      {'weightage': '15', 'weightage_mark': '9'},
      {'weightage': '40', 'weightage_mark': ''},
    ]);
    expect(t.earned, 21);
    expect(t.left, 70);
    expect(t.need(80), 59);
    expect(t.reachable(80), true);
    expect(t.reachable(95), false);
  });

  test('a leave counts the classes on those weekdays, theory and lab apart', () {
    Map<String, String> c(String slot, String type) => {'course_code': 'CSE1', 'slot': slot, 'course_type': type, 'start_time': '09:00', 'end_time': '09:50'};
    final timetable = {
      'Monday': [c('A1', 'ETH')],
      'Tuesday': [c('A1', 'ETH'), c('L1', 'ELA')],
    };
    final attendance = [
      {'course_code': 'CSE1', 'course_slot': 'A1', 'course_type': 'ETH', 'course_name': 'Code', 'attended_classes': '15', 'total_classes': '19'},
      {'course_code': 'CSE1', 'course_slot': 'L1', 'course_type': 'ELA', 'course_name': 'Code', 'attended_classes': '10', 'total_classes': '10'},
    ];
    // 7 and 8 Dec 2026 are a Monday and a Tuesday
    final out = leaveImpact(timetable, attendance, daysBetween(DateTime(2026, 12, 7), DateTime(2026, 12, 8)));
    expect(out.map((i) => (i.name, i.missed)), [('Code', 2), ('Code (lab)', 1)]);
    expect(out.first.drops, true);
    expect(out.last.drops, false);
  });

  test('the VTOP calendar decides: holidays cost nothing, a Saturday can run Monday', () {
    final calendar = calendarDays({
      'semester_id': 'AP1',
      'days': [
        {'date': '2026-12-07', 'events': [{'description': 'Holiday', 'label': 'Festival'}]},
        {'date': '2026-12-08', 'events': [{'description': 'No Instructional Day', 'label': 'No Instructional Day'}]},
        {'date': '2026-12-12', 'events': [{'description': 'Instructional Day - Monday Day Order', 'label': 'WorkingDay'}]},
      ],
    });
    expect(dayInfo(calendar, DateTime(2026, 12, 7)).follows, null);
    expect(dayInfo(calendar, DateTime(2026, 12, 7)).why, 'Festival');
    expect(dayInfo(calendar, DateTime(2026, 12, 8)).follows, null);
    expect(dayInfo(calendar, DateTime(2026, 12, 12)).follows, 'Monday');
    expect(dayInfo(calendar, DateTime(2026, 12, 9)).known, false);
    // a made-up calendar (no semester id) is never trusted
    expect(calendarDays({'days': [{'date': '2026-12-07', 'events': [{'label': 'Holiday'}]}]}), isEmpty);
  });

  test('a made-up or other-semester calendar is not accepted', () {
    final day = [{'date': '2026-12-07', 'events': []}];
    expect(isVtopCalendar({'semester_id': 'AP1', 'days': day}, 'AP1'), true);
    expect(isVtopCalendar({'semester_id': 'AP1', 'days': day}, 'AP2'), false);
    expect(isVtopCalendar({'days': day, 'months': []}, 'AP1'), false);
  });
}
