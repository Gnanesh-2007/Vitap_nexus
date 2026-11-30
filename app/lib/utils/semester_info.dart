/// Reads VTOP's semester names ("Fall Semester 2025-26") so they can be shown by academic year.
/// Pure Dart, no Flutter.
library;

enum SemesterKind { fall, winter, summer, inter, other }

class SemesterInfo {
  final String id;
  final String name;

  /// The year the academic year starts: 2025 for "2025-26". Null if the name has no year.
  final int? yearStart;
  final SemesterKind kind;

  const SemesterInfo({required this.id, required this.name, required this.yearStart, required this.kind});

  /// "2025–26", or null.
  String? get yearLabel => yearStart == null ? null : '$yearStart–${((yearStart! + 1) % 100).toString().padLeft(2, '0')}';

  /// A short name for the card: "Fall", "Winter", "Fall Inter", "Summer".
  String get shortName {
    final n = name.toLowerCase();
    switch (kind) {
      case SemesterKind.fall:
        return 'Fall';
      case SemesterKind.winter:
        return 'Winter';
      case SemesterKind.summer:
        return 'Summer';
      case SemesterKind.inter:
        if (n.contains('fall')) return 'Fall Inter';
        if (n.contains('winter')) return 'Winter Inter';
        if (n.contains('summer')) return 'Summer Inter';
        return 'Inter';
      case SemesterKind.other:
        // Drop the year and the word "Semester" so the card is not a wall of text.
        final cleaned = name.replaceAll(RegExp(r'\d{4}\s*[-–/]\s*\d{2,4}'), '').replaceAll(RegExp('semester', caseSensitive: false), '').trim();
        return cleaned.isEmpty ? name : cleaned;
    }
  }
}

class YearGroup {
  final int? yearStart;
  final String label; // "2025–26" or "Other"
  final int? studyYear; // 1 for a first-year student's first academic year, and so on
  final List<SemesterInfo> semesters;

  const YearGroup({required this.yearStart, required this.label, required this.studyYear, required this.semesters});
}

SemesterInfo parseSemester(Map<String, dynamic> raw) {
  final id = '${raw['id'] ?? ''}';
  final name = '${raw['name'] ?? id}'.trim();
  final lower = name.toLowerCase();

  int? year;
  final m = RegExp(r'(\d{4})\s*[-–/]\s*(\d{2,4})').firstMatch(name);
  if (m != null) {
    year = int.tryParse(m.group(1)!);
  } else {
    final single = RegExp(r'(20\d{2})').firstMatch(name);
    if (single != null) year = int.tryParse(single.group(1)!);
  }

  SemesterKind kind;
  // Whole word only: "Winter" contains the letters "inter".
  if (RegExp(r'\binter\b').hasMatch(lower)) {
    kind = SemesterKind.inter;
  } else if (lower.contains('winter')) {
    kind = SemesterKind.winter;
  } else if (lower.contains('fall')) {
    kind = SemesterKind.fall;
  } else if (lower.contains('summer')) {
    kind = SemesterKind.summer;
  } else {
    kind = SemesterKind.other;
  }
  return SemesterInfo(id: id, name: name, yearStart: year, kind: kind);
}

/// The year of study for [academicYearStart], from the registration number: "24BCE0001" joined
/// in 2024, so 2024 is year 1 and 2025 is year 2. Null when it cannot be worked out.
int? studyYearFor(String? regNo, int? academicYearStart) {
  if (regNo == null || academicYearStart == null) return null;
  final m = RegExp(r'^(\d{2})').firstMatch(regNo.trim());
  if (m == null) return null;
  final joined = 2000 + int.parse(m.group(1)!);
  final y = academicYearStart - joined + 1;
  return (y >= 1 && y <= 6) ? y : null;
}

/// Groups semesters by academic year, newest year first. Inside a year they run Fall, Winter,
/// Summer, then the inter-semesters. Semesters with no year go last under "Other".
List<YearGroup> groupSemesters(List<Map<String, dynamic>> raw, {String? regNo}) {
  const order = {SemesterKind.fall: 0, SemesterKind.winter: 1, SemesterKind.summer: 2, SemesterKind.inter: 3, SemesterKind.other: 4};
  final infos = raw.map(parseSemester).where((s) => s.id.isNotEmpty).toList();
  final byYear = <int?, List<SemesterInfo>>{};
  for (final s in infos) {
    byYear.putIfAbsent(s.yearStart, () => []).add(s);
  }
  final years = byYear.keys.toList()
    ..sort((a, b) {
      if (a == null) return 1;
      if (b == null) return -1;
      return b.compareTo(a);
    });
  return [
    for (final y in years)
      YearGroup(
        yearStart: y,
        label: y == null ? 'Other' : SemesterInfo(id: '', name: '', yearStart: y, kind: SemesterKind.other).yearLabel!,
        studyYear: studyYearFor(regNo, y),
        semesters: byYear[y]!..sort((a, b) => order[a.kind]!.compareTo(order[b.kind]!)),
      ),
  ];
}
