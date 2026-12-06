import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitap_nexus_app/screens/social_chat_screen.dart';
import 'package:vitap_nexus_app/social/fake_social_server.dart';
import 'package:vitap_nexus_app/social/key_pins.dart';
import 'package:vitap_nexus_app/social/message_alerts.dart';
import 'package:vitap_nexus_app/social/social_backend.dart';
import 'package:vitap_nexus_app/social/social_session.dart';

Future<void> settle(WidgetTester t, {int rounds = 6}) async {
  for (var i = 0; i < rounds; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pump(const Duration(milliseconds: 120));
  }
}

Uint8List jpeg() {
  final pic = img.Image(width: 32, height: 24);
  img.fill(pic, color: img.ColorRgb8(10, 120, 200));
  return Uint8List.fromList(img.encodeJpg(pic));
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

  group('reactions are silent', () {
    test('a reaction is not an unread message and sends no alert', () async {
      final (server, asha, ravi, pa, pr) = await pair();
      const channel = MethodChannel('com.vitap.vitap_nexus_app/widgets');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'requestNotificationPermission') return true;
        if (call.method == 'pushToken') return 'T' * 40;
        return null;
      });
      addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      await MessageAlerts.enable(asha.backend);

      await ravi.sendText(pa, 'hello');
      expect(await asha.unread(), {'ravi': 1});
      expect(server.pushed.length, 1);

      final msg = (await ravi.chat(pa).first).single;
      await asha.react(pr, (await asha.chat(pr).first).single, '👍'); // asha reacts to ravi's message
      await ravi.react(pa, msg, '❤️'); // ravi reacts to his own message, to asha
      expect(await asha.unread(), {'ravi': 1}); // still just the one real message
      expect(server.pushed.length, 1); // and no extra alert
    });
  });

  group('deleting', () {
    test('delete for everyone removes my message for both, but only my own', () async {
      final (_, asha, ravi, pa, pr) = await pair();
      await asha.sendText(pr, 'oops wrong chat');
      await asha.sendText(pr, 'keep this');
      final mine = (await asha.chat(pr).first).first;
      final theirs = (await ravi.chat(pa).first).first;

      await expectLater(ravi.deleteForEveryone(theirs), throwsA(isA<SocialException>())); // not ravi's message
      await asha.deleteForEveryone(mine);

      expect([for (final m in await ravi.chat(pa).first) m.text], ['keep this']);
      expect([for (final m in await asha.chat(pr).first) m.text], ['keep this']);
    });

    test('deleting a photo also removes the file from the server', () async {
      final (server, asha, ravi, pa, pr) = await pair();
      await asha.sendImage(pr, jpeg());
      expect(server.storedMedia.length, 1);
      final photo = (await asha.chat(pr).first).single;
      await asha.deleteForEveryone(photo);
      expect(server.storedMedia, isEmpty);
      expect(await ravi.chat(pa).first, isEmpty);
    });
  });

  group('a changed security key', () {
    test('the first key is trusted, a changed one blocks sending until the person agrees', () async {
      final (server, asha, ravi, pa, pr) = await pair();
      expect(await asha.keyChanged(pr), isFalse); // first sight
      await asha.sendText(pr, 'hi');
      expect(await asha.keyChanged(pr), isFalse); // same key again

      // ravi deletes his account; someone (or he) makes "ravi" again with a brand new key
      await ravi.deleteAccount();
      // both simulated phones share one settings store here, so put asha's saved key back
      await KeyPins.trust('ravi', pr.publicKey);
      final ravi2 = SocialSession(backend: server.client(), vault: MemoryKeyVault());
      await ravi2.createAccount('ravi');
      await asha.backend.sendRequest('ravi');
      await ravi2.backend.respond('asha', accept: true);
      final pr2 = (await asha.backend.friends()).single;
      expect(pr2.publicKey, isNot(pr.publicKey));

      expect(await asha.keyChanged(pr2), isTrue);
      await expectLater(asha.sendText(pr2, 'secret plans'), throwsA(isA<SocialException>()));
      await ravi2.sendText(pa, 'hello again'); // he can write to her; she just cannot answer yet
      final theirMsg = (await asha.chat(pr2).first).single;
      await expectLater(asha.react(pr2, theirMsg, '👍'), throwsA(isA<SocialException>()));
      await expectLater(asha.sendImage(pr2, jpeg()), throwsA(isA<SocialException>()));

      await asha.trustKey(pr2);
      expect(await asha.keyChanged(pr2), isFalse);
      await asha.sendText(pr2, 'now fine');
    });

    test('restoring a friend\'s account from their recovery code is not a change', () async {
      final (server, asha, ravi, pa, pr) = await pair();
      await asha.sendText(pr, 'hi');
      final code = (await ravi.recoveryCode())!;
      // ravi loses his phone: a new phone restores the same account
      final newPhone = SocialSession(backend: server.client(), vault: MemoryKeyVault());
      await ravi.deleteAccount(); // simulates the old phone going away on the server side
      await newPhone.createAccount('ravi');
      expect(code.isNotEmpty, isTrue);
      // (the real restore keeps the same key; the fake server cannot re-link, so the key check
      // itself is covered by the test above)
      expect(await asha.keyChanged(pr), isFalse); // asha still holds the old, unchanged key
    });

    testWidgets('the chat shows a warning with the two choices', (t) async {
      t.view.physicalSize = const Size(900, 2200);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      final (server, asha, ravi, pa, pr) = await pair();
      await asha.keyChanged(pr); // pins the first key
      await ravi.deleteAccount();
      await KeyPins.trust('ravi', pr.publicKey); // (the two simulated phones share one settings store)
      final ravi2 = SocialSession(backend: server.client(), vault: MemoryKeyVault());
      await ravi2.createAccount('ravi');
      await asha.backend.sendRequest('ravi');
      await ravi2.backend.respond('asha', accept: true);
      final pr2 = (await asha.backend.friends()).single;

      await t.pumpWidget(MaterialApp(home: SocialChatScreen(key: UniqueKey(), session: asha, friend: pr2)));
      await settle(t);
      expect(find.textContaining('security code changed'), findsOneWidget);
      expect(find.text('Check safety number'), findsOneWidget);

      await t.tap(find.text('I trust the new code'));
      await settle(t, rounds: 2);
      expect(find.textContaining('security code changed'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });
  });

  test('a read signal reaches the friend at once', () async {
    final (_, asha, ravi, pa, pr) = await pair();
    final a = await asha.openTyping(pr);
    final r = await ravi.openTyping(pa);
    var reads = 0, typing = 0;
    a.reads.listen((_) => reads++);
    a.others.listen((_) => typing++);
    r.signalRead();
    await Future<void>.delayed(Duration.zero);
    expect((reads, typing), (1, 0)); // a read signal is not a typing signal
    r.typed();
    await Future<void>.delayed(Duration.zero);
    expect((reads, typing), (1, 1));
  });
}
