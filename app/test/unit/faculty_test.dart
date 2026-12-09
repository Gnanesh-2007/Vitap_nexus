import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/utils/faculty.dart';

void main() {
  test('the school is read from the field VTOP uses', () {
    expect(schoolOf({'school_or_centre': 'School of Law'}), 'School of Law');
    expect(schoolOf({'department': 'SCOPE'}), 'SCOPE');
    expect(schoolOf({'school_or_centre': '-'}), '');
    expect(schoolShort('School of Computer Science & Engineering'), 'SCOPE');
    expect(schoolShort('Centre for Design'), 'Design');
    expect(facultyLetter('Dr. Aastha Sathe'), 'A');
    expect(facultyLetter('Prof Sumanth'), 'S');
    expect(facultyLetter('Drishti Rao'), 'D');
  });
}
