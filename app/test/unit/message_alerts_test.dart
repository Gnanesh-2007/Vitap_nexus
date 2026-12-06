import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitap_nexus_app/social/fake_social_server.dart';
import 'package:vitap_nexus_app/social/message_alerts.dart';
import 'package:vitap_nexus_app/social/social_session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.vitap.vitap_nexus_app/widgets');
  var allowed = true;
  String? token = 'T' * 40;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    allowed = true;
    token = 'T' * 40;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'requestNotificationPermission':
          return allowed;
        case 'pushToken':
          return token;
        case 'takeOpenSocial':
          return true;
      }
      return null;
    });
  });

  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

  Future<(FakeSocialServer, SocialSession, SocialSession)> pair() async {
    final server = FakeSocialServer();
    final asha = SocialSession(backend: server.client(), vault: MemoryKeyVault());
    final ravi = SocialSession(backend: server.client(), vault: MemoryKeyVault());
    await asha.createAccount('asha');
    await ravi.createAccount('ravi');
    await asha.backend.sendRequest('ravi');
    await ravi.backend.respond('asha', accept: true);
    return (server, asha, ravi);
  }

  test('alerts are off by default, so nobody is woken', () async {
    final (server, asha, ravi) = await pair();
    expect(await MessageAlerts.enabled(), isFalse);
    await asha.sendText((await ravi.profile())!, 'hello');
    expect(server.pushed, isEmpty);
  });

  test('switching on registers the phone, the sender is named, switching off stops it', () async {
    final (server, asha, ravi) = await pair();
    final pravi = (await ravi.profile())!;

    expect(await MessageAlerts.enable(ravi.backend), AlertsResult.on);
    expect(await MessageAlerts.enabled(), isTrue);

    await asha.sendText(pravi, 'library at 5?');
    expect(server.pushed, [('ravi', 'asha')]); // who to wake and who wrote: never the text

    await MessageAlerts.disable(ravi.backend);
    expect(await MessageAlerts.enabled(), isFalse);
    await asha.sendText(pravi, 'hello?');
    expect(server.pushed.length, 1);
  });

  test('without permission, or without a push setup, nothing is registered', () async {
    final (server, asha, ravi) = await pair();
    final pravi = (await ravi.profile())!;

    allowed = false;
    expect(await MessageAlerts.enable(ravi.backend), AlertsResult.notAllowed);
    allowed = true;
    token = null;
    expect(await MessageAlerts.enable(ravi.backend), AlertsResult.unavailable);
    expect(await MessageAlerts.enabled(), isFalse);

    await asha.sendText(pravi, 'hi');
    expect(server.pushed, isEmpty);
  });

  test('a changed push address is passed on the next time the app opens', () async {
    final (server, asha, ravi) = await pair();
    final pravi = (await ravi.profile())!;
    await MessageAlerts.enable(ravi.backend);
    token = 'N' * 40;
    await MessageAlerts.sync(ravi.backend);
    await asha.sendText(pravi, 'hi');
    expect(server.pushed.length, 1);
    expect(await MessageAlerts.openedFromAlert(), isTrue);
  });

  test('deleting an account removes its alert address', () async {
    final (server, asha, ravi) = await pair();
    final pravi = (await ravi.profile())!;
    await MessageAlerts.enable(ravi.backend);
    await ravi.deleteAccount();
    // ravi is gone, so asha cannot even message them; nothing is pushed
    await expectLater(asha.sendText(pravi, 'hi'), throwsA(anything));
    expect(server.pushed, isEmpty);
  });
}
