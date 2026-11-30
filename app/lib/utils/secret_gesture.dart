import 'dart:ui';

/// True when [points] (one finger, in order) trace the letter N in a single stroke:
/// up the left side, down the diagonal, then up the right side.
bool recognizesN(List<Offset> points, {double minSize = 90}) {
  if (points.length < 8) return false;
  var minX = points.first.dx, maxX = minX, minY = points.first.dy, maxY = minY;
  for (final p in points) {
    if (p.dx < minX) minX = p.dx;
    if (p.dx > maxX) maxX = p.dx;
    if (p.dy < minY) minY = p.dy;
    if (p.dy > maxY) maxY = p.dy;
  }
  final w = maxX - minX, h = maxY - minY;
  if (w < minSize * 0.5 || h < minSize) return false;
  // it has to be taller than wide, like a letter
  if (w > h * 1.3) return false;

  // each corner is "visited" when the finger is within a quarter of the box from it
  bool near(Offset p, double cx, double cy) => (p.dx - cx).abs() < w * 0.28 && (p.dy - cy).abs() < h * 0.28;
  final corners = [
    (minX, maxY), // bottom-left
    (minX, minY), // top-left
    (maxX, maxY), // bottom-right
    (maxX, minY), // top-right
  ];
  var next = 0;
  for (final p in points) {
    if (near(p, corners[next].$1, corners[next].$2)) {
      next++;
      if (next == corners.length) return true;
    }
  }
  return false;
}

/// Counts quick taps in a row; [hit] returns true on the tap that completes the run.
class TapCounter {
  final int needed;
  final Duration window;
  int _count = 0;
  DateTime? _last;
  TapCounter({this.needed = 7, this.window = const Duration(milliseconds: 900)});

  bool hit([DateTime? now]) {
    final t = now ?? DateTime.now();
    if (_last == null || t.difference(_last!) > window) _count = 0;
    _last = t;
    _count++;
    if (_count >= needed) {
      _count = 0;
      return true;
    }
    return false;
  }
}
