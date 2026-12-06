/// End-to-end encryption for one-to-one chat. Pure Dart, no Flutter.
///
/// How it works, in plain words:
///  * Each phone makes a key pair once. The PUBLIC half is uploaded so friends can find it; the
///    PRIVATE half never leaves the phone.
///  * Two friends each combine their own private key with the other's public key (X25519). Both
///    arrive at the same secret, which the server never sees.
///  * That secret is turned into a message key (HKDF-SHA256), and every message is sealed with
///    AES-256-GCM using a fresh random nonce. GCM also detects any tampering.
///
/// What this does NOT give: forward secrecy (one key per pair, not per message), or a way to
/// recover history if the phone is lost. The server can still see who talks to whom and when.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// A person's long-term key pair, as base64 text so it can be stored easily.
class IdentityKeys {
  final String publicKey;
  final String privateKey;
  const IdentityKeys({required this.publicKey, required this.privateKey});
}

/// Everything that follows from one recovery code: the same code always gives the same keys, so a
/// new phone can rebuild them. [serverSecret] proves ownership to the server, which only ever
/// stores [serverHash] (a fingerprint of it), never the code or the secret.
class RecoveryMaterial {
  final String code;
  final IdentityKeys keys;
  final String serverSecret;
  final String serverHash;
  const RecoveryMaterial({required this.code, required this.keys, required this.serverSecret, required this.serverHash});
}

class E2ECrypto {
  E2ECrypto._();

  static const _b32 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

  /// A new random recovery code: 24 letters and digits (120 bits), shown as six groups of four.
  static String newRecoveryCode() {
    final r = Random.secure();
    final chars = [for (var i = 0; i < 24; i++) _b32[r.nextInt(32)]];
    return _group(chars.join());
  }

  static String _group(String c) => [for (var i = 0; i < c.length; i += 4) c.substring(i, i + 4)].join('-');

  /// Tidies what a person typed (case, spaces, dashes, look-alike digits). Null if it cannot be a code.
  static String? _cleanCode(String raw) {
    final c = raw.toUpperCase().replaceAll('0', 'O').replaceAll('1', 'I').replaceAll('8', 'B').replaceAll(RegExp(r'[^A-Z2-7]'), '');
    return c.length == 24 ? c : null;
  }

  static String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

  /// Turns a recovery code into keys and server proof. Null when the code is malformed.
  static Future<RecoveryMaterial?> fromRecoveryCode(String raw) async {
    final clean = _cleanCode(raw);
    if (clean == null) return null;
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    Future<List<int>> derive(String info) async => (await hkdf.deriveKey(
          secretKey: SecretKey(utf8.encode(clean)),
          nonce: utf8.encode('nexus-recovery-v1'),
          info: utf8.encode(info),
        )).extractBytes();
    final pair = await _x25519.newKeyPairFromSeed(await derive('identity'));
    final pub = await pair.extractPublicKey();
    final priv = await pair.extractPrivateKeyBytes();
    final proof = await derive('server-proof');
    final hash = await Sha256().hash(proof);
    return RecoveryMaterial(
      code: _group(clean),
      keys: IdentityKeys(publicKey: _b64(pub.bytes), privateKey: _b64(priv)),
      serverSecret: _hex(proof),
      serverHash: _hex(hash.bytes),
    );
  }

  static final _x25519 = X25519();
  static final _aes = AesGcm.with256bits();
  static const _version = 1; // first byte of every sealed message, so the format can change later

  static String _b64(List<int> bytes) => base64Url.encode(bytes);
  static List<int> _unb64(String s) => base64Url.decode(s);

  /// Makes a new key pair. Call once per account and keep the private key in secure storage.
  static Future<IdentityKeys> generateKeys() async {
    final pair = await _x25519.newKeyPair();
    final pub = await pair.extractPublicKey();
    final priv = await pair.extractPrivateKeyBytes();
    return IdentityKeys(publicKey: _b64(pub.bytes), privateKey: _b64(priv));
  }

  /// The message key two friends share. Both sides get the same one, whichever way round the
  /// usernames are given.
  static Future<SecretKey> sharedKey({
    required String myPrivateKey,
    required String myPublicKey,
    required String theirPublicKey,
    required String myUsername,
    required String theirUsername,
  }) async {
    final pair = SimpleKeyPairData(
      _unb64(myPrivateKey),
      publicKey: SimplePublicKey(_unb64(myPublicKey), type: KeyPairType.x25519),
      type: KeyPairType.x25519,
    );
    final secret = await _x25519.sharedSecretKey(
      keyPair: pair,
      remotePublicKey: SimplePublicKey(_unb64(theirPublicKey), type: KeyPairType.x25519),
    );
    final names = [myUsername.toLowerCase(), theirUsername.toLowerCase()]..sort();
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    return hkdf.deriveKey(
      secretKey: secret,
      nonce: utf8.encode('nexus-chat-v1'),
      info: utf8.encode(names.join('|')),
    );
  }

  /// A private meeting-place name for one pair of friends, for things that are live and never
  /// stored (the typing indicator). It comes from their shared secret, so nobody else can work it
  /// out, and it reveals nothing about the secret.
  static Future<String> roomId(SecretKey key) async {
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 16);
    final k = await hkdf.deriveKey(secretKey: key, nonce: utf8.encode('nexus-typing-v1'), info: utf8.encode('room'));
    return _hex(await k.extractBytes());
  }

  /// Seals raw bytes (a photo). The result is safe to store on a server: version byte, nonce,
  /// ciphertext, tag.
  static Future<Uint8List> encryptBytes(SecretKey key, List<int> data) async {
    final box = await _aes.encrypt(data, secretKey: key);
    return Uint8List.fromList([_version, ...box.nonce, ...box.cipherText, ...box.mac.bytes]);
  }

  /// Opens sealed bytes. Null if they were tampered with, are damaged, or the key is wrong.
  static Future<Uint8List?> decryptBytes(SecretKey key, List<int> data) async {
    try {
      if (data.length < 1 + 12 + 16 || data[0] != _version) return null;
      final nonce = data.sublist(1, 13);
      final mac = Mac(data.sublist(data.length - 16));
      final cipher = data.sublist(13, data.length - 16);
      return Uint8List.fromList(await _aes.decrypt(SecretBox(cipher, nonce: nonce, mac: mac), secretKey: key));
    } catch (_) {
      return null;
    }
  }

  /// Seals [text]. The result is safe to store on a server.
  static Future<String> encrypt(SecretKey key, String text) async => _b64(await encryptBytes(key, utf8.encode(text)));

  /// Opens a sealed message. Returns null if it was tampered with, is damaged, or the key is wrong.
  static Future<String?> decrypt(SecretKey key, String sealed) async {
    try {
      final clear = await decryptBytes(key, _unb64(sealed));
      return clear == null ? null : utf8.decode(clear);
    } catch (_) {
      return null;
    }
  }

  /// A short code both friends see, built from both public keys. If the two phones show the same
  /// code, nobody swapped a key in between. Same on both sides.
  static Future<String> safetyNumber(String publicKeyA, String publicKeyB) async {
    final keys = [publicKeyA, publicKeyB]..sort();
    final hash = await Sha256().hash(utf8.encode(keys.join('|')));
    final digits = StringBuffer();
    for (var i = 0; i < 6; i++) {
      final n = (hash.bytes[i * 2] << 8) | hash.bytes[i * 2 + 1];
      digits.write((n % 100000).toString().padLeft(5, '0'));
      if (i < 5) digits.write(' ');
    }
    return digits.toString();
  }
}
