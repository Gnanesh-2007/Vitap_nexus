import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitap_nexus_app/screens/social_chat_screen.dart';
import 'package:vitap_nexus_app/social/chat_payload.dart';
import 'package:vitap_nexus_app/social/e2e_crypto.dart';
import 'package:vitap_nexus_app/social/fake_social_server.dart';
import 'package:vitap_nexus_app/social/photo_prep.dart';
import 'package:vitap_nexus_app/social/social_backend.dart';
import 'package:vitap_nexus_app/social/social_session.dart';

Future<void> settle(WidgetTester t, {int rounds = 6}) async {
  for (var i = 0; i < rounds; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pump(const Duration(milliseconds: 120));
  }
}

/// A small real JPEG with a recognisable pattern.
Uint8List sampleJpeg({int w = 64, int h = 48}) {
  final pic = img.Image(width: w, height: h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      pic.setPixelRgb(x, y, (x * 4) % 256, (y * 5) % 256, 120);
    }
  }
  return Uint8List.fromList(img.encodeJpg(pic, quality: 90));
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

  group('format and crypto', () {
    test('a photo message survives a round trip, and odd paths are refused', () {
      const good = 'asha/0123456789abcdef0123456789abcdef';
      final p = ChatPayload.decode(const ChatPayload.image(good, caption: 'whiteboard', replyTo: '4', quote: 'send notes?').encode());
      expect((p.isImage, p.imagePath, p.text, p.replyTo, p.quote), (true, good, 'whiteboard', '4', 'send notes?'));

      for (final bad in ['../secret/file0000', 'a/b', 'asha/../../etc/passwd', 'asha/has space 1234', '/abs/path12345678', 'x']) {
        expect(ChatPayload.validPath(bad), isFalse, reason: bad);
        final d = ChatPayload.decode('\u0001{"k":"i","p":"$bad","c":"x"}');
        expect(d.isImage, isFalse, reason: bad);
      }
    });

    test('bytes seal and open, and the wrong key or a damaged copy opens nothing', () async {
      final keys = await E2ECrypto.generateKeys();
      final other = await E2ECrypto.generateKeys();
      final k1 = await E2ECrypto.sharedKey(myPrivateKey: keys.privateKey, myPublicKey: keys.publicKey, theirPublicKey: other.publicKey, myUsername: 'a', theirUsername: 'b');
      final k2 = await E2ECrypto.sharedKey(myPrivateKey: other.privateKey, myPublicKey: other.publicKey, theirPublicKey: keys.publicKey, myUsername: 'b', theirUsername: 'a');
      final stranger = await E2ECrypto.generateKeys();
      final k3 = await E2ECrypto.sharedKey(myPrivateKey: stranger.privateKey, myPublicKey: stranger.publicKey, theirPublicKey: keys.publicKey, myUsername: 'c', theirUsername: 'a');

      final data = sampleJpeg();
      final sealed = await E2ECrypto.encryptBytes(k1, data);
      expect(sealed.length, greaterThan(data.length));
      expect(await E2ECrypto.decryptBytes(k2, sealed), data); // the friend's side
      expect(await E2ECrypto.decryptBytes(k3, sealed), isNull); // someone else
      final damaged = Uint8List.fromList(sealed)..[sealed.length ~/ 2] ^= 0xFF;
      expect(await E2ECrypto.decryptBytes(k2, damaged), isNull);
    });
  });

  group('shrinking', () {
    test('a big picture becomes a JPEG no larger than the limit, in the right shape', () async {
      final big = img.Image(width: 3200, height: 1600);
      img.fill(big, color: img.ColorRgb8(200, 80, 30));
      final out = await PhotoPrep.shrink(Uint8List.fromList(img.encodePng(big)));
      final decoded = img.decodeJpg(out!)!;
      expect(decoded.width, PhotoPrep.maxSide);
      expect(decoded.height, PhotoPrep.maxSide ~/ 2);

      final tall = img.Image(width: 900, height: 2400);
      final t = img.decodeJpg((await PhotoPrep.shrink(Uint8List.fromList(img.encodePng(tall))))!)!;
      expect(t.height, PhotoPrep.maxSide);
    });

    test('a small picture is not enlarged, and a non-picture is refused', () async {
      final out = img.decodeJpg((await PhotoPrep.shrink(sampleJpeg(w: 200, h: 100)))!)!;
      expect((out.width, out.height), (200, 100));
      expect(await PhotoPrep.shrink(Uint8List.fromList([1, 2, 3, 4, 5])), isNull);
    });
  });

  group('between two phones', () {
    test('the friend opens the photo, and the server only ever holds scrambled bytes', () async {
      final (server, asha, ravi, pa, pr) = await pair();
      final photo = sampleJpeg();
      await asha.sendImage(pr, photo, caption: ' notes ');

      final view = await ravi.chat(pa).first;
      expect(view.single.imagePath, isNotNull);
      expect(view.single.text, 'notes');
      expect(await ravi.loadImage(pa, view.single), photo);

      // what is stored carries no trace of a JPEG
      final stored = server.storedMedia.single;
      expect(stored.length, greaterThan(photo.length));
      expect(stored.take(3).toList(), isNot([0xFF, 0xD8, 0xFF]));
      final asText = String.fromCharCodes(stored);
      expect(asText.contains('JFIF'), isFalse);
    });

    test('a stranger cannot download it, and neither can a former friend', () async {
      final (server, asha, ravi, pa, pr) = await pair();
      final eve = SocialSession(backend: server.client(), vault: MemoryKeyVault());
      await eve.createAccount('eve');
      await asha.sendImage(pr, sampleJpeg());
      final path = (await ravi.chat(pa).first).single.imagePath!;

      await expectLater(eve.backend.downloadMedia(path), throwsA(isA<SocialException>()));
      await ravi.backend.downloadMedia(path); // a friend can

      await asha.backend.removeFriend('ravi');
      await expectLater(ravi.backend.downloadMedia(path), throwsA(isA<SocialException>()));
    });

    test('oversize photos are refused, and deleting the account removes its photos', () async {
      final (server, asha, ravi, pa, pr) = await pair();
      await expectLater(asha.sendImage(pr, Uint8List(SocialSession.maxPhotoBytes + 1)), throwsA(isA<SocialException>()));

      await asha.sendImage(pr, sampleJpeg());
      expect(server.storedMedia.length, 1);
      await asha.deleteAccount();
      expect(server.storedMedia, isEmpty);
    });

    test('replying to a photo quotes it as a photo', () async {
      final (_, asha, ravi, pa, pr) = await pair();
      await asha.sendImage(pr, sampleJpeg(), caption: 'board');
      final photoMsg = (await ravi.chat(pa).first).single;
      expect(photoMsg.preview, '📷 board');
      await ravi.sendText(pa, 'got it', replyTo: photoMsg);
      expect((await asha.chat(pr).first).last.quote, '📷 board');
    });
  });

  testWidgets('a photo shows in the chat with its caption and the same bubble menu', (t) async {
    t.view.physicalSize = const Size(900, 2200);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final (_, asha, ravi, pa, pr) = await pair();
    await asha.sendImage(pr, sampleJpeg(), caption: 'lab record');

    await t.pumpWidget(MaterialApp(home: SocialChatScreen(key: UniqueKey(), session: ravi, friend: pa)));
    await settle(t, rounds: 10);
    expect(find.text('lab record'), findsOneWidget);
    expect(find.byType(Image), findsWidgets);
    expect(find.byTooltip('Send a photo'), findsOneWidget);

    // long-press offers reply; copy is only for text, and this photo has a caption
    await t.longPress(find.text('lab record'));
    await settle(t, rounds: 2);
    expect(find.text('Reply'), findsOneWidget);
    await t.tap(find.text('Reply'));
    await settle(t, rounds: 2);
    expect(find.text('📷 lab record'), findsOneWidget); // the reply bar names it as a photo

    await t.pumpWidget(const SizedBox());
  });
}
