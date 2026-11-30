import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/utils/academic_report.dart';
import 'package:vitap_nexus_app/utils/grade_planner.dart';

AcademicReport report(List<(String, double, String, String)> rows) => AcademicReport.build({
      'courses': [
        for (final r in rows)
          {'course_code': r.$1, 'course_title': r.$1, 'credits': '${r.$2}', 'grade': r.$3, 'exam_month': r.$4},
      ],
    });

void main() {
  // 4A + 4B + 3S + 3A + 2C = 139 points over 16 credits = 8.6875
  final base = report([
    ('CSE1001', 4, 'A', 'Jan-2025'),
    ('MAT1001', 4, 'B', 'Jan-2025'),
    ('PHY1001', 3, 'S', 'May-2025'),
    ('CSE1002', 3, 'A', 'May-2025'),
    ('ENG1001', 2, 'C', 'May-2025'),
  ]);

  double points(List<SuggestedGrade> mix) => mix.fold(0.0, (s, m) => s + m.course.credits * kGradePoints[m.grade]!);

  test('current CGPA is credit-weighted', () {
    expect(currentCgpa(base), closeTo(139 / 16, 1e-9));
  });

  group('reach a target', () {
    final six = evenCourses(6, 22); // 4,4,4,4,3,3
    test('splits credits evenly', () {
      expect(six.map((c) => c.credits), [4, 4, 4, 4, 3, 3]);
      expect(evenCourses(0, 20), isEmpty);
    });

    test('a reachable target gets a mix that really reaches it', () {
      final plan = planForTarget(base, 9.0, six);
      expect(plan.status, PlanStatus.reachable);
      expect(plan.neededAverage, closeTo(203 / 22, 1e-9));
      expect(plan.sameGrade, 'S');
      final cgpa = (139 + points(plan.mix)) / (16 + 22);
      expect(cgpa, greaterThanOrEqualTo(9.0 - 1e-9));
      // and it is not wasteful: dropping one S to an A would fall short
      expect(plan.creditsByGrade['S'], 8);
      expect(plan.creditsByGrade['A'], 14);
    });

    test('a middling target needs only a B or so', () {
      final plan = planForTarget(base, 8.0, six);
      expect(plan.status, PlanStatus.reachable);
      expect(plan.sameGrade, 'B');
      expect((139 + points(plan.mix)) / 38, greaterThanOrEqualTo(8.0 - 1e-9));
    });

    test('an out-of-reach target says so and reports the best possible CGPA', () {
      final plan = planForTarget(base, 9.5, six);
      expect(plan.status, PlanStatus.outOfReach);
      expect(plan.best, closeTo((139 + 220) / 38, 1e-9));
      expect(plan.sameGrade, isNull);
    });

    test('a target already safe needs only passes', () {
      final plan = planForTarget(base, 5.0, six);
      expect(plan.status, PlanStatus.safe);
      expect(plan.mix.every((m) => m.grade == 'E'), isTrue);
    });

    test('an exact grade boundary uses that one grade', () {
      // 139 + 22*9 = 337 over 38 = 8.868...; asking for exactly that needs an A in everything
      final plan = planForTarget(base, 337 / 38, six);
      expect(plan.status, PlanStatus.reachable);
      expect(plan.mix.every((m) => m.grade == 'A'), isTrue);
    });

    test('nothing to plan without upcoming credits or history', () {
      expect(planForTarget(base, 9, const []).status, PlanStatus.nothingToPlan);
      expect(planForTarget(report([]), 9, six).status, PlanStatus.nothingToPlan);
    });
  });


  group('starts from the CGPA VTOP reports', () {
    // Same courses as `base` (computed 8.6875 over 16 credits) but VTOP says 8.40.
    final vtop = AcademicReport.build({
      'cgpa': '8.40',
      'credits_earned': '16',
      'courses': [
        for (final r in [
          ('CSE1001', 4.0, 'A', 'Jan-2025'),
          ('MAT1001', 4.0, 'B', 'Jan-2025'),
          ('PHY1001', 3.0, 'S', 'May-2025'),
          ('CSE1002', 3.0, 'A', 'May-2025'),
          ('ENG1001', 2.0, 'C', 'May-2025'),
        ])
          {'course_code': r.$1, 'course_title': r.$1, 'credits': '${r.$2}', 'grade': r.$3, 'exam_month': r.$4},
      ],
    });

    test('the current CGPA is the reported one', () {
      expect(currentCgpa(vtop), closeTo(8.40, 1e-9));
    });

    test('a plan is worked out from the reported CGPA', () {
      final six = evenCourses(6, 22);
      final plan = planForTarget(vtop, 9.0, six);
      // points so far = 8.40 * 16 = 134.4, so 9.0 over 38 credits needs 207.6 more
      expect(plan.neededAverage, closeTo((9.0 * 38 - 8.40 * 16) / 22, 1e-9));
      expect(plan.current, closeTo(8.40, 1e-9));
    });

    test('retake gains start from the reported CGPA too', () {
      final out = retakeOptions(vtop, ifGrade: 'A');
      expect(out.first.cgpaAfter - 8.40, closeTo(out.first.gain, 1e-9));
    });

    test('with no reported CGPA the courses decide', () {
      expect(currentCgpa(base), closeTo(139 / 16, 1e-9));
    });
  });

  group('retakes', () {
    final r = report([
      ('CSE1001', 4, 'B', 'Jan-2025'),
      ('MAT1001', 3, 'C', 'Jan-2025'),
      ('PHY1001', 3, 'S', 'May-2025'),
      ('CSE1002', 3, 'A', 'May-2025'),
      ('ENG1001', 3, 'A', 'May-2025'),
    ]);

    test('ranks by CGPA gain and skips courses already at or above the new grade', () {
      final out = retakeOptions(r, ifGrade: 'A');
      expect(out.map((o) => o.course.code), ['MAT1001', 'CSE1001']);
      final total = 4 * 8 + 3 * 7 + 3 * 10 + 3 * 9 + 3 * 9; // 137
      expect(out.first.gain, closeTo(((9 - 7) * 3) / 16, 1e-9));
      expect(out.first.cgpaAfter, closeTo((total + 6) / 16, 1e-9));
    });

    test('several retakes together add up', () {
      final after = cgpaAfterRetakes(r, {'MAT1001', 'CSE1001'}, ifGrade: 'A');
      expect(after, closeTo((137 + 6 + 4) / 16, 1e-9));
    });

    test('a retake counts only the latest attempt, so an F can be repaired', () {
      final withF = report([
        ('CSE1001', 4, 'F', 'Jan-2025'),
        ('MAT1001', 4, 'A', 'Jan-2025'),
      ]);
      final out = retakeOptions(withF, ifGrade: 'B');
      expect(out.single.course.code, 'CSE1001');
      expect(out.single.cgpaAfter, closeTo((8 * 4 + 9 * 4) / 8, 1e-9));
    });

    test('a course taken twice is judged on its latest attempt', () {
      final twice = report([
        ('CSE1001', 4, 'F', 'Jan-2025'),
        ('CSE1001', 4, 'A', 'Nov-2025'),
      ]);
      expect(retakeOptions(twice, ifGrade: 'S').single.course.grade, 'A');
      expect(currentCgpa(twice), 9.0);
    });
  });
}
