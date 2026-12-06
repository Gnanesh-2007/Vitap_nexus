import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/social/e2e_crypto.dart';
import 'package:vitap_nexus_app/social/fake_social_server.dart';
import 'package:vitap_nexus_app/social/social_backend.dart';

Future<FakeSocialClient> join(FakeSocialServer s, String name) async {
  final c = s.client();
  await c.createAccount(username: name, publicKey: 'pk_$name');
  return c;
}

void main() {
  group('usernames', () {
    test('good and bad names', () {
      expect(UsernameRules.problem('asha_21'), isNull);
      expect(UsernameRules.problem('  Asha  '), isNull); // trimmed and lowercased
      expect(UsernameRules.problem('ab'), isNotNull);
      expect(UsernameRules.problem('1asha'), isNotNull);
      expect(UsernameRules.problem('as ha'), isNotNull);
      expect(UsernameRules.problem('a' * 21), isNotNull);
      expect(UsernameRules.problem('admin'), isNotNull);
      expect(UsernameRules.problem('24bce0001'), isNotNull); // looks like a registration number
    });

    test('names are unique whatever the case', () async {
      final s = FakeSocialServer();
      await join(s, 'asha');
      expect(() => s.client().createAccount(username: 'ASHA', publicKey: 'x'), throwsA(isA<SocialException>()));
    });
  });

  group('friend requests', () {
    test('request, accept, and then both see each other', () async {
      final s = FakeSocialServer();
      final asha = await join(s, 'asha'), ravi = await join(s, 'ravi');
      await asha.sendRequest('Ravi');
      expect(await asha.relationTo('ravi'), RelationState.requestSent);
      expect(await ravi.relationTo('asha'), RelationState.requestReceived);
      expect((await ravi.incomingRequests()).single.from, 'asha');
      await ravi.respond('asha', accept: true);
      expect((await asha.friends()).single.username, 'ravi');
      expect((await ravi.friends()).single.username, 'asha');
    });

    test('declining leaves no friendship and no trace', () async {
      final s = FakeSocialServer();
      final asha = await join(s, 'asha'), ravi = await join(s, 'ravi');
      await asha.sendRequest('ravi');
      await ravi.respond('asha', accept: false);
      expect(await asha.friends(), isEmpty);
      expect(await ravi.incomingRequests(), isEmpty);
    });

    test('cannot add yourself, a stranger who does not exist, or send twice', () async {
      final s = FakeSocialServer();
      final asha = await join(s, 'asha');
      await join(s, 'ravi');
      expect(() => asha.sendRequest('asha'), throwsA(isA<SocialException>()));
      expect(() => asha.sendRequest('nobody'), throwsA(isA<SocialException>()));
      await asha.sendRequest('ravi');
      expect(() => asha.sendRequest('ravi'), throwsA(isA<SocialException>()));
    });

    test('if both ask each other, they simply become friends', () async {
      final s = FakeSocialServer();
      final asha = await join(s, 'asha'), ravi = await join(s, 'ravi');
      await asha.sendRequest('ravi');
      await ravi.sendRequest('asha');
      expect(await asha.relationTo('ravi'), RelationState.friends);
    });

    test('there is no way to list everyone: only an exact username finds a person', () async {
      final s = FakeSocialServer();
      final asha = await join(s, 'asha');
      await join(s, 'ravi');
      expect((await asha.findExact('ravi'))?.username, 'ravi');
      expect(await asha.findExact('rav'), isNull); // no partial matches
      expect(await asha.findExact('asha'), isNull); // not yourself
    });

    test('request flooding is limited', () async {
      final s = FakeSocialServer();
      final asha = await join(s, 'asha');
      for (var i = 0; i < FakeSocialServer.requestsPerHour; i++) {
        await join(s, 'user_$i');
        await asha.sendRequest('user_$i');
      }
      await join(s, 'one_more');
      expect(() => asha.sendRequest('one_more'), throwsA(isA<SocialException>()));
    });
  });

  group('blocking', () {
    test('a blocked person cannot find you, ask you, or message you', () async {
      final s = FakeSocialServer();
      final asha = await join(s, 'asha'), ravi = await join(s, 'ravi');
      await asha.sendRequest('ravi');
      await ravi.respond('asha', accept: true);
      await asha.block('ravi');
      expect(await asha.friends(), isEmpty);
      expect(await ravi.findExact('asha'), isNull); // looks like she does not exist
      expect(() => ravi.sendRequest('asha'), throwsA(isA<SocialException>()));
      expect(() => ravi.send('asha', 'hello'), throwsA(isA<SocialException>()));
    });

    test('reports are kept', () async {
      final s = FakeSocialServer();
      final asha = await join(s, 'asha');
      await join(s, 'ravi');
      await asha.report('ravi', 'sent me rude messages');
      expect(s.reports.single.$2, 'ravi');
      expect(() => asha.report('ravi', '  '), throwsA(isA<SocialException>()));
    });
  });

  group('messages', () {
    test('only friends can message, and the server only ever holds sealed text', () async {
      final s = FakeSocialServer();
      final asha = await join(s, 'asha'), ravi = await join(s, 'ravi');
      expect(() => asha.send('ravi', 'hi'), throwsA(isA<SocialException>())); // not friends yet
      await asha.sendRequest('ravi');
      await ravi.respond('asha', accept: true);

      final keysA = await E2ECrypto.generateKeys(), keysR = await E2ECrypto.generateKeys();
      final ka = await E2ECrypto.sharedKey(myPrivateKey: keysA.privateKey, myPublicKey: keysA.publicKey, theirPublicKey: keysR.publicKey, myUsername: 'asha', theirUsername: 'ravi');
      final kr = await E2ECrypto.sharedKey(myPrivateKey: keysR.privateKey, myPublicKey: keysR.publicKey, theirPublicKey: keysA.publicKey, myUsername: 'ravi', theirUsername: 'asha');

      await asha.send('ravi', await E2ECrypto.encrypt(ka, 'library at 5?'));
      final seen = (await ravi.conversation('asha').first).single;
      expect(seen.sealed.contains('library'), isFalse); // the server never saw the words
      expect(await E2ECrypto.decrypt(kr, seen.sealed), 'library at 5?');
    });

    test('new messages arrive live on the stream', () async {
      final s = FakeSocialServer();
      final asha = await join(s, 'asha'), ravi = await join(s, 'ravi');
      await asha.sendRequest('ravi');
      await ravi.respond('asha', accept: true);
      final lengths = <int>[];
      final sub = ravi.conversation('asha').listen((m) => lengths.add(m.length));
      await Future<void>.delayed(Duration.zero);
      await asha.send('ravi', 'one');
      await asha.send('ravi', 'two');
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(lengths, [0, 1, 2]);
    });

    test('deleting the account removes friends, requests and messages', () async {
      final s = FakeSocialServer();
      final asha = await join(s, 'asha'), ravi = await join(s, 'ravi');
      await asha.sendRequest('ravi');
      await ravi.respond('asha', accept: true);
      await asha.send('ravi', 'sealed');
      await asha.deleteAccount();
      expect(await ravi.friends(), isEmpty);
      expect((await ravi.conversation('asha').first), isEmpty);
      expect(await ravi.findExact('asha'), isNull);
    });
  });
}
