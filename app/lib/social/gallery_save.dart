/// Saves a received photo into the phone's gallery (Pictures/VITAP Nexus), through a small piece
/// of Android code. Android 10 and newer need no permission for this.
library;

import 'package:flutter/services.dart';

class GallerySave {
  GallerySave._();

  static const _channel = MethodChannel('com.vitap.vitap_nexus_app/widgets');

  /// True when the picture was saved.
  static Future<bool> save(Uint8List jpeg, {String? name}) async {
    try {
      return await _channel.invokeMethod<bool>('saveImage', {
            'bytes': jpeg,
            'name': name ?? 'nexus_${DateTime.now().millisecondsSinceEpoch}',
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }
}
