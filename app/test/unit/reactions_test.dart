import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitap_nexus_app/screens/social_chat_screen.dart';
import 'package:vitap_nexus_app/social/chat_payload.dart';
import 'package:vitap_nexus_app/social/fake_social_server.dart';
import 'package:vitap_nexus_app/social/social_backend.dart';
import 'package:vitap_nexus_app/social/social_session.dart';

Future<void> settle(WidgetTester t, {int rounds = 6}) async {
  for (var i = 0; i < rounds; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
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

  group('payload', () {
    test('plain text stays plain text, so older messages and phones are unaffected', () {
      expect(const ChatPayload.message('library at 5?').encode(), 'library at 5?');
      final p = ChatPayload.decode('hello there');
      expect(p.text, 'hello there');
      expect(p.isReaction, isFalse);
      expect(p.replyTo, isNull);
    });

    test('a reply and a reaction survive a round trip', () {
      final reply = ChatPayload.decode(const ChatPayload.message('yes!', replyTo: '12', quote: 'library at 5?').encode());
      expect((reply.text, reply.replyTo, reply.quote), ('yes!', '12', 'library at 5?'));

      final react = ChatPayload.decode(const ChatPayload.reaction('12', '👍').encode());
      expect(react.isReaction, isTrue);
      expect((react.reactTo, react.emoji), ('12', '👍'));
    });

    test('rubbish is shown as text instead of crashing, and typed control characters are stripped', () {
      expect(ChatPayload.decode('\u0001{not json').text, '{not json');
      expect(ChatPayload.decode('\u0001{"k":"r","to":5,"e":"x"}').isReaction, isFalse);
      expect(ChatPayload.decode(const ChatPayload.message('\u0001{"k":"r"}').encode()).isReaction, isFalse);
      expect(ChatPayload.snippet('a ' * 100).length, lessThanOrEqualTo(ChatPayload.maxQuote));
    });
  });

  group('between two phones', () {
    test('a reply carries the quoted words, sealed like any message', () async {
      final (_, asha, ravi, pa, pr) = await pair();
      await asha.sendText(pr, 'library at 5?');
      final first = (await ravi.chat(pa).first).single;
      await ravi.sendText(pa, 'yes, bring notes', replyTo: first);

      final seen = await asha.chat(pr).first;
      expect(seen.length, 2);
      expect(seen.last.text, 'yes, bring notes');
      expect(seen.last.replyTo, first.id);
      expect(seen.last.quote, 'library at 5?');
    });

    test('a reaction lands on its message, is hidden as a bubble, and toggles off', () async {
      final (_, asha, ravi, pa, pr) = await pair();
      await asha.sendText(pr, 'library at 5?');
      var msg = (await ravi.chat(pa).first).single;

      await ravi.react(pa, msg, '👍');
      var view = await asha.chat(pr).first;
      expect(view.where((m) => !m.hidden).length, 1); // still one visible message
      expect(view.first.reactions, {'ravi': '👍'});
      expect(view.last.hidden, isTrue); // the reaction itself is just a signal

      msg = (await ravi.chat(pa).first).first;
      await asha.react(pr, msg, '❤️'); // both react
      view = await ravi.chat(pa).first;
      expect(view.first.reactions, {'ravi': '👍', 'asha': '❤️'});

      await ravi.react(pa, view.first, '👍'); // the same emoji again takes it back
      view = await asha.chat(pr).first;
      expect(view.first.reactions, {'asha': '❤️'});

      await asha.react(pr, view.first, '😂'); // changing your reaction replaces it
      view = await ravi.chat(pa).first;
      expect(view.first.reactions, {'asha': '😂'});
    });

    test('reactions never disturb the read marks or crash on a missing target', () async {
      final (_, asha, ravi, pa, pr) = await pair();
      await asha.sendText(pr, 'one');
      final m = (await ravi.chat(pa).first).single;
      await ravi.react(pa, m, '🙏');
      // a reaction to something that does not exist is simply ignored
      await asha.backend.send('ravi', 'garbage that is not sealed');
      final view = await ravi.chat(pa).first;
      expect(view.where((x) => !x.hidden && x.readable).length, 1);
    });
  });

  testWidgets('long-press a message, react, then reply; both show up', (t) async {
    t.view.physicalSize = const Size(900, 2200);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final (_, asha, ravi, pa, pr) = await pair();
    await asha.sendText(pr, 'library at 5?');

    await t.pumpWidget(MaterialApp(home: SocialChatScreen(key: UniqueKey(), session: ravi, friend: pa)));
    await settle(t);
    expect(find.text('library at 5?'), findsOneWidget);

    // react with a thumbs up
    await t.longPress(find.text('library at 5?'));
    await settle(t, rounds: 2);
    expect(find.text('Reply'), findsOneWidget);
    await t.tap(find.text('👍'));
    await settle(t, rounds: 8);
    expect(find.text('👍'), findsOneWidget); // now shown as a small chip under the message

    // reply to it
    await t.longPress(find.text('library at 5?'));
    await settle(t, rounds: 2);
    await t.tap(find.text('Reply'));
    await settle(t, rounds: 2);
    expect(find.text('Replying to @asha'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'yes!');
    await t.pump(const Duration(milliseconds: 300)); // the send button wakes up once there is text
    await t.tap(find.byIcon(Icons.send_rounded));
    await settle(t, rounds: 8);

    expect(find.text('yes!'), findsOneWidget);
    expect(find.text('Replying to @asha'), findsNothing); // the reply bar closes once sent
    expect(find.text('library at 5?'), findsNWidgets(2)); // the message and the quote inside the reply

    await t.pumpWidget(const SizedBox());
  });
}
