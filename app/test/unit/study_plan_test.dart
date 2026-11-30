import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/utils/study_plan.dart';

StudyExam exam(String code, DateTime d) => StudyExam(code: code, name: 'Subject $code', date: d);

void main() {
  final today = DateTime(2026, 12, 1);

  test('no exams, no plan', () {
    expect(buildPlan(exams: [], today: today), isEmpty);
    expect(buildPlan(exams: [exam('A', DateTime(2026, 11, 20))], today: today), isEmpty);
  });

  test('every study day uses the full time budget, and exam days drop that subject', () {
    final plan = buildPlan(exams: [exam('A', DateTime(2026, 12, 5)), exam('B', DateTime(2026, 12, 9))], today: today, dailyMinutes: 180);
    expect(plan.length, 9); // 1st .. 9th
    for (final d in plan) {
      final live = d.sessions.map((s) => s.code).toSet();
      if (!d.day.isBefore(DateTime(2026, 12, 5))) expect(live.contains('A'), isFalse, reason: dayKey(d.day));
      if (live.isNotEmpty) expect(d.minutes, 180);
    }
    expect(plan.last.exams.single.code, 'B');
    // nothing left to study on the very last day (the exam day itself)
    expect(plan.last.sessions, isEmpty);
  });

  test('a weaker subject gets more time than a strong one with the same date', () {
    final date = DateTime(2026, 12, 10);
    final plan = buildPlan(
      exams: [exam('WEAK', date), exam('STRONG', date)],
      today: today,
      strength: {'WEAK': 0.2, 'STRONG': 0.95},
    );
    int total(String c) => plan.expand((d) => d.sessions).where((s) => s.code == c).fold(0, (a, s) => a + s.minutes);
    expect(total('WEAK'), greaterThan(total('STRONG')));
  });

  test('the day before an exam is revision', () {
    final plan = buildPlan(exams: [exam('A', DateTime(2026, 12, 6))], today: today);
    final eve = plan.firstWhere((d) => d.day == DateTime(2026, 12, 5));
    expect(eve.sessions.single.revision, isTrue);
    expect(eve.sessions.single.topic, 'Revise everything');
  });

  test('topics are spread in order and none are lost', () {
    final plan = buildPlan(
      exams: [exam('A', DateTime(2026, 12, 7))],
      today: today,
      topics: {'A': ['t1', 't2', 't3', 't4', 't5']},
    );
    final said = plan.expand((d) => d.sessions).map((s) => s.topic).whereType<String>().where((t) => t != 'Revise everything').join(', ').split(', ');
    expect(said, ['t1', 't2', 't3', 't4', 't5']);
  });

  test('streak counts back from today, or from yesterday if today is not done yet', () {
    final focus = {'2026-11-29': 30, '2026-11-30': 20, '2026-12-01': 5};
    expect(computeStreak(focus, today), 2); // today only 5 minutes: counts from yesterday
    focus['2026-12-01'] = 25;
    expect(computeStreak(focus, today), 3);
    expect(computeStreak({'2026-11-20': 60}, today), 0);
  });

  test('strength comes from marks earned against marks assessed', () {
    final s = strengthFromMarks([
      {'course_code': 'CSE1', 'details': [{'weightage': '20', 'weightage_mark': '18'}]},
      {'course_code': 'MAT1', 'details': [{'weightage': '20', 'weightage_mark': '6'}]},
      {'course_code': 'NEW', 'details': []},
    ]);
    expect(s['CSE1'], closeTo(0.9, 1e-9));
    expect(s['MAT1'], closeTo(0.3, 1e-9));
    expect(s.containsKey('NEW'), isFalse);
  });

  test('pasted topics are cleaned up', () {
    expect(parseTopics('1. Deadlocks\n- Paging; * Scheduling\n\n  '), ['Deadlocks', 'Paging', 'Scheduling']);
  });
}
