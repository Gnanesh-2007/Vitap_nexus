import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/utils/day_wise.dart';

Map<String, dynamic> row(String date, String status, {String time = '09:00 - 09:50', String slot = 'A1'}) =>
    {'date': date, 'status': status, 'day_time': time, 'slot': slot};

void main() {
  group('dates', () {
    test('reads the formats VTOP uses, in any letter case', () {
      expect(parseSessionDate('19-Aug-2026'), DateTime(2026, 8, 19));
      expect(parseSessionDate('19-AUG-2026'), DateTime(2026, 8, 19));
      expect(parseSessionDate('05/11/2025'), DateTime(2025, 11, 5));
      expect(parseSessionDate('2025-11-05'), DateTime(2025, 11, 5));
      expect(parseSessionDate('-'), isNull);
      expect(parseSessionDate('not a date'), isNull);
    });
  });

  group('statuses', () {
    test('present, absent and on duty are told apart', () {
      final s = parseSessions([row('01-Aug-2025', 'Present'), row('02-Aug-2025', 'Absent'), row('03-Aug-2025', 'On Duty'), row('04-Aug-2025', 'OD')]);
      expect(s.map((x) => x.status), [SessionStatus.present, SessionStatus.absent, SessionStatus.onDuty, SessionStatus.onDuty]);
      expect(s.map((x) => x.attended), [true, false, true, true]);
    });

    test('an unrecognised status is not quietly counted as attended', () {
      expect(parseSessions([row('01-Aug-2025', 'Medical?')]).single.status, SessionStatus.absent);
    });
  });

  group('summary', () {
    final rows = [
      row('01-Aug-2025', 'Present'),
      row('02-Aug-2025', 'Absent'),
      row('03-Aug-2025', 'On Duty'),
      row('04-Aug-2025', 'Present'),
      row('05-Aug-2025', 'Present'),
    ];

    test('counts and percentage (on duty counts as attended)', () {
      final s = summarize(parseSessions(rows));
      expect([s.total, s.present, s.absent, s.onDuty], [5, 3, 1, 1]);
      expect(s.percent, closeTo(80, 1e-9));
    });

    test('the streak counts back from the latest class', () {
      expect(summarize(parseSessions(rows)).currentStreak, 3); // OD, present, present
      expect(summarize(parseSessions(rows)).missedInARow, 0);
    });

    test('it works even if VTOP lists the newest class first', () {
      final s = summarize(parseSessions(rows.reversed.toList()));
      expect(s.currentStreak, 3);
    });

    test('a run of missed classes at the end is reported', () {
      final s = summarize(parseSessions([row('01-Aug-2025', 'Present'), row('02-Aug-2025', 'Absent'), row('03-Aug-2025', 'Absent')]));
      expect(s.missedInARow, 2);
      expect(s.currentStreak, 0);
    });

    test('an empty list is safe', () {
      final s = summarize(const []);
      expect([s.total, s.percent, s.currentStreak], [0, 0, 0]);
    });
  });

  group('months', () {
    final rows = [
      row('29-Jul-2025', 'Present'),
      row('02-Aug-2025', 'Absent'),
      row('01-Aug-2025', 'Present'),
      row('15-Sep-2025', 'Present'),
    ];

    test('newest month first, newest class first inside a month', () {
      final g = groupByMonth(parseSessions(rows));
      expect(g.map((m) => m.label), ['September 2025', 'August 2025', 'July 2025']);
      expect(g[1].sessions.map((s) => s.rawDate), ['02-Aug-2025', '01-Aug-2025']);
      expect(g[1].absent, 1);
      expect(g[1].attended, 1);
    });

    test('unreadable dates fall back to one list rather than being lost', () {
      final g = groupByMonth(parseSessions([row('?', 'Present'), row('?', 'Absent')]));
      expect(g.single.label, 'Sessions');
      expect(g.single.sessions.length, 2);
    });

    test('nothing is lost when some dates are unreadable', () {
      final g = groupByMonth(parseSessions([row('01-Aug-2025', 'Present'), row('?', 'Absent')]));
      expect(g.fold(0, (a, m) => a + m.sessions.length), 2);
    });
  });
}
