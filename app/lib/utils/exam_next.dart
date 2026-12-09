import 'package:intl/intl.dart';

/// The soonest exam that has not happened yet, across every exam type.
class NextExam {
  final String name;
  final String code;
  final String type;
  final DateTime date;
  final int days;
  final String time;
  final String venue;
  final String room;
  final String seat;
  const NextExam(this.name, this.code, this.type, this.date, this.days, this.time, this.venue, this.room, this.seat);
}

DateTime? parseExamDate(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  final fixed = text.replaceAllMapped(RegExp(r'[A-Za-z]+'), (m) => '${m[0]![0].toUpperCase()}${m[0]!.substring(1).toLowerCase()}');
  for (final fmt in ['dd-MMM-yyyy', 'd-MMM-yyyy', 'dd-MMM-yy', 'dd/MM/yyyy', 'yyyy-MM-dd', 'dd-MM-yyyy']) {
    try {
      return DateFormat(fmt, 'en_US').parseStrict(fixed);
    } catch (_) {}
  }
  return null;
}

NextExam? nextExam(List<dynamic> groups, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  NextExam? best;
  for (final g in groups.whereType<Map>()) {
    for (final e in (g['subjects'] as List? ?? const []).whereType<Map>()) {
      final date = parseExamDate('${e['exam_date'] ?? ''}');
      if (date == null) continue;
      final days = DateTime(date.year, date.month, date.day).difference(today).inDays;
      if (days < 0 || (best != null && days >= best.days)) continue;
      String v(String k) => '${e[k] ?? ''}'.trim();
      best = NextExam(v('course_name'), v('course_code'), v('exam_type').isEmpty ? '${g['exam_type'] ?? ''}'.trim() : v('exam_type'), date, days, v('exam_time'), v('venue'), v('seat_location'), v('seat_number'));
    }
  }
  return best;
}
