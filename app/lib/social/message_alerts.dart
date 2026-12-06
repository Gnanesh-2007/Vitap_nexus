/// Friend-message alerts (opt-in). When on, the server can wake this phone with the sender's
/// username when a friend writes. The message itself is never in the alert.
library;

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'social_backend.dart';

enum AlertsResult {
  /// Alerts are on.
  on,

  /// The person did not allow notifications for the app.
  notAllowed,

  /// This build has no push setup (no Firebase config), so alerts cannot work.
  unavailable,

  /// The server could not be reached; try again.
  failed,
}

class MessageAlerts {
  MessageAlerts._();

  static const _channel = MethodChannel('com.vitap.vitap_nexus_app/widgets');
  static const _on = 'social_push';
  static const _last = 'social_push_token';

  static Future<bool> enabled() async {
    try {
      return (await SharedPreferences.getInstance()).getBool(_on) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<T?> _call<T>(String method) async {
    try {
      return await _channel.invokeMethod<T>(method);
    } on MissingPluginException {
      return null; // not running on Android
    } catch (_) {
      return null;
    }
  }

  /// Asks for notification permission, gets this phone's push address and gives it to the server.
  static Future<AlertsResult> enable(SocialBackend backend) async {
    final allowed = await _call<bool>('requestNotificationPermission') ?? false;
    if (!allowed) return AlertsResult.notAllowed;
    final token = await _call<String>('pushToken');
    if (token == null || token.isEmpty) return AlertsResult.unavailable;
    try {
      await backend.setPushToken(token);
    } catch (_) {
      return AlertsResult.failed;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_on, true);
    await prefs.setString(_last, token);
    return AlertsResult.on;
  }

  /// Stops alerts: the server forgets this phone's address and the phone ignores any that arrive.
  static Future<void> disable(SocialBackend backend) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_on, false);
    await prefs.remove(_last);
    try {
      await backend.clearPushToken();
    } catch (_) {
      // the phone already ignores alerts; the server copy is removed the next time it connects
    }
  }

  /// Keeps the server's copy of this phone's address current (it can change).
  static Future<void> sync(SocialBackend backend) async {
    if (!await enabled()) return;
    final token = await _call<String>('pushToken');
    if (token == null || token.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_last) == token) return;
    try {
      await backend.setPushToken(token);
      await prefs.setString(_last, token);
    } catch (_) {}
  }

  /// The alerts have been seen: remove them from the notification shade.
  static Future<void> clearSeen() => _call<void>('clearMessageAlerts');

  /// True once if the app was opened by tapping an alert.
  static Future<bool> openedFromAlert() async => await _call<bool>('takeOpenSocial') ?? false;
}
