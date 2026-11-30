/// Two questions people ask about their CGPA, answered with plain arithmetic:
///
///  * "What grades do I need next semester to reach X?"  ([planForTarget])
///  * "Which retakes would help me most?"                ([retakeOptions])
///
/// Pure Dart, no Flutter. It follows the rule the rest of the app uses: only the
/// latest attempt of a course counts, and grade points are credit-weighted.
library;

import 'academic_report.dart';

/// Grades a person can aim for, best first, with their points.
const List<({String grade, int points})> kLadder = [
  (grade: 'S', points: 10),
  (grade: 'A', points: 9),
  (grade: 'B', points: 8),
  (grade: 'C', points: 7),
  (grade: 'D', points: 6),
  (grade: 'E', points: 5),
];

/// The graded courses that count towards the CGPA right now.
List<ReportCourse> countedCourses(AcademicReport report) {
  final all = [for (final s in report.semesters) ...s.courses];
  return AcademicReport.latestAttempts(all).where((c) => c.points != null && c.credits > 0).toList();
}

({double points, double credits}) _totals(List<ReportCourse> list) {
  double p = 0, c = 0;
  for (final x in list) {
    p += x.points! * x.credits;
    c += x.credits;
  }
  return (points: p, credits: c);
}

/// Points and credits the plans start from. The credits are the graded courses that count
/// towards the CGPA. When VTOP reports a CGPA, the points are scaled to match it, so a plan
/// starts from the same number the person sees in VTOP and in the rest of the app.
({double points, double credits}) _basis(AcademicReport report) {
  final t = _totals(countedCourses(report));
  final reported = report.cgpa;
  if (t.credits > 0 && reported != null && reported > 0 && reported <= 10) {
    return (points: reported * t.credits, credits: t.credits);
  }
  return t;
}

// ===========================================================================
// 1. Reach a target CGPA
// ===========================================================================

/// A course still to come: only its credits matter for the sums.
class UpcomingCourse {
  final String name;
  final double credits;
  const UpcomingCourse(this.name, this.credits);
}

/// One suggested grade for one upcoming course.
class SuggestedGrade {
  final UpcomingCourse course;
  final String grade;
  const SuggestedGrade(this.course, this.grade);
}

enum PlanStatus {
  /// Nothing to plan with: no upcoming credits, or no grade history yet.
  nothingToPlan,

  /// The target is already met, and passing every upcoming course keeps it that way.
  safe,

  /// Reachable, with the grades in [TargetPlan.mix].
  reachable,

  /// Out of reach even with an S in every upcoming course.
  outOfReach,
}

class TargetPlan {
  final PlanStatus status;
  final double current; // CGPA now
  final double target;
  final double upcomingCredits;

  /// The average grade points needed per credit on the upcoming courses.
  final double neededAverage;

  /// The lowest single grade that, earned in every upcoming course, reaches the target.
  final String? sameGrade;

  /// A concrete set of grades that reaches the target with the least effort.
  final List<SuggestedGrade> mix;

  /// The CGPA with an S in every upcoming course, and with an E (the lowest pass).
  final double best;
  final double lowestPass;

  const TargetPlan({
    required this.status,
    required this.current,
    required this.target,
    required this.upcomingCredits,
    required this.neededAverage,
    required this.sameGrade,
    required this.mix,
    required this.best,
    required this.lowestPass,
  });

  /// How many credits are planned at each suggested grade, best grade first.
  Map<String, double> get creditsByGrade {
    final out = <String, double>{};
    for (final m in mix) {
      out[m.grade] = (out[m.grade] ?? 0) + m.course.credits;
    }
    return out;
  }
}

/// What it takes to move from the current CGPA to [target] by earning grades in [upcoming].
///
/// With C credits and P points so far, and U upcoming credits, reaching `target` needs
/// `target * (C + U) - P` points from the upcoming courses, an average of `needed / U`.
TargetPlan planForTarget(AcademicReport report, double target, List<UpcomingCourse> upcoming) {
  final t = _basis(report);
  final upcomingCredits = upcoming.fold(0.0, (s, c) => s + (c.credits > 0 ? c.credits : 0));
  final usable = upcoming.where((c) => c.credits > 0).toList();

  if (t.credits == 0 || upcomingCredits == 0) {
    return TargetPlan(
      status: PlanStatus.nothingToPlan,
      current: t.credits == 0 ? 0 : t.points / t.credits,
      target: target,
      upcomingCredits: upcomingCredits,
      neededAverage: 0,
      sameGrade: null,
      mix: const [],
      best: 0,
      lowestPass: 0,
    );
  }

  final current = t.points / t.credits;
  final total = t.credits + upcomingCredits;
  final best = (t.points + 10 * upcomingCredits) / total;
  final lowest = (t.points + 5 * upcomingCredits) / total;
  final needed = target * total - t.points;
  final avg = needed / upcomingCredits;

  PlanStatus status;
  if (avg <= 5 + 1e-9) {
    status = PlanStatus.safe;
  } else if (avg > 10 + 1e-9) {
    status = PlanStatus.outOfReach;
  } else {
    status = PlanStatus.reachable;
  }

  // The lowest single grade that is enough on its own.
  String? same;
  for (final g in kLadder.reversed) {
    if (g.points * upcomingCredits >= needed - 1e-9) {
      same = g.grade;
      break;
    }
  }

  // A concrete mix: the two neighbouring grades around the needed average, with the
  // higher one given to the biggest courses first until the points add up.
  final mix = <SuggestedGrade>[];
  final byCredits = [...usable]..sort((a, b) => b.credits.compareTo(a.credits));
  if (status == PlanStatus.safe) {
    for (final c in usable) {
      mix.add(SuggestedGrade(c, 'E'));
    }
  } else if (status == PlanStatus.outOfReach) {
    for (final c in usable) {
      mix.add(SuggestedGrade(c, 'S'));
    }
  } else {
    var lo = kLadder.last;
    var hi = kLadder.first;
    for (var i = 0; i < kLadder.length; i++) {
      if (kLadder[i].points >= avg - 1e-9) hi = kLadder[i]; // the lowest grade at or above avg
    }
    for (final g in kLadder) {
      if (g.points <= avg + 1e-9 && g.points > lo.points) lo = g;
    }
    if (hi.points <= lo.points) lo = hi;
    if (lo.points == hi.points) {
      for (final c in usable) {
        mix.add(SuggestedGrade(c, hi.grade));
      }
    } else {
      final highCredits = (needed - lo.points * upcomingCredits) / (hi.points - lo.points);
      var given = 0.0;
      final high = <UpcomingCourse>{};
      for (final c in byCredits) {
        if (given + 1e-9 >= highCredits) break;
        high.add(c);
        given += c.credits;
      }
      for (final c in usable) {
        mix.add(SuggestedGrade(c, high.contains(c) ? hi.grade : lo.grade));
      }
    }
  }

  return TargetPlan(
    status: status,
    current: current,
    target: target,
    upcomingCredits: upcomingCredits,
    neededAverage: avg,
    sameGrade: same,
    mix: mix,
    best: best,
    lowestPass: lowest,
  );
}

/// Splits [credits] over [count] courses as evenly as whole credits allow: 22 over 6 is 4,4,4,4,3,3.
List<UpcomingCourse> evenCourses(int count, int credits) {
  if (count <= 0 || credits <= 0) return const [];
  final base = credits ~/ count;
  final extra = credits % count;
  return [for (var i = 0; i < count; i++) UpcomingCourse('Course ${i + 1}', (base + (i < extra ? 1 : 0)).toDouble())];
}

// ===========================================================================
// 2. Retakes
// ===========================================================================

class RetakeOption {
  final ReportCourse course;
  final double cgpaAfter; // if this course alone is retaken and the grade is earned
  final double gain;
  const RetakeOption(this.course, this.cgpaAfter, this.gain);
}

/// Courses worth retaking, biggest CGPA gain first, assuming [ifGrade] is earned on the retake.
/// Only courses currently graded below [ifGrade] are listed.
List<RetakeOption> retakeOptions(AcademicReport report, {String ifGrade = 'A'}) {
  final counted = countedCourses(report);
  final t = _basis(report);
  final newPoints = kGradePoints[ifGrade];
  if (t.credits == 0 || newPoints == null) return const [];
  final now = t.points / t.credits;
  final out = <RetakeOption>[];
  for (final c in counted) {
    if (c.points! >= newPoints) continue;
    final after = (t.points - c.points! * c.credits + newPoints * c.credits) / t.credits;
    out.add(RetakeOption(c, after, after - now));
  }
  out.sort((a, b) {
    final d = b.gain.compareTo(a.gain);
    return d != 0 ? d : a.course.code.compareTo(b.course.code);
  });
  return out;
}

/// The CGPA after retaking several courses at once and earning [ifGrade] in each.
double? cgpaAfterRetakes(AcademicReport report, Set<String> codes, {String ifGrade = 'A'}) {
  final counted = countedCourses(report);
  final t = _basis(report);
  final newPoints = kGradePoints[ifGrade];
  if (t.credits == 0 || newPoints == null) return null;
  var points = t.points;
  for (final c in counted) {
    if (codes.contains(c.code) && c.points! < newPoints) {
      points += (newPoints - c.points!) * c.credits;
    }
  }
  return points / t.credits;
}

/// The CGPA now: the one VTOP reports, or our own sum when VTOP gave none.
double? currentCgpa(AcademicReport report) {
  final t = _basis(report);
  return t.credits == 0 ? null : t.points / t.credits;
}
