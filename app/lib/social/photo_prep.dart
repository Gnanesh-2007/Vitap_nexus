/// Shrinks a photo before it is sent: a phone camera picture can be 5 MB or more, which is far too
/// big for chat. This keeps it sharp enough to read notes and a whiteboard at about 150 to 400 KB.
library;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

class PhotoPrep {
  PhotoPrep._();

  /// The longest side after shrinking.
  static const maxSide = 1600;

  /// Turns any common picture format into a JPEG no bigger than [maxSide]. The picture's own
  /// orientation is applied and its location and camera details are dropped. Null if [bytes] is
  /// not a picture. Runs off the main thread so the screen does not stutter.
  static Future<Uint8List?> shrink(Uint8List bytes, {int quality = 80}) => compute(_shrink, (bytes, quality));

  static Uint8List? _shrink((Uint8List, int) args) {
    final decoded = img.decodeImage(args.$1);
    if (decoded == null) return null;
    var pic = img.bakeOrientation(decoded); // rotate as the camera meant; EXIF is not carried over
    final longest = pic.width > pic.height ? pic.width : pic.height;
    if (longest > maxSide) {
      pic = pic.width >= pic.height
          ? img.copyResize(pic, width: maxSide, interpolation: img.Interpolation.average)
          : img.copyResize(pic, height: maxSide, interpolation: img.Interpolation.average);
    }
    return Uint8List.fromList(img.encodeJpg(pic, quality: args.$2));
  }
}
