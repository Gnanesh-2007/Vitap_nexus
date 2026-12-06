import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitap_nexus_app/screens/social_chat_screen.dart';
import 'package:vitap_nexus_app/social/fake_social_server.dart';
import 'package:vitap_nexus_app/social/gallery_save.dart';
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

  group('photos expire', () {
    test('only photos older than the limit are removed, and only my own', () async {
      final (server, asha, ravi, pa, pr) = await pair();
      await asha.sendImage(pr, jpeg());
      await ravi.sendImage(pa, jpeg());
      expect(server.storedMedia.length, 2);

      expect(await asha.purgeOldPhotos(now: DateTime.now().add(const Duration(days: 29))), 0); // too soon
      expect(server.storedMedia.length, 2);

      expect(await asha.purgeOldPhotos(now: DateTime.now().add(const Duration(days: 31))), 1);
      expect(server.storedMedia.length, 1); // ravi's photo is untouched
    });

    test('after expiry the friend gets a clear "gone", not a connection error', () async {
      final (_, asha, ravi, pa, pr) = await pair();
      await asha.sendImage(pr, jpeg());
      final photo = (await ravi.chat(pa).first).single;
      await asha.purgeOldPhotos(now: DateTime.now().add(const Duration(days: 40)));
      await expectLater(ravi.loadImage(pa, photo), throwsA(isA<MediaGoneException>()));
    });

    test('the daily clean-up runs once a day', () async {
      final (_, asha, _, _, pr) = await pair();
      await asha.sendImage(pr, jpeg());
      await asha.purgeOldPhotosDaily();
      final prefs = await SharedPreferences.getInstance();
      final first = prefs.getInt('social_media_purged_at');
      expect(first, isNotNull);
      await asha.purgeOldPhotosDaily(); // same day: does nothing
      expect(prefs.getInt('social_media_purged_at'), first);
    });

    testWidgets('an expired photo shows as expired in the chat', (t) async {
      t.view.physicalSize = const Size(900, 2200);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      final (_, asha, ravi, pa, pr) = await pair();
      await asha.sendImage(pr, jpeg(), caption: 'old notes');
      await asha.purgeOldPhotos(now: DateTime.now().add(const Duration(days: 40)));

      await t.pumpWidget(MaterialApp(home: SocialChatScreen(key: UniqueKey(), session: ravi, friend: pa)));
      await settle(t, rounds: 10);
      expect(find.text('old notes'), findsOneWidget); // the caption survives
      expect(find.textContaining('Photo expired'), findsOneWidget);
      expect(find.textContaining('Tap to retry'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });
  });

  group('saving and taking photos', () {
    const channel = MethodChannel('com.vitap.vitap_nexus_app/widgets');
    tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

    test('saving hands the picture to the phone, and reports failure honestly', () async {
      Uint8List? got;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'saveImage') {
          got = call.arguments['bytes'] as Uint8List;
          return true;
        }
        return null;
      });
      final data = jpeg();
      expect(await GallerySave.save(data), isTrue);
      expect(got, data);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async => false);
      expect(await GallerySave.save(data), isFalse);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async => throw PlatformException(code: 'x'));
      expect(await GallerySave.save(data), isFalse);
    });

    testWidgets('the photo button offers the camera and the gallery', (t) async {
      t.view.physicalSize = const Size(900, 2200);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      final (_, asha, _, _, pr) = await pair();
      await t.pumpWidget(MaterialApp(home: SocialChatScreen(key: UniqueKey(), session: asha, friend: pr)));
      await settle(t);
      await t.tap(find.byTooltip('Send a photo'));
      await settle(t, rounds: 2);
      expect(find.text('Take a photo'), findsOneWidget);
      expect(find.text('Choose from gallery'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('the full-screen viewer has a save button', (t) async {
      t.view.physicalSize = const Size(900, 2200);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async => call.method == 'saveImage');
      final (_, asha, ravi, pa, pr) = await pair();
      await asha.sendImage(pr, jpeg());
      await t.pumpWidget(MaterialApp(home: SocialChatScreen(key: UniqueKey(), session: ravi, friend: pa)));
      await settle(t, rounds: 10);
      await t.tap(find.byType(Image).first);
      await settle(t, rounds: 3);
      expect(find.byTooltip('Save to gallery'), findsOneWidget);
      await t.tap(find.byTooltip('Save to gallery'));
      await settle(t, rounds: 3);
      expect(find.textContaining('Saved to Pictures'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  });
}
