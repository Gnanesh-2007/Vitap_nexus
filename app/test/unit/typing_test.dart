import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitap_nexus_app/screens/social_chat_screen.dart';
import 'package:vitap_nexus_app/social/fake_social_server.dart';
import 'package:vitap_nexus_app/social/activity_status.dart';
import 'package:vitap_nexus_app/social/social_backend.dart';
import 'package:vitap_nexus_app/social/social_session.dart';

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await t.pump(const Duration(milliseconds: 120));
  }
}

Future<(FakeSocialServer, SocialSession, SocialSession, SocialProfile, SocialProfile)> pair() async {
  final server = FakeSocialServer();
  final asha = SocialSession(backend: server.client(), vault: MemoryKeyVault());
  final ravi = SocialSession(backend: server.client(), vault: MemoryKeyVault());
  final pa = await asha.createAccount('asha');
  final pr = await ravi.createAccount('ravi');
  await asha.backend.sendRequest('ravi');
  await ravi.backend.respond('asha', accept: true);
  return (server, asha, ravi, pa, pr);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('both friends reach the same private room; another pair gets a different one', () async {
    final (server, asha, ravi, pa, pr) = await pair();
    final carol = SocialSession(backend: server.client(), vault: MemoryKeyVault());
    final pc = await carol.createAccount('carol');
    await ravi.backend.sendRequest('carol');
    await carol.backend.respond('ravi', accept: true);

    // the typing line is the same room from either side, so a signal crosses
    final a = await asha.openTyping(pr);
    final r = await ravi.openTyping(pa);
    var heardByRavi = 0, heardByAsha = 0, heardByCarol = 0;
    final c = await carol.openTyping((await ravi.profile())!); // carol <-> ravi: a different room
    r.others.listen((_) => heardByRavi++);
    a.others.listen((_) => heardByAsha++);
    c.others.listen((_) => heardByCarol++);

    a.typed();
    await Future<void>.delayed(Duration.zero);
    expect(heardByRavi, 1);
    expect(heardByAsha, 0); // you never hear yourself
    expect(heardByCarol, 0); // and nobody outside the pair hears anything
    expect(pc.username, 'carol');
  });

  testWidgets('the friend sees typing, it fades after a few seconds, and a new message clears it', (t) async {
    t.view.physicalSize = const Size(900, 2200);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final (_, asha, ravi, pa, pr) = await pair();

    await t.pumpWidget(MaterialApp(home: SocialChatScreen(key: UniqueKey(), session: ravi, friend: pa)));
    await settle(t);
    for (var i = 0; i < 8; i++) {
      // the line opens in the background: real time and the test clock have to take turns
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await t.pump();
    }
    expect(find.text('typing…'), findsNothing);
    expect(find.textContaining('End-to-end encrypted'), findsOneWidget);

    final line = (await t.runAsync(() => asha.openTyping(pr)))!;
    line.typed();
    await t.pump();
    await t.pump(const Duration(milliseconds: 20));
    expect(find.text('typing…'), findsOneWidget);
    expect(find.textContaining('End-to-end encrypted'), findsNothing);

    await t.pump(const Duration(seconds: 5));
    expect(find.text('typing…'), findsNothing); // they stopped

    line.typed();
    await t.pump();
    await t.pump(const Duration(milliseconds: 20));
    expect(find.text('typing…'), findsOneWidget);
    await t.runAsync(() => asha.sendText(pr, 'here!'));
    await settle(t);
    expect(find.text('here!'), findsOneWidget);
    expect(find.text('typing…'), findsNothing); // the message arrived

    await t.pumpWidget(const SizedBox());
  });

  testWidgets('writing sends typing, unless the person turned the indicator off', (t) async {
    t.view.physicalSize = const Size(900, 2200);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final (_, asha, ravi, pa, pr) = await pair();
    final listen = (await t.runAsync(() => ravi.openTyping(pa)))!;
    var heard = 0;
    listen.others.listen((_) => heard++);

    await t.pumpWidget(MaterialApp(home: SocialChatScreen(key: UniqueKey(), session: asha, friend: pr)));
    await settle(t);
    await t.enterText(find.byType(TextField), 'h');
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    expect(heard, 1);

    // switched off: the same typing sends nothing
    await ActivityStatus.set(false);
    await t.pumpWidget(MaterialApp(home: SocialChatScreen(key: UniqueKey(), session: asha, friend: pr)));
    await settle(t);
    await t.enterText(find.byType(TextField), 'hi');
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    expect(heard, 1);

    await t.pumpWidget(const SizedBox());
  });
}
