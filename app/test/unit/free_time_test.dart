import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitap_nexus_app/screens/free_time_screen.dart';
import 'package:vitap_nexus_app/social/fake_social_server.dart';
import 'package:vitap_nexus_app/social/free_time.dart';
import 'package:vitap_nexus_app/social/social_backend.dart';
import 'package:vitap_nexus_app/social/social_session.dart';

const _h = 60;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('BusyWeek', () {
    test('merges overlapping and touching classes and drops empty ones', () {
      final w = BusyWeek({
        1: [(10 * _h, 11 * _h), (9 * _h, 10 * _h), (10 * _h + 30, 12 * _h), (13 * _h, 13 * _h)],
      });
      expect(w.days[1], [(9 * _h, 12 * _h)]);
    });

    test('free slots are the gaps inside the day, at least 30 minutes', () {
      final w = BusyWeek({
        1: [(9 * _h, 9 * _h + 50), (10 * _h, 10 * _h + 50), (14 * _h, 15 * _h + 40)],
      });
      expect(w.freeSlots(1), [
        (8 * _h, 9 * _h), // before the first class
        (10 * _h + 50, 14 * _h), // the long gap
        (15 * _h + 40, 19 * _h), // after the last
      ]);
      // the ten minutes between 9:50 and 10:00 are too short to count
      expect(w.freeSlots(1).any((s) => s.$1 == 9 * _h + 50), isFalse);
      expect(w.freeSlots(2), [(8 * _h, 19 * _h)]); // a day with no classes
    });

    test('together keeps only the time both of you are free', () {
      final a = BusyWeek({1: [(9 * _h, 11 * _h)]});
      final b = BusyWeek({1: [(10 * _h, 12 * _h), (15 * _h, 16 * _h)]});
      expect(BusyWeek.together(a, b, 1), [(12 * _h, 15 * _h), (16 * _h, 19 * _h), (8 * _h, 9 * _h)]..sort((x, y) => x.$1.compareTo(y.$1)));
    });

    test('status says in class until the end, or free until the next class', () {
      final w = BusyWeek({4: [(10 * _h, 10 * _h + 50), (14 * _h, 15 * _h)]}); // Thursday
      DateTime thu(int h, int m) => DateTime(2026, 11, 12, h, m); // 12 Nov 2026 is a Thursday
      expect(w.statusAt(thu(10, 20)).label, 'In class · till 10:50 am');
      expect(w.statusAt(thu(11, 0)).label, 'Free now · till 2:00 pm');
      expect(w.statusAt(thu(16, 0)).label, 'Free · done for today');
      expect(w.statusAt(DateTime(2026, 11, 13, 10, 20)).label, 'No classes today'); // Friday has none
    });

    test('survives a round trip and ignores rubbish', () {
      final w = BusyWeek({2: [(540, 590)]});
      expect(BusyWeek.fromJson(w.toJson())!.days[2], [(540, 590)]);
      expect(BusyWeek.fromJson('not json'), isNull);
      expect(BusyWeek.fromJson('{"d":5}'), isNull);
    });

    test('reads the hours from the timetable the widgets already use, and nothing else', () {
      const snap = '{"days":{"1":[{"n":"Operating Systems","c":"CSE2005","v":"AB1-204","s":600,"e":650,"t":"ETH"}]}}';
      final w = BusyWeek.fromSnapshot(snap);
      expect(w.days[1], [(600, 650)]);
      expect(w.toJson().contains('Operating'), isFalse);
      expect(w.toJson().contains('AB1'), isFalse);
    });
  });

  group('sharing between two phones', () {
    test('the friend can read it, the server holds nothing readable, stopping removes it', () async {
      final server = FakeSocialServer();
      final asha = SocialSession(backend: server.client(), vault: MemoryKeyVault());
      final ravi = SocialSession(backend: server.client(), vault: MemoryKeyVault());
      await asha.createAccount('asha');
      final pr = await ravi.createAccount('ravi');
      final pa = (await asha.profile())!;
      await asha.backend.sendRequest('ravi');
      await ravi.backend.respond('asha', accept: true);

      expect(await ravi.friendSchedule(pa), isNull); // nothing shared yet

      final week = BusyWeek({1: [(9 * _h, 10 * _h)]});
      await asha.startSharing(pr, week);
      expect(await asha.sharingWith(), {'ravi'});

      final seen = (await ravi.friendSchedule(pa))!;
      expect(seen.week.days[1], [(9 * _h, 10 * _h)]);

      // what the server holds is sealed
      final blob = (await ravi.backend.friendSchedule('asha'))!;
      expect(blob.sealed.contains('540'), isFalse);
      expect(blob.sealed.contains('"d"'), isFalse);

      // sharing is one way: asha cannot see ravi's unless ravi shares
      expect(await asha.friendSchedule(pr), isNull);

      await asha.stopSharing(pr);
      expect(await ravi.friendSchedule(pa), isNull);
      expect(await asha.sharingWith(), isEmpty);
    });

    test('only friends can share, and removing a friend removes the copy', () async {
      final server = FakeSocialServer();
      final asha = SocialSession(backend: server.client(), vault: MemoryKeyVault());
      final ravi = SocialSession(backend: server.client(), vault: MemoryKeyVault());
      await asha.createAccount('asha');
      final pr = await ravi.createAccount('ravi');
      final pa = (await asha.profile())!;

      await expectLater(asha.startSharing(pr, BusyWeek({1: [(540, 600)]})), throwsA(isA<SocialException>()));

      await asha.backend.sendRequest('ravi');
      await ravi.backend.respond('asha', accept: true);
      await asha.startSharing(pr, BusyWeek({1: [(540, 600)]}));
      expect(await ravi.friendSchedule(pa), isNotNull);

      await asha.backend.removeFriend('ravi');
      expect(await ravi.friendSchedule(pa), isNull);
    });
  });

  testWidgets('the free time screen shows a friend as free or busy and offers shared gaps', (t) async {
    t.view.physicalSize = const Size(900, 2200);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final server = FakeSocialServer();
    final me = SocialSession(backend: server.client(), vault: MemoryKeyVault());
    final ravi = SocialSession(backend: server.client(), vault: MemoryKeyVault());
    await me.createAccount('asha');
    final pr = await ravi.createAccount('ravi');
    final pa = (await me.profile())!;
    await me.backend.sendRequest('ravi');
    await ravi.backend.respond('asha', accept: true);

    // ravi has class every day from 9 to 10; asha's phone knows her own timetable too
    final everyDay = BusyWeek({for (var d = 0; d < 7; d++) d: [(9 * _h, 10 * _h)]});
    await ravi.startSharing(pa, everyDay);
    SharedPreferences.setMockInitialValues({
      'nexus_widget_snapshot': '{"days":{${[for (var d = 0; d < 7; d++) '"$d":[{"s":660,"e":720}]'].join(',')}}}',
    });

    await t.pumpWidget(MaterialApp(home: FreeTimeScreen(session: me, friend: pr)));
    for (var i = 0; i < 4; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await t.pump(const Duration(milliseconds: 120));
    }
    expect(find.text('@ravi'), findsOneWidget);
    expect(find.textContaining('Updated'), findsOneWidget);
    expect(find.text('Free together'), findsOneWidget);
    expect(find.text('Share my class hours with @ravi'), findsOneWidget);
  });
}
