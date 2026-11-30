/// Turns VTOP's day-wise attendance rows into sessions, a summary and month groups.
/// Pure Dart, no Flutter.
library;

import 'package:intl/intl.dart';

enum SessionStatus { present, absent, onDuty }

class Session {
  /// 1 for the first class of the course, in the order VTOP listed them.
  final int number;
  final DateTime? date;
  final String rawDate;
  final String time; // "Mon / 09:00 - 09:50" and the like, as VTOP gave it
  final String slot;
  final SessionStatus status;

  const Session({
    required this.number,
    required this.date,
    required this.rawDate,
    required this.time,
    required this.slot,
    required this.status,
  });

  /// Present and On Duty both count as attended.
  bool get attended => status != SessionStatus.absent;
}

class DayWiseSummary {
  final int total;
  final int present;
  final int absent;
  final int onDuty;

  /// Classes attended in a row, counting back from the most recent one.
  final int currentStreak;

  /// The most recent run of missed classes, counting back from the latest one (0 if the last was attended).
  final int missedInARow;

  const DayWiseSummary({
    required this.total,
    required this.present,
    required this.absent,
    required this.onDuty,
    required this.currentStreak,
    required this.missedInARow,
  });

  int get attended => present + onDuty;
  double get percent => total == 0 ? 0 : attended * 100 / total;
}

class MonthGroup {
  final String label; // "November 2025", or "Sessions" when dates could not be read
  final List<Session> sessions; // newest first
  const MonthGroup(this.label, this.sessions);

  int get absent => sessions.where((s) => s.status == SessionStatus.absent).length;
  int get attended => sessions.length - absent;
}

SessionStatus _status(String raw) {
  final s = raw.toLowerCase();
  if (s.contains('duty') || s.trim() == 'od') return SessionStatus.onDuty;
  if (s.contains('absent')) return SessionStatus.absent;
  if (s.contains('present')) return SessionStatus.present;
  // Anything unrecognised is shown as absent rather than quietly counted as attended.
  return raw.trim().isEmpty ? SessionStatus.present : SessionStatus.absent;
}

/// "19-AUG-2026" -> "19-Aug-2026": month names are matched case-sensitively by DateFormat.
String _titleCase(String s) => s.replaceAllMapped(
      RegExp(r'[A-Za-z]+'),
      (m) => '${m[0]![0].toUpperCase()}${m[0]!.substring(1).toLowerCase()}',
    );

DateTime? parseSessionDate(String raw) {
  final text = raw.trim();
  if (text.isEmpty || text == '-') return null;
  final fixed = _titleCase(text);
  for (final f in ['dd-MMM-yyyy', 'd-MMM-yyyy', 'dd MMM yyyy', 'dd/MM/yyyy', 'd/M/yyyy', 'yyyy-MM-dd', 'dd-MM-yyyy', 'EEE, dd MMM yyyy', 'dd-MMM-yy']) {
    try {
      return DateFormat(f, 'en_US').parseStrict(fixed);
    } catch (_) {}
  }
  return null;
}

List<Session> parseSessions(List<dynamic> rows) {
  final out = <Session>[];
  var n = 0;
  for (final r in rows) {
    if (r is! Map) continue;
    n++;
    final raw = '${r['date'] ?? r['attendance_date'] ?? ''}';
    final slot = '${r['slot'] ?? ''}'.trim();
    final time = '${r['day_time'] ?? r['day_and_timing'] ?? r['time'] ?? ''}'.trim();
    out.add(Session(
      number: n,
      date: parseSessionDate(raw),
      rawDate: raw.trim(),
      time: time,
      slot: slot,
      status: _status('${r['status'] ?? r['attendance_status'] ?? 'Present'}'),
    ));
  }
  return out;
}

/// Oldest first when dates are known, otherwise in the order VTOP gave them.
List<Session> chronological(List<Session> sessions) {
  final copy = [...sessions];
  copy.sort((a, b) {
    if (a.date != null && b.date != null) {
      final d = a.date!.compareTo(b.date!);
      if (d != 0) return d;
    }
    return a.number.compareTo(b.number);
  });
  return copy;
}

DayWiseSummary summarize(List<Session> sessions) {
  final ordered = chronological(sessions);
  var present = 0, absent = 0, od = 0;
  for (final s in ordered) {
    switch (s.status) {
      case SessionStatus.present:
        present++;
      case SessionStatus.absent:
        absent++;
      case SessionStatus.onDuty:
        od++;
    }
  }
  var streak = 0;
  for (var i = ordered.length - 1; i >= 0 && ordered[i].attended; i--) {
    streak++;
  }
  var missed = 0;
  for (var i = ordered.length - 1; i >= 0 && !ordered[i].attended; i--) {
    missed++;
  }
  return DayWiseSummary(
    total: ordered.length,
    present: present,
    absent: absent,
    onDuty: od,
    currentStreak: streak,
    missedInARow: missed,
  );
}

/// Sessions grouped by month, newest month first and newest class first inside it.
/// If no date can be read, everything is returned as one group, newest (last listed) first.
List<MonthGroup> groupByMonth(List<Session> sessions) {
  final dated = sessions.where((s) => s.date != null).toList();
  if (dated.isEmpty) {
    return sessions.isEmpty ? const [] : [MonthGroup('Sessions', chronological(sessions).reversed.toList())];
  }
  final undated = sessions.where((s) => s.date == null).toList();
  final byMonth = <DateTime, List<Session>>{};
  for (final s in dated) {
    byMonth.putIfAbsent(DateTime(s.date!.year, s.date!.month), () => []).add(s);
  }
  final months = byMonth.keys.toList()..sort((a, b) => b.compareTo(a));
  final groups = [
    for (final m in months)
      MonthGroup(
        DateFormat('MMMM yyyy', 'en_US').format(m),
        chronological(byMonth[m]!).reversed.toList(),
      ),
  ];
  if (undated.isNotEmpty) groups.add(MonthGroup('Other', undated));
  return groups;
}
