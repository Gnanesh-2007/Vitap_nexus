import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/social/e2e_crypto.dart';
import 'package:vitap_nexus_app/social/fake_social_server.dart';
import 'package:vitap_nexus_app/social/social_backend.dart';
import 'package:vitap_nexus_app/social/social_session.dart';

void main() {
  test('a recovery code is 24 characters in six groups, and never repeats', () {
    final a = E2ECrypto.newRecoveryCode(), b = E2ECrypto.newRecoveryCode();
    expect(RegExp(r'^([A-Z2-7]{4}-){5}[A-Z2-7]{4}$').hasMatch(a), isTrue);
    expect(a, isNot(b));
  });

  test('the same code always gives the same keys, however it is typed', () async {
    final code = E2ECrypto.newRecoveryCode();
    final one = (await E2ECrypto.fromRecoveryCode(code))!;
    final two = (await E2ECrypto.fromRecoveryCode(code.toLowerCase().replaceAll('-', ' ')))!;
    expect(two.keys.publicKey, one.keys.publicKey);
    expect(two.keys.privateKey, one.keys.privateKey);
    expect(two.serverSecret, one.serverSecret);
    expect(one.serverHash, isNot(one.serverSecret));
    final other = (await E2ECrypto.fromRecoveryCode(E2ECrypto.newRecoveryCode()))!;
    expect(other.keys.publicKey, isNot(one.keys.publicKey));
  });

  test('a malformed code is rejected', () async {
    expect(await E2ECrypto.fromRecoveryCode('ABC'), isNull);
    expect(await E2ECrypto.fromRecoveryCode(''), isNull);
  });

  test('a new phone restores the account with the code and can read old chats', () async {
    final server = FakeSocialServer();
    final oldPhone = SocialSession(backend: server.client(), vault: MemoryKeyVault());
    final friend = SocialSession(backend: server.client(), vault: MemoryKeyVault());
    final me = await oldPhone.createAccount('asha');
    final pf = await friend.createAccount('ravi');
    await oldPhone.backend.sendRequest('ravi');
    await friend.backend.respond('asha', accept: true);
    await oldPhone.sendText(pf, 'see you at 5');
    final code = (await oldPhone.recoveryCode())!;

    // the old phone is gone; a new one starts empty
    final newVault = MemoryKeyVault();
    final newPhone = SocialSession(backend: server.client(), vault: newVault);
    final back = await newPhone.recoverAccount('Asha', code);
    expect(back.username, 'asha');
    expect(back.publicKey, me.publicKey);
    expect(await newPhone.recoveryCode(), code);
    final history = await newPhone.chat(pf).first;
    expect(history.single.text, 'see you at 5');
  });

  test('a wrong code or the wrong username does not restore anything', () async {
    final server = FakeSocialServer();
    final s = SocialSession(backend: server.client(), vault: MemoryKeyVault());
    await s.createAccount('asha');
    final fresh = SocialSession(backend: server.client(), vault: MemoryKeyVault());
    await expectLater(fresh.recoverAccount('asha', E2ECrypto.newRecoveryCode()), throwsA(isA<SocialException>()));
    await expectLater(fresh.recoverAccount('nobody', (await s.recoveryCode())!), throwsA(isA<SocialException>()));
    await expectLater(fresh.recoverAccount('asha', 'not a code'), throwsA(isA<SocialException>()));
    expect(await fresh.vault.read(), isNull);
  });
}
