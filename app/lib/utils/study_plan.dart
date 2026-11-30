/// The exam war room's brain: turns exam dates, weak subjects and topic lists into a
/// day-by-day study plan, and keeps the streak maths. Pure Dart, no Flutter.
library;

import 'dart:math' as math;

class StudyExam {
  final String code;
  final String name;
  final DateTime date; // date only
  final String type; // CAT 1, FAT ...
  const StudyExam({required this.code, required this.name, required this.date, this.type = ''});
}

class PlannedSession {
  final String code;
  final String name;
  final int minutes;

  /// The topic to cover in this session, or null for general study.
  final String? topic;
  final bool revision; // the last day before the exam
  const PlannedSession({required this.code, required this.name, required this.minutes, this.topic, this.revision = false});
}

class PlanDay {
  final DateTime day;
  final List<PlannedSession> sessions;

  /// Exams happening on this very day.
  final List<StudyExam> exams;
  const PlanDay(this.day, this.sessions, this.exams);

  int get minutes => sessions.fold(0, (a, s) => a + s.minutes);
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// "2026-11-26", used as a key for per-day records.
String dayKey(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// How much extra time a subject gets for being weak. [strength] is 0 (struggling) to 1 (comfortable);
/// unknown strength is treated as middle of the road.
double weakness(double? strength) => 1 + (1 - (strength ?? 0.5).clamp(0.0, 1.0)) * 1.5;

/// Builds the plan from [today] until the day of the last exam.
///
///  * Each day's study time ([dailyMinutes]) is shared between the subjects that still have an
///    exam coming, in proportion to how weak the subject is and how close its exam is.
///  * A subject is not studied on or after its own exam day.
///  * The last day before an exam is revision.
///  * Pending [topics] are spread, in order, over that subject's study days.
List<PlanDay> buildPlan({
  required List<StudyExam> exams,
  required DateTime today,
  int dailyMinutes = 180,
  Map<String, double> strength = const {},
  Map<String, List<String>> topics = const {},
  int blockMinutes = 30,
}) {
  final start = dateOnly(today);
  final upcoming = [for (final e in exams) if (!dateOnly(e.date).isBefore(start)) e]..sort((a, b) => a.date.compareTo(b.date));
  if (upcoming.isEmpty) return const [];
  final last = dateOnly(upcoming.last.date);

  // 1. how many blocks each subject gets on each day
  final blocksPerDay = <DateTime, Map<StudyExam, int>>{};
  final totalBlocks = math.max(1, dailyMinutes ~/ blockMinutes);
  for (var day = start; !day.isAfter(last); day = day.add(const Duration(days: 1))) {
    final live = [for (final e in upcoming) if (day.isBefore(dateOnly(e.date))) e];
    if (live.isEmpty) continue;
    final weights = <StudyExam, double>{};
    for (final e in live) {
      final left = dateOnly(e.date).difference(day).inDays; // 1 = exam tomorrow
      final urgency = 1 + 3 / left; // closer exam pulls more time
      weights[e] = weakness(strength[e.code]) * urgency;
    }
    final sum = weights.values.fold(0.0, (a, b) => a + b);
    // largest-remainder split so the blocks add up exactly
    final exact = {for (final e in live) e: weights[e]! / sum * totalBlocks};
    final given = {for (final e in live) e: exact[e]!.floor()};
    var left = totalBlocks - given.values.fold(0, (a, b) => a + b);
    final byRemainder = live.toList()..sort((a, b) => (exact[b]! - given[b]!).compareTo(exact[a]! - given[a]!));
    for (var i = 0; left > 0; i = (i + 1) % byRemainder.length, left--) {
      given[byRemainder[i]] = given[byRemainder[i]]! + 1;
    }
    blocksPerDay[day] = {for (final e in live) if (given[e]! > 0) e: given[e]!};
  }

  // 2. list each subject's study days so topics can be spread over them
  final studyDays = <StudyExam, List<DateTime>>{};
  for (final entry in blocksPerDay.entries) {
    for (final e in entry.value.keys) {
      (studyDays[e] ??= []).add(entry.key);
    }
  }

  // 3. write the days out
  final out = <PlanDay>[];
  for (var day = start; !day.isAfter(last); day = day.add(const Duration(days: 1))) {
    final sessions = <PlannedSession>[];
    for (final e in (blocksPerDay[day]?.keys ?? const <StudyExam>[])) {
      final days = studyDays[e]!;
      final idx = days.indexOf(day);
      final isRevision = dateOnly(e.date).difference(day).inDays == 1 && days.length > 1;
      final list = topics[e.code] ?? const [];
      String? topic;
      if (isRevision) {
        topic = 'Revise everything';
      } else if (list.isNotEmpty) {
        final slots = math.max(1, days.length - (days.length > 1 ? 1 : 0)); // keep the last day for revision
        final per = (list.length / slots).ceil();
        final from = math.min(idx * per, list.length);
        final to = math.min(from + per, list.length);
        if (from < to) topic = list.sublist(from, to).join(', ');
      }
      sessions.add(PlannedSession(
        code: e.code,
        name: e.name,
        minutes: blocksPerDay[day]![e]! * blockMinutes,
        topic: topic,
        revision: isRevision,
      ));
    }
    sessions.sort((a, b) => b.minutes.compareTo(a.minutes));
    out.add(PlanDay(day, sessions, [for (final e in upcoming) if (dateOnly(e.date) == day) e]));
  }
  return out;
}

/// Days in a row (ending today, or yesterday if today is not done yet) with enough focus time.
int computeStreak(Map<String, int> focusMinutesByDay, DateTime today, {int minMinutes = 15}) {
  var day = dateOnly(today);
  bool done(DateTime d) => (focusMinutesByDay[dayKey(d)] ?? 0) >= minMinutes;
  if (!done(day)) day = day.subtract(const Duration(days: 1));
  var n = 0;
  while (done(day)) {
    n++;
    day = day.subtract(const Duration(days: 1));
  }
  return n;
}

/// Which subjects look weakest: ratio of marks earned to marks assessed, by course code.
/// Courses with nothing assessed yet are left out (they count as "unknown").
Map<String, double> strengthFromMarks(List<dynamic> marks) {
  final out = <String, double>{};
  for (final c in marks) {
    if (c is! Map) continue;
    final code = (c['course_code'] ?? '').toString().trim();
    if (code.isEmpty) continue;
    double earned = 0, max = 0;
    for (final d in (c['details'] as List? ?? const [])) {
      if (d is Map) {
        earned += double.tryParse((d['weightage_mark'] ?? '').toString()) ?? 0;
        max += double.tryParse((d['weightage'] ?? '').toString()) ?? 0;
      }
    }
    if (max > 0) out[code] = (earned / max).clamp(0.0, 1.0);
  }
  return out;
}

/// Splits what the person pasted into topics: one per line, bullets and numbers removed.
List<String> parseTopics(String raw) {
  final out = <String>[];
  for (final line in raw.split(RegExp(r'[\n;]'))) {
    final t = line.replaceFirst(RegExp(r'^\s*(?:[-*•]|\d+[.)])\s*'), '').trim();
    if (t.isNotEmpty) out.add(t);
  }
  return out;
}
