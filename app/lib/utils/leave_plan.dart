import 'package:intl/intl.dart';

import 'planning.dart';
import 'vtop_helpers.dart';

/// What a few days away does to one subject.
class LeaveImpact {
  final String name;
  final int attended;
  final int total;
  final int missed;
  const LeaveImpact(this.name, this.attended, this.total, this.missed);

  double get before => attendanceAfter(attended, total, 0, attend: true);
  double get after => attendanceAfter(attended, total, missed, attend: false);
  bool get drops => total + missed > 0 && attended * 4 < (total + missed) * 3;
}

/// One date, as VTOP's academic calendar and the timetable see it.
class DayInfo {
  /// Whose timetable runs that day, e.g. "Monday"; null when there are no classes.
  final String? follows;

  /// What VTOP says about a day without classes, e.g. a festival's name.
  final String? why;

  /// False when VTOP's calendar does not cover the date, so only the weekday is known.
  final bool known;
  const DayInfo(this.follows, {this.why, this.known = true});
}

const _weekdays = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];

/// True for a calendar VTOP sent. Older versions of the app invented one when VTOP could not
/// be reached and saved it; that one carries no semester id.
bool isVtopCalendar(Map calendar, [String semester = '']) {
  final id = (calendar['semester_id'] ?? '').toString();
  return id.isNotEmpty && (semester.isEmpty || id == semester) && (calendar['days'] as List? ?? const []).isNotEmpty;
}

/// [calendar] is the academic calendar as VTOP returned it. A calendar without a
/// `semester_id` did not come from VTOP and is ignored.
Map<String, DayInfo> calendarDays(Map<String, dynamic>? calendar) {
  if (calendar == null || (calendar['semester_id'] ?? '').toString().isEmpty) return const {};
  final out = <String, DayInfo>{};
  for (final d in (calendar['days'] as List? ?? const []).whereType<Map>()) {
    final date = (d['date'] ?? '').toString();
    final events = (d['events'] as List? ?? const []).whereType<Map>().toList();
    final day = DateTime.tryParse(date);
    if (day == null || events.isEmpty) continue;
    String text(Map e) => '${e['description'] ?? ''} ${e['label'] ?? ''}'.toLowerCase();
    final all = events.map(text).join(' | ');
    final off = events.where((e) => text(e).contains('holiday') || text(e).contains('no instructional')).toList();
    final teaching = all.replaceAll('no instructional', '').contains('instructional day') || all.contains('workingday');
    if (off.isNotEmpty && !teaching) {
      final label = (off.first['label'] ?? '').toString();
      final plain = label.isEmpty || label == 'Holiday' || label.startsWith('No Instructional');
      out[date] = DayInfo(null, why: plain ? (off.first['description'] ?? '').toString() : label);
    } else if (teaching) {
      // a Saturday often runs another day's order: "... Monday Day Order"
      final order = RegExp('(${_weekdays.join('|')})' r'\s*(day)?\s*order').firstMatch(all)?.group(1);
      final follows = order ?? _weekdays[day.weekday - 1];
      out[date] = DayInfo('${follows[0].toUpperCase()}${follows.substring(1)}');
    }
  }
  return out;
}

DayInfo dayInfo(Map<String, DayInfo> calendar, DateTime day) =>
    calendar[DateFormat('yyyy-MM-dd').format(day)] ?? DayInfo(DateFormat('EEEE').format(day), known: false);

String _key(Map m) {
  final slot = (m['course_slot'] ?? m['slot'] ?? '').toString();
  final type = (m['course_type'] ?? '').toString();
  final lab = VtopHelpers.isLabCourse(courseType: type, courseSlot: slot);
  return '${(m['course_code'] ?? '').toString().trim().toUpperCase()}|$lab';
}

/// The calendar days from [from] to [to], both included.
List<DateTime> daysBetween(DateTime from, DateTime to) => [
      for (var d = DateTime(from.year, from.month, from.day); !d.isAfter(to); d = DateTime(d.year, d.month, d.day + 1)) d,
    ];

/// How many classes the timetable has on [day].
int classesOnDay(Map<String, dynamic> timetable, Map<String, DayInfo> calendar, DateTime day) {
  final follows = dayInfo(calendar, day).follows;
  return follows == null ? 0 : VtopHelpers.getClassesForDay(timetable, follows).whereType<Map>().length;
}

/// Every subject that has a class on any of [days], worst result first. Each timetable entry
/// counts as one class.
List<LeaveImpact> leaveImpact(Map<String, dynamic> timetable, List<dynamic> attendance, List<DateTime> days,
    [Map<String, DayInfo> calendar = const {}]) {
  final missed = <String, int>{};
  for (final day in days) {
    final follows = dayInfo(calendar, day).follows;
    if (follows == null) continue;
    for (final c in VtopHelpers.getClassesForDay(timetable, follows).whereType<Map>()) {
      final k = _key(c);
      missed[k] = (missed[k] ?? 0) + 1;
    }
  }
  final out = <LeaveImpact>[];
  for (final r in attendance.whereType<Map>()) {
    final n = missed[_key(r)] ?? 0;
    if (n == 0) continue;
    final name = (r['course_name'] ?? r['course_title'] ?? r['course_code'] ?? 'Subject').toString();
    final lab = _key(r).endsWith('true');
    out.add(LeaveImpact(
      lab ? '$name (lab)' : name,
      int.tryParse('${r['attended_classes']}') ?? 0,
      int.tryParse('${r['total_classes']}') ?? 0,
      n,
    ));
  }
  out.sort((a, b) => a.after.compareTo(b.after));
  return out;
}
