import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../utils/study_plan.dart';

/// One topic the person wants to cover for a subject.
class WarTopic {
  final String title;
  final bool done;
  const WarTopic(this.title, {this.done = false});
  WarTopic toggled() => WarTopic(title, done: !done);
}

/// Everything the exam war room remembers, kept on the phone only:
/// topic lists per subject, minutes of focus per day, and the daily study time.
class WarRoomStore {
  static const _topicsKey = 'war_topics';
  static const _focusKey = 'war_focus';
  static const _dailyKey = 'war_daily_minutes';

  static Future<Map<String, List<WarTopic>>> loadTopics() async {
    final prefs = await SharedPreferences.getInstance();
    final out = <String, List<WarTopic>>{};
    try {
      final raw = prefs.getString(_topicsKey);
      if (raw != null) {
        (jsonDecode(raw) as Map).forEach((code, list) {
          out[code.toString()] = [
            for (final t in (list as List))
              if (t is Map && (t['t'] ?? '').toString().isNotEmpty) WarTopic(t['t'].toString(), done: t['d'] == true),
          ];
        });
      }
    } catch (_) {}
    return out;
  }

  static Future<void> saveTopics(String code, List<WarTopic> topics) async {
    final all = await loadTopics();
    all[code] = topics;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _topicsKey,
      jsonEncode({
        for (final e in all.entries) e.key: [for (final t in e.value) {'t': t.title, 'd': t.done}],
      }),
    );
  }

  /// Topics still to do, ready for the plan.
  static Map<String, List<String>> pending(Map<String, List<WarTopic>> all) => {
        for (final e in all.entries) e.key: [for (final t in e.value) if (!t.done) t.title],
      };

  static Future<Map<String, int>> loadFocus() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final raw = prefs.getString(_focusKey);
      if (raw != null) return {for (final e in (jsonDecode(raw) as Map).entries) e.key.toString(): (e.value as num).toInt()};
    } catch (_) {}
    return {};
  }

  static Future<Map<String, int>> addFocus(int minutes, {DateTime? now}) async {
    final focus = await loadFocus();
    final key = dayKey(now ?? DateTime.now());
    focus[key] = (focus[key] ?? 0) + minutes;
    // keep about a year, no more
    if (focus.length > 400) {
      final keys = focus.keys.toList()..sort();
      for (final k in keys.take(focus.length - 400)) {
        focus.remove(k);
      }
    }
    await (await SharedPreferences.getInstance()).setString(_focusKey, jsonEncode(focus));
    return focus;
  }

  static Future<int> loadDailyMinutes() async => (await SharedPreferences.getInstance()).getInt(_dailyKey) ?? 180;

  static Future<void> saveDailyMinutes(int m) async => (await SharedPreferences.getInstance()).setInt(_dailyKey, m);
}
