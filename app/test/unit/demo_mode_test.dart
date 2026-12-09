import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/services/demo_data.dart';
import 'package:vitap_nexus_app/utils/credits.dart';
import 'package:vitap_nexus_app/utils/leave_plan.dart';
import 'package:vitap_nexus_app/utils/vtop_helpers.dart';

void main() {
  final now = DateTime(2026, 12, 9);

  test('the sample data works with the real screens\' logic', () {
    final timetable = DemoData.timetable();
    expect(VtopHelpers.getClassesForDay(timetable, 'Monday'), hasLength(3));
    final impact = leaveImpact(timetable, DemoData.attendance(), [DateTime(2026, 12, 14), DateTime(2026, 12, 15)],
        calendarDays(DemoData.calendar(now)));
    expect(impact, isNotEmpty);
    expect(overall(CreditRow.parse(DemoData.credits())).earned, 91);
    expect(isVtopCalendar(DemoData.calendar(now), DemoData.semesterId), true);
  });

  test('anything not sampled is refused, never sent to VTOP', () {
    expect(() => DemoData.answer('/student/submit_general_outing'), throwsException);
    expect(DemoData.isDemo(' demo '), true);
    expect(DemoData.isDemo('24BCE0000'), false);
  });
}
