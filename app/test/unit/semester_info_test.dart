import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/utils/semester_info.dart';

Map<String, dynamic> sem(String id, String name) => {'id': id, 'name': name};

void main() {
  test('reads the year and the kind from a VTOP name', () {
    final s = parseSemester(sem('AP2025261', 'Fall Semester 2025-26'));
    expect(s.yearStart, 2025);
    expect(s.yearLabel, '2025–26');
    expect(s.kind, SemesterKind.fall);
    expect(s.shortName, 'Fall');
    expect(parseSemester(sem('x', 'Winter Semester 2024-25')).kind, SemesterKind.winter);
    expect(parseSemester(sem('x', 'Summer Semester 2024-25')).shortName, 'Summer');
  });

  test('inter-semesters keep their season in the short name', () {
    final s = parseSemester(sem('x', 'Fall Inter Semester 2025-26'));
    expect(s.kind, SemesterKind.inter);
    expect(s.shortName, 'Fall Inter');
    expect(parseSemester(sem('x', 'Winter Inter Semester 2025-26')).shortName, 'Winter Inter');
  });

  test('the year label rolls over the century correctly', () {
    expect(parseSemester(sem('x', 'Fall Semester 2099-00')).yearLabel, '2099–00');
  });

  test('a name with no year still works', () {
    final s = parseSemester(sem('x', 'Special Semester'));
    expect(s.yearStart, isNull);
    expect(s.yearLabel, isNull);
    expect(s.kind, SemesterKind.other);
    expect(s.shortName, 'Special');
  });

  group('grouping', () {
    final list = [
      sem('1', 'Winter Semester 2025-26'),
      sem('2', 'Fall Semester 2025-26'),
      sem('3', 'Fall Inter Semester 2025-26'),
      sem('4', 'Winter Semester 2024-25'),
      sem('5', 'Fall Semester 2024-25'),
      sem('6', 'Mystery'),
    ];

    test('newest year first, "Other" last', () {
      final g = groupSemesters(list);
      expect(g.map((x) => x.label), ['2025–26', '2024–25', 'Other']);
    });

    test('inside a year: Fall, Winter, then inter-semesters', () {
      final g = groupSemesters(list).first;
      expect(g.semesters.map((s) => s.id), ['2', '1', '3']);
    });

    test('nothing is lost or duplicated', () {
      final ids = groupSemesters(list).expand((g) => g.semesters).map((s) => s.id).toList()..sort();
      expect(ids, ['1', '2', '3', '4', '5', '6']);
    });

    test('year of study comes from the registration number', () {
      final g = groupSemesters(list, regNo: '24BCE0001');
      expect(g[0].studyYear, 2); // 2025-26 for someone who joined in 2024
      expect(g[1].studyYear, 1); // 2024-25
      expect(g[2].studyYear, isNull);
    });

    test('no registration number means no year of study', () {
      expect(groupSemesters(list).every((g) => g.studyYear == null), isTrue);
      expect(studyYearFor('not a number', 2025), isNull);
      expect(studyYearFor('24BCE0001', 2010), isNull); // before they joined
    });
  });
}
