/// VTOP sometimes sends the weekly grid (code, time, room) without the course list that holds
/// names and faculty. Those gaps are filled from what the app already knows.
library;

bool _missing(Object? v) {
  final s = (v ?? '').toString().trim();
  return s.isEmpty || s == '-' || s == 'Faculty Not Available';
}

String _code(Map m) => (m['course_code'] ?? '').toString().trim().toUpperCase();

Iterable<Map> _classes(Object? timetable) sync* {
  if (timetable is! Map) return;
  for (final day in timetable.values) {
    if (day is List) yield* day.whereType<Map>();
  }
}

/// [saved] is the timetable from last time and [attendance] the attendance list. Only blanks
/// are filled; anything VTOP did send is left as it is.
Map<String, dynamic> repairTimetable(Map<String, dynamic> fresh, {Object? saved, Object? attendance}) {
  final names = <String, String>{};
  final teachers = <String, String>{};
  void learn(Map m) {
    final code = _code(m);
    if (code.isEmpty) return;
    final kind = '$code|${m['course_type'] ?? ''}';
    final name = m['course_name'] ?? m['course_title'];
    if (!_missing(name)) names.putIfAbsent(code, () => name.toString());
    if (!_missing(m['faculty'])) {
      teachers.putIfAbsent(kind, () => m['faculty'].toString());
      teachers.putIfAbsent(code, () => m['faculty'].toString());
    }
  }

  _classes(saved).forEach(learn);
  if (attendance is List) attendance.whereType<Map>().forEach(learn);

  return {
    for (final entry in fresh.entries)
      entry.key: entry.value is! List
          ? entry.value
          : [
              for (final c in entry.value as List)
                if (c is! Map)
                  c
                else
                  <String, dynamic>{
                    ...Map<String, dynamic>.from(c),
                    if (_missing(c['course_name'])) 'course_name': names[_code(c)] ?? _code(c),
                    if (_missing(c['faculty'])) 'faculty': teachers['${_code(c)}|${c['course_type'] ?? ''}'] ?? teachers[_code(c)] ?? '',
                  }
            ],
  };
}
