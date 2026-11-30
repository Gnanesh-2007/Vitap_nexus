
import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/utils/secret_gesture.dart';

List<Offset> line(Offset a, Offset b, [int n = 10]) => [for (var i = 0; i <= n; i++) Offset.lerp(a, b, i / n)!];

void main() {
  test('an N drawn in one stroke is recognised', () {
    final n = [
      ...line(const Offset(100, 300), const Offset(100, 100)),
      ...line(const Offset(100, 100), const Offset(200, 300)),
      ...line(const Offset(200, 300), const Offset(200, 100)),
    ];
    expect(recognizesN(n), isTrue);
  });

  test('a plain swipe, a circle-ish scribble and a tiny N are not', () {
    expect(recognizesN(line(const Offset(0, 0), const Offset(300, 0))), isFalse);
    expect(recognizesN(line(const Offset(100, 300), const Offset(100, 100))), isFalse);
    final tiny = [
      ...line(const Offset(10, 30), const Offset(10, 10)),
      ...line(const Offset(10, 10), const Offset(20, 30)),
      ...line(const Offset(20, 30), const Offset(20, 10)),
    ];
    expect(recognizesN(tiny), isFalse);
  });

  test('an upside-down order (Z shape) is not an N', () {
    final z = [
      ...line(const Offset(100, 100), const Offset(200, 100)),
      ...line(const Offset(200, 100), const Offset(100, 300)),
      ...line(const Offset(100, 300), const Offset(200, 300)),
    ];
    expect(recognizesN(z), isFalse);
  });

  test('seven quick taps unlock, slow ones do not', () {
    final c = TapCounter();
    final t0 = DateTime(2026);
    var done = false;
    for (var i = 0; i < 7; i++) {
      done = c.hit(t0.add(Duration(milliseconds: i * 200)));
    }
    expect(done, isTrue);
    final s = TapCounter();
    for (var i = 0; i < 7; i++) {
      expect(s.hit(t0.add(Duration(seconds: i * 2))), isFalse);
    }
  });
}
