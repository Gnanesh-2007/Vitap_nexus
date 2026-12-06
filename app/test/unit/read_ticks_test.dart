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

Future<(SocialSession, SocialSession, SocialProfile, SocialProfile)> pair() async {
  final server = FakeSocialServer();
  final asha = SocialSession(backend: server.client(), vault: MemoryKeyVault());
  final ravi = SocialSession(backend: server.client(), vault: MemoryKeyVault());
  final pa = await asha.createAccount('asha');
  final pr = await ravi.createAccount('ravi');
  await asha.backend.sendRequest('ravi');
  await ravi.backend.respond('asha', accept: true);
  return (asha, ravi, pa, pr);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('unread counts go up with new messages and clear when read', () async {
    final (asha, ravi, pa, pr) = await pair();
    expect(await ravi.unread(), isEmpty);
    await asha.sendText(pr, 'one');
    await asha.sendText(pr, 'two');
    await asha.sendText(pr, 'three');
    expect(await ravi.unread(), {'asha': 3});
    expect(await asha.unread(), isEmpty); // your own messages are never "unread" for you

    final seen = (await ravi.chat(pa).first);
    await ravi.markSeen(pa, seen[1].number); // read the first two
    expect(await ravi.unread(), {'asha': 1});
    await ravi.markSeen(pa, seen.last.number);
    expect(await ravi.unread(), isEmpty);
  });

  test('with receipts on the sender sees the double tick, with them off they do not', () async {
    final (asha, ravi, pa, pr) = await pair();
    await asha.sendText(pr, 'hello');
    final id = (await ravi.chat(pa).first).single.number;

    await ActivityStatus.set(false);
    await ravi.markSeen(pa, id);
    expect((await asha.readState(pr)).theirRead, 0); // read, but not shown
    expect(await ravi.unread(), isEmpty); // ...and ravi's own count still cleared

    await ActivityStatus.set(true);
    await ravi.markSeen(pa, id);
    expect((await asha.readState(pr)).theirRead, id);
  });

  test('a mark can never go backwards or past what was actually sent', () async {
    final (asha, ravi, pa, pr) = await pair();
    await asha.sendText(pr, 'a');
    await asha.sendText(pr, 'b');
    final ids = [for (final m in await ravi.chat(pa).first) m.number];
    await ravi.markSeen(pa, ids.last);
    await ravi.markSeen(pa, ids.first); // an older mark changes nothing
    expect((await ravi.readState(pa)).myRead, ids.last);
    await ravi.markSeen(pa, 9999); // cannot claim to have read what does not exist
    expect((await ravi.readState(pa)).myRead, ids.last);
  });

  testWidgets('opening the chat marks it read and the sender sees two ticks', (t) async {
    t.view.physicalSize = const Size(900, 2200);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final (asha, ravi, pa, pr) = await pair();
    await asha.sendText(pr, 'library at 5?');

    // asha's chat first: her message has one tick
    await t.pumpWidget(MaterialApp(home: SocialChatScreen(key: UniqueKey(), session: asha, friend: pr)));
    await settle(t);
    expect(find.byIcon(Icons.done_rounded), findsOneWidget);
    expect(find.byIcon(Icons.done_all_rounded), findsNothing);

    // ravi opens the conversation (his chat marks it read)
    await t.pumpWidget(MaterialApp(home: SocialChatScreen(key: UniqueKey(), session: ravi, friend: pa)));
    await settle(t);
    // marking as read talks to the settings store and the server, which needs real time
    for (var i = 0; i < 10 && (await t.runAsync(() => ravi.unread()))!.isNotEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await t.pump();
    }
    expect(await t.runAsync(() => ravi.unread()), isEmpty);

    // back on asha's phone the tick has become two
    await t.pumpWidget(MaterialApp(home: SocialChatScreen(key: UniqueKey(), session: asha, friend: pr)));
    await settle(t);
    expect(find.byIcon(Icons.done_all_rounded), findsOneWidget);
  });
}
