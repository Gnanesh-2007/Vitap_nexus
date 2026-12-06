/// One switch for "let friends see my activity": the double tick when I have read their message,
/// and "typing..." while I write. On by default. The server always knows how far I have read,
/// because my unread counts need it; this only controls what my friends can see.
library;

import 'package:shared_preferences/shared_preferences.dart';

class ActivityStatus {
  ActivityStatus._();
  static const _key = 'social_activity';

  static Future<bool> enabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getBool(_key);
      if (v != null) return v;
      // people who had switched either of the two old switches off stay private
      return !(prefs.getBool('social_read_receipts') == false || prefs.getBool('social_typing') == false);
    } catch (_) {
      return true;
    }
  }

  static Future<void> set(bool on) async {
    try {
      await (await SharedPreferences.getInstance()).setBool(_key, on);
    } catch (_) {}
  }
}
