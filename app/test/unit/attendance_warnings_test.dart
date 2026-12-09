import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/utils/attendance_warnings.dart';

void main() {
  test('only subjects below 75%, worst first, with the classes needed', () {
    Map<String, String> r(String n, int a, int t) => {'course_name': n, 'attended_classes': '$a', 'total_classes': '$t'};
    final w = attendanceWarnings([r('Fine', 15, 20), r('Close', 14, 19), r('Bad', 5, 10), r('New', 0, 0)]);
    expect(w.map((x) => x.name), ['Bad', 'Close']);
    expect(w[0].mustAttend, 10);
    expect(w[1].percent, 73);
    expect(w[1].mustAttend, 1);
  });
}
