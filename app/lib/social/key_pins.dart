/// Remembers each friend's security key the first time it is seen, and notices if it ever
/// changes. A changed key can be harmless (they deleted their account and made a new one) or it
/// can mean someone is pretending to be them, so the app warns before sending anything.
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

enum PinState { first, same, changed }

class KeyPins {
  KeyPins._();
  static const _key = 'social_key_pins';

  static Future<Map<String, String>> _read() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw == null) return {};
      return (jsonDecode(raw) as Map).map((k, v) => MapEntry('$k', '$v'));
    } catch (_) {
      return {};
    }
  }

  static Future<void> _write(Map<String, String> pins) async {
    try {
      await (await SharedPreferences.getInstance()).setString(_key, jsonEncode(pins));
    } catch (_) {}
  }

  /// First sight remembers the key and trusts it. Later sightings compare against it.
  static Future<PinState> check(String username, String publicKey) async {
    final pins = await _read();
    final known = pins[username];
    if (known == null) {
      pins[username] = publicKey;
      await _write(pins);
      return PinState.first;
    }
    return known == publicKey ? PinState.same : PinState.changed;
  }

  /// The person chose to trust the new key.
  static Future<void> trust(String username, String publicKey) async {
    final pins = await _read();
    pins[username] = publicKey;
    await _write(pins);
  }

  static Future<void> clear() async {
    try {
      await (await SharedPreferences.getInstance()).remove(_key);
    } catch (_) {}
  }
}
