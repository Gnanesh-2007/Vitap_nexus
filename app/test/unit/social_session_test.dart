import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/social/fake_social_server.dart';
import 'package:vitap_nexus_app/social/social_backend.dart';
import 'package:vitap_nexus_app/social/social_session.dart';

void main() {
  test('the private key is made on the phone and the server only gets the public half', () async {
    final server = FakeSocialServer();
    final vault = MemoryKeyVault();
    final s = SocialSession(backend: server.client(), vault: vault);
    final me = await s.createAccount('Asha_21');
    final keys = (await vault.read())!;
    expect(me.username, 'asha_21');
    expect(me.publicKey, keys.publicKey);
    expect(me.publicKey, isNot(keys.privateKey));
  });

  test('a refused username leaves no stray key behind', () async {
    final server = FakeSocialServer();
    final vault = MemoryKeyVault();
    final s = SocialSession(backend: server.client(), vault: vault);
    await expectLater(s.createAccount('ab'), throwsA(isA<SocialException>()));
    expect(await vault.read(), isNull);
  });

  test('two real sessions chat and both read each other, with matching safety numbers', () async {
    final server = FakeSocialServer();
    final a = SocialSession(backend: server.client(), vault: MemoryKeyVault());
    final b = SocialSession(backend: server.client(), vault: MemoryKeyVault());
    final pa = await a.createAccount('asha');
    final pb = await b.createAccount('ravi');
    await a.backend.sendRequest('ravi');
    await b.backend.respond('asha', accept: true);

    await a.sendText(pb, '  see you at 5  ');
    final seenByB = await b.chat(pa).first;
    expect(seenByB.single.text, 'see you at 5');
    expect(seenByB.single.mine, isFalse);
    final seenByA = await a.chat(pb).first;
    expect(seenByA.single.mine, isTrue);

    expect(await a.safetyNumberWith(pb), await b.safetyNumberWith(pa));
    await a.sendText(pb, '   '); // blank messages are ignored
    expect((await a.chat(pb).first).length, 1);
  });

  test('a message sealed with a different key shows as unreadable, not as garbage', () async {
    final server = FakeSocialServer();
    final a = SocialSession(backend: server.client(), vault: MemoryKeyVault());
    final b = SocialSession(backend: server.client(), vault: MemoryKeyVault());
    final pa = await a.createAccount('asha');
    await b.createAccount('ravi');
    await a.backend.sendRequest('ravi');
    await b.backend.respond('asha', accept: true);
    await a.backend.send('ravi', 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA');
    final m = (await b.chat(pa).first).single;
    expect(m.readable, isFalse);
  });
}
