/// Small helpers for the faculty directory.
library;

/// The school or centre, whatever the field is called where the record came from.
String schoolOf(Map f) {
  for (final key in ['school_or_centre', 'school', 'department']) {
    final v = (f[key] ?? '').toString().trim();
    if (v.isNotEmpty && v != '-') return v;
  }
  return '';
}

const _short = {
  'school of computer science & engineering': 'SCOPE',
  'school of electronics engineering': 'SENSE',
  'school of mechanical engineering': 'SMEC',
  'school of advanced sciences': 'SAS',
  'school of social sciences and humanities': 'VISH',
  'vit-ap school of business': 'VSB',
  'school of business': 'VSB',
  'school of law': 'VSL',
};

/// "SCOPE" for a long school name; a name we do not know loses its "School of".
String schoolShort(String school) =>
    _short[school.toLowerCase().trim()] ?? school.replaceFirst(RegExp(r'^(School|Centre|Center) (of|for) ', caseSensitive: false), '');

/// The first letter of the actual name, past "Dr." or "Prof".
String facultyLetter(String name) {
  final bare = name.trim().replaceFirst(RegExp(r'^(dr|prof|mr|mrs|ms)\b\.?\s*', caseSensitive: false), '');
  final m = RegExp('[A-Za-z]').firstMatch(bare);
  return m == null ? '#' : m.group(0)!.toUpperCase();
}
