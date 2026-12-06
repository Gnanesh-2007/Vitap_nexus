/// Free-time sharing. A person can let a friend see the hours they are in class, and nothing
/// else: no subject names, no rooms. The hours are sealed on the phone (the same way chat is)
/// before they leave it, so the server only ever holds scrambled bytes.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

/// "2:05 pm" for 845 (minutes since midnight).
String fmtMinutes(int m) {
  final h = (m ~/ 60) % 24;
  final mm = m % 60;
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${mm.toString().padLeft(2, '0')} ${h < 12 ? 'am' : 'pm'}';
}

/// "50m" or "1h 40m".
String fmtLength(int mins) {
  final m = mins < 0 ? 0 : mins;
  if (m < 60) return '${m}m';
  return m % 60 == 0 ? '${m ~/ 60}h' : '${m ~/ 60}h ${m % 60}m';
}

/// Where someone is right now.
class NowStatus {
  final bool free;

  /// Minutes since midnight: when the class ends (busy), or when the next one starts (free).
  /// Null when a free person has no more classes today.
  final int? until;
  final bool noClassesToday;
  const NowStatus(this.free, this.until, this.noClassesToday);

  String get label {
    if (!free) return 'In class · till ${fmtMinutes(until!)}';
    if (noClassesToday) return 'No classes today';
    if (until == null) return 'Free · done for today';
    return 'Free now · till ${fmtMinutes(until!)}';
  }
}

/// The hours someone is in class, for each weekday (0 = Sunday), as minutes since midnight.
class BusyWeek {
  final Map<int, List<(int, int)>> days;
  BusyWeek._(this.days);

  factory BusyWeek(Map<int, List<(int, int)>> raw) =>
      BusyWeek._({for (var d = 0; d < 7; d++) d: _merge(raw[d] ?? const [])});

  static BusyWeek get empty => BusyWeek(const {});

  static List<(int, int)> _merge(List<(int, int)> list) {
    final sorted = [for (final b in list) if (b.$2 > b.$1) b]..sort((a, b) => a.$1.compareTo(b.$1));
    final out = <(int, int)>[];
    for (final b in sorted) {
      if (out.isNotEmpty && b.$1 <= out.last.$2) {
        out[out.length - 1] = (out.last.$1, math.max(out.last.$2, b.$2));
      } else {
        out.add(b);
      }
    }
    return out;
  }

  bool get isEmpty => days.values.every((d) => d.isEmpty);

  /// Reads the timetable the app already keeps for its home-screen widgets and keeps only the hours.
  static BusyWeek fromSnapshot(String raw) {
    try {
      final days = (jsonDecode(raw) as Map)['days'];
      if (days is! Map) return empty;
      final out = <int, List<(int, int)>>{};
      for (var d = 0; d < 7; d++) {
        final list = days['$d'];
        if (list is! List) continue;
        out[d] = [
          for (final c in list)
            if (c is Map && c['s'] is num && c['e'] is num) ((c['s'] as num).toInt(), (c['e'] as num).toInt()),
        ];
      }
      return BusyWeek(out);
    } catch (_) {
      return empty;
    }
  }

  /// This phone's own timetable (empty until the person has opened the app with a timetable).
  static Future<BusyWeek> mine() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString('nexus_widget_snapshot');
      return raw == null ? empty : fromSnapshot(raw);
    } catch (_) {
      return empty;
    }
  }

  String toJson() => jsonEncode({
        'v': 1,
        'd': {
          for (final e in days.entries) '${e.key}': [for (final b in e.value) [b.$1, b.$2]],
        },
      });

  /// Null when [raw] is not something this app wrote.
  static BusyWeek? fromJson(String raw) {
    try {
      final d = (jsonDecode(raw) as Map)['d'];
      if (d is! Map) return null;
      final out = <int, List<(int, int)>>{};
      for (var i = 0; i < 7; i++) {
        final list = d['$i'];
        if (list is! List) continue;
        out[i] = [
          for (final b in list)
            if (b is List && b.length == 2 && b[0] is num && b[1] is num)
              ((b[0] as num).toInt().clamp(0, 1440), (b[1] as num).toInt().clamp(0, 1440)),
        ];
      }
      return BusyWeek(out);
    } catch (_) {
      return null;
    }
  }

  NowStatus statusAt(DateTime t) {
    final day = t.weekday % 7; // DateTime has Monday = 1 ... Sunday = 7
    final m = t.hour * 60 + t.minute;
    final today = days[day]!;
    for (final b in today) {
      if (b.$1 <= m && m < b.$2) return NowStatus(false, b.$2, false);
    }
    int? next;
    for (final b in today) {
      if (b.$1 > m) {
        next = b.$1;
        break;
      }
    }
    return NowStatus(true, next, today.isEmpty);
  }

  /// The gaps between classes inside the day window, at least [minLength] minutes long.
  List<(int, int)> freeSlots(int day, {int from = 480, int to = 1140, int minLength = 30}) {
    final out = <(int, int)>[];
    var cursor = from;
    for (final b in days[day]!) {
      if (b.$2 <= cursor) continue;
      if (b.$1 >= to) break;
      if (b.$1 - cursor >= minLength) out.add((cursor, b.$1));
      cursor = math.max(cursor, b.$2);
    }
    if (to - cursor >= minLength) out.add((cursor, to));
    return out;
  }

  /// When both of you are free on [day].
  static List<(int, int)> together(BusyWeek a, BusyWeek b, int day, {int from = 480, int to = 1140, int minLength = 30}) =>
      BusyWeek({day: [...a.days[day]!, ...b.days[day]!]}).freeSlots(day, from: from, to: to, minLength: minLength);
}

/// A friend's shared hours and when they last refreshed them.
class FriendSchedule {
  final BusyWeek week;
  final DateTime updatedAt;
  const FriendSchedule(this.week, this.updatedAt);
}

/// Which friends this phone is sharing with. It lives on the phone; the server only holds the
/// sealed copy while sharing is on.
class ShareList {
  static const _key = 'social_shared_with';

  static Future<Set<String>> read() async {
    try {
      return ((await SharedPreferences.getInstance()).getStringList(_key) ?? const <String>[]).toSet();
    } catch (_) {
      return {};
    }
  }

  static Future<void> _write(Set<String> v) async {
    try {
      await (await SharedPreferences.getInstance()).setStringList(_key, v.toList()..sort());
    } catch (_) {}
  }

  static Future<void> add(String username) async => _write((await read())..add(username));
  static Future<void> remove(String username) async => _write((await read())..remove(username));

  static Future<void> clear() async {
    try {
      await (await SharedPreferences.getInstance()).remove(_key);
    } catch (_) {}
  }
}
