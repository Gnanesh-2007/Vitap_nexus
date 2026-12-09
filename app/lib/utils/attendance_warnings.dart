import 'attendance_calculator.dart';

/// A subject below 75% and how many classes in a row bring it back.
class AttendanceWarning {
  final String name;
  final int percent;
  final int mustAttend;
  const AttendanceWarning(this.name, this.percent, this.mustAttend);
}

/// Worst first. Subjects with no counted classes are not warnings.
List<AttendanceWarning> attendanceWarnings(List<dynamic> attendance) {
  final out = <(double, AttendanceWarning)>[];
  for (final r in attendance.whereType<Map>()) {
    final a = int.tryParse(r['attended_classes']?.toString() ?? '') ?? 0;
    final t = int.tryParse(r['total_classes']?.toString() ?? '') ?? 0;
    if (t <= 0 || a * 4 >= t * 3) continue;
    final pct = a * 100 / t;
    final name = (r['course_name'] ?? r['course_title'] ?? r['course_code'] ?? 'A subject').toString();
    final need = AttendanceCalculator.calculateBunkStats(a, t)['count'] as int;
    // shown rounded down, so 74.6 never reads as 75
    out.add((pct, AttendanceWarning(name, pct.floor(), need)));
  }
  out.sort((x, y) => x.$1.compareTo(y.$1));
  return [for (final e in out) e.$2];
}
