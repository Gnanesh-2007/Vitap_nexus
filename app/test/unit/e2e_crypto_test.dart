import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/social/e2e_crypto.dart';

Future<({IdentityKeys a, IdentityKeys b, dynamic ka, dynamic kb})> pair() async {
  final a = await E2ECrypto.generateKeys();
  final b = await E2ECrypto.generateKeys();
  final ka = await E2ECrypto.sharedKey(myPrivateKey: a.privateKey, myPublicKey: a.publicKey, theirPublicKey: b.publicKey, myUsername: 'Asha', theirUsername: 'ravi');
  final kb = await E2ECrypto.sharedKey(myPrivateKey: b.privateKey, myPublicKey: b.publicKey, theirPublicKey: a.publicKey, myUsername: 'RAVI', theirUsername: 'asha');
  return (a: a, b: b, ka: ka, kb: kb);
}

void main() {
  test('a message sealed by one friend opens for the other, in both directions', () async {
    final p = await pair();
    final sealed = await E2ECrypto.encrypt(p.ka, 'meet at the library at 5?');
    expect(await E2ECrypto.decrypt(p.kb, sealed), 'meet at the library at 5?');
    final back = await E2ECrypto.encrypt(p.kb, 'ok, bring the notes');
    expect(await E2ECrypto.decrypt(p.ka, back), 'ok, bring the notes');
  });

  test('what the server stores does not contain the words', () async {
    final p = await pair();
    final sealed = await E2ECrypto.encrypt(p.ka, 'secret plan');
    expect(sealed.contains('secret'), isFalse);
    expect(sealed.length, greaterThan(20));
  });

  test('the same message sealed twice looks different each time', () async {
    final p = await pair();
    final one = await E2ECrypto.encrypt(p.ka, 'hi');
    final two = await E2ECrypto.encrypt(p.ka, 'hi');
    expect(one, isNot(two));
  });

  test('a third person with their own keys cannot read it', () async {
    final p = await pair();
    final eve = await E2ECrypto.generateKeys();
    final eveKey = await E2ECrypto.sharedKey(myPrivateKey: eve.privateKey, myPublicKey: eve.publicKey, theirPublicKey: p.a.publicKey, myUsername: 'eve', theirUsername: 'asha');
    final sealed = await E2ECrypto.encrypt(p.ka, 'private');
    expect(await E2ECrypto.decrypt(eveKey, sealed), isNull);
  });

  test('any tampering is detected', () async {
    final p = await pair();
    final sealed = await E2ECrypto.encrypt(p.ka, 'pay 100');
    final chars = sealed.split('');
    final i = chars.length ~/ 2;
    chars[i] = chars[i] == 'A' ? 'B' : 'A';
    expect(await E2ECrypto.decrypt(p.kb, chars.join()), isNull);
    expect(await E2ECrypto.decrypt(p.kb, 'not even base64 !!'), isNull);
    expect(await E2ECrypto.decrypt(p.kb, ''), isNull);
  });

  test('the safety number is the same for both friends and changes if a key is swapped', () async {
    final p = await pair();
    final fromA = await E2ECrypto.safetyNumber(p.a.publicKey, p.b.publicKey);
    final fromB = await E2ECrypto.safetyNumber(p.b.publicKey, p.a.publicKey);
    expect(fromA, fromB);
    expect(RegExp(r'^\d{5}( \d{5}){5}$').hasMatch(fromA), isTrue);
    final other = await E2ECrypto.generateKeys();
    expect(await E2ECrypto.safetyNumber(p.a.publicKey, other.publicKey), isNot(fromA));
  });

  test('emoji and non-English text survive', () async {
    final p = await pair();
    const msg = 'పరీక్ష రేపు 📚🔥 — ready?';
    expect(await E2ECrypto.decrypt(p.kb, await E2ECrypto.encrypt(p.ka, msg)), msg);
  });
}
