import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitap_nexus_app/services/widget_sync_service.dart';

/// Early in a semester VTOP already lists every subject but has counted no classes yet (0 of 0).
/// Those subjects used to be dropped from the widgets and Home, which then looked empty.
Map<String, dynamic> _course(String code, String name, int attended, int total) => {
      'course_code': code,
      'course_name': name,
      'course_type': 'ETH',
      'attended_classes': '$attended',
      'total_classes': '$total',
    };

Future<Map<String, dynamic>> _synced(List<dynamic> attendance) async {
  SharedPreferences.setMockInitialValues({});
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('com.vitap.vitap_nexus_app/widgets'),
    (call) async => null,
  );
  await WidgetSyncService.clear();
  await WidgetSyncService.update(attendance: attendance);
  final prefs = await SharedPreferences.getInstance();
  return (jsonDecode(prefs.getString('nexus_widget_snapshot')!) as Map)['att'] as Map<String, dynamic>;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('subjects with nothing counted yet are kept, with no percentage', () async {
    final att = await _synced([_course('CSE1008', 'Theory of Computation', 0, 0), _course('CSE3008', 'Machine Learning', 0, 0)]);
    final courses = (att['courses'] as List).cast<Map<String, dynamic>>();
    expect(courses.length, 2);
    for (final c in courses) {
      expect(c['p'], isNull);
      expect(c['t'], 0);
      expect(c['b'], 0);
    }
    expect(att['p'], isNull); // no overall percentage either, rather than a false 0%
    expect(att['t'], 0);
  });

  test('a mix keeps every subject; counted ones lead (lowest first), uncounted ones go last', () async {
    final att = await _synced([
      _course('NEW1', 'Brand new', 0, 0),
      _course('GOOD', 'Going well', 18, 20),
      _course('LOW', 'Struggling', 10, 20),
    ]);
    final courses = (att['courses'] as List).cast<Map<String, dynamic>>();
    expect(courses.map((c) => c['c']).toList(), ['LOW', 'GOOD', 'NEW1']);
    expect(courses[2]['p'], isNull);
    expect(courses[0]['p'], 50.0);
    expect(att['t'], 40); // only counted classes add up
    expect(att['a'], 28);
    expect(att['p'], 70.0);
  });

  test('counted subjects behave exactly as before', () async {
    final att = await _synced([_course('A', 'Alpha', 19, 20)]);
    final c = (att['courses'] as List).single as Map<String, dynamic>;
    expect(c['p'], 95.0);
    expect(c['b'], greaterThan(0)); // can still skip some
  });
}
