import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitap_nexus_app/screens/social_chat_screen.dart';
import 'package:vitap_nexus_app/screens/social_screen.dart';
import 'package:vitap_nexus_app/services/storage_service.dart';
import 'package:vitap_nexus_app/social/fake_social_server.dart';
import 'package:vitap_nexus_app/social/social_backend.dart';
import 'package:vitap_nexus_app/social/social_session.dart';
import 'package:vitap_nexus_app/widgets/mode_switch.dart';

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    // the encryption needs real time to finish, which the test clock does not give it
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    StorageService.socialEnabled.value = false;
  });

  testWidgets('off by default; turning it on asks for a username, which is checked before it is sent', (t) async {
    t.view.physicalSize = const Size(900, 2200);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final server = FakeSocialServer();
    final me = SocialSession(backend: server.client(), vault: MemoryKeyVault());
    await t.pumpWidget(MaterialApp(home: SocialScreen(session: me)));
    await settle(t);

    expect(find.text('Social mode'), findsOneWidget);
    expect(find.textContaining('only mode that uses a server'), findsOneWidget);
    expect(await me.profile(), isNull); // nothing was created just by looking

    await t.tap(find.text('Turn on social mode'));
    await settle(t);
    expect(find.text('Pick a username'), findsOneWidget);

    await t.enterText(find.byType(TextField), 'ab');
    await t.tap(find.text('Create account'));
    await settle(t);
    expect(find.text('Use at least 3 characters.'), findsOneWidget);
    expect(await me.profile(), isNull);

    await t.enterText(find.byType(TextField), 'asha_21');
    await t.tap(find.text('Create account'));
    await settle(t);
    expect((await me.profile())!.username, 'asha_21');
    expect(find.text('@asha_21'), findsOneWidget);
    expect(find.text('Friends'), findsWidgets);
  });

  testWidgets('find a friend by exact username, send a request, they accept, then chat in both directions', (t) async {
    t.view.physicalSize = const Size(900, 2200);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final server = FakeSocialServer();
    final ravi = SocialSession(backend: server.client(), vault: MemoryKeyVault());
    final pr = await ravi.createAccount('ravi');
    final me = SocialSession(backend: server.client(), vault: MemoryKeyVault());
    await me.createAccount('asha');
    await StorageService.setSocialEnabled(true);

    await t.pumpWidget(MaterialApp(home: SocialScreen(session: me)));
    await settle(t);

    await t.tap(find.text('Add').first);
    await settle(t);
    await t.enterText(find.byType(TextField), 'rav'); // partial name finds nobody
    await t.tap(find.byIcon(Icons.search_rounded));
    await settle(t);
    expect(find.text('No one with that exact username.'), findsOneWidget);

    await t.enterText(find.byType(TextField), 'ravi');
    await t.tap(find.byIcon(Icons.search_rounded));
    await settle(t);
    expect(find.text('@ravi'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Add'));
    await settle(t);
    expect(find.text('Request sent'), findsWidgets); // the pop-up and the label

    // ravi sees it and accepts
    expect((await ravi.backend.incomingRequests()).single.from, 'asha');
    await ravi.backend.respond('asha', accept: true);

    await t.tap(find.text('Friends').first);
    await t.pump();
    await t.drag(find.byType(ListView).first, const Offset(0, 300)); // pull to refresh
    await settle(t);
    await t.pump(const Duration(seconds: 1));
    expect(find.text('@ravi'), findsOneWidget);

    await t.tap(find.text('@ravi'));
    await settle(t);
    expect(find.textContaining('End-to-end encrypted'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'library at 5?');
    await t.pump(const Duration(milliseconds: 300)); // the send button wakes up once there is text
    await t.tap(find.byIcon(Icons.send_rounded));
    await settle(t);
    expect(find.text('library at 5?'), findsOneWidget);

    // ravi's phone can read it, and the server never held the words
    final seen = (await t.runAsync(() async => (await ravi.chat((await me.profile())!).first).single))!;
    expect(seen.text, 'library at 5?');
    expect(pr.username, 'ravi');

    await t.runAsync(() async => ravi.sendText((await me.profile())!, 'bring the notes'));
    await settle(t);
    expect(find.text('bring the notes'), findsOneWidget);
  });

  testWidgets('the safety number sheet opens', (t) async {
    t.view.physicalSize = const Size(900, 2200);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final server = FakeSocialServer();
    final a = SocialSession(backend: server.client(), vault: MemoryKeyVault());
    final b = SocialSession(backend: server.client(), vault: MemoryKeyVault());
    await a.createAccount('asha');
    final pb = await b.createAccount('ravi');
    await a.backend.sendRequest('ravi');
    await b.backend.respond('asha', accept: true);
    await t.pumpWidget(MaterialApp(home: SocialChatScreen(session: a, friend: pb)));
    await settle(t);
    await t.tap(find.byIcon(Icons.verified_user_outlined));
    await settle(t);
    expect(find.text('Safety number'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^\d{5}( \d{5}){5}$')), findsOneWidget);
  });

  testWidgets('the switch moves between Campus and Social, and settings can turn social mode off', (t) async {
    t.view.physicalSize = const Size(900, 2200);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final server = FakeSocialServer();
    final me = SocialSession(backend: server.client(), vault: MemoryKeyVault());
    await me.createAccount('asha');
    await StorageService.setSocialEnabled(true);
    AppMode.social.value = false;

    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          const ModeSwitch(),
          Expanded(child: SocialScreen(session: me)),
        ]),
      ),
    ));
    await settle(t);

    await t.tap(find.byIcon(Icons.forum_rounded).first);
    await t.pump();
    expect(AppMode.social.value, isTrue);
    await t.tap(find.byIcon(Icons.school_rounded));
    await t.pump();
    expect(AppMode.social.value, isFalse);

    await t.tap(find.byTooltip('Social settings'));
    await settle(t);
    expect(find.text('My recovery code'), findsOneWidget);
    expect(find.text('Delete my social account'), findsOneWidget);
    await t.tap(find.text('Turn social mode off'));
    await settle(t);
    expect(StorageService.socialEnabled.value, isFalse);
    expect(AppMode.social.value, isFalse);
    expect(await me.profile(), isNotNull); // turning off keeps the account
  });

  testWidgets('an old account with no saved recovery code says so instead of doing nothing', (t) async {
    t.view.physicalSize = const Size(900, 2200);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final server = FakeSocialServer();
    final client = server.client();
    await client.createAccount(username: 'olduser', publicKey: 'k' * 43); // made before recovery codes
    final me = SocialSession(backend: client, vault: MemoryKeyVault());
    await StorageService.setSocialEnabled(true);
    await t.pumpWidget(MaterialApp(home: SocialScreen(session: me)));
    await settle(t);
    await t.tap(find.byTooltip('Social settings'));
    await settle(t);
    await t.tap(find.text('My recovery code'));
    await settle(t);
    expect(find.text('No recovery code on this phone'), findsOneWidget);
    expect(find.text('Delete and start again'), findsOneWidget);
  });

  testWidgets('an account whose key was lost on this phone offers recovery instead of a dead end', (t) async {
    t.view.physicalSize = const Size(900, 2200);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final server = FakeSocialServer();
    final client = server.client();
    final before = SocialSession(backend: client, vault: MemoryKeyVault());
    await before.createAccount('asha');
    final code = (await before.recoveryCode())!;

    // same account on the server, but this phone's key store is empty (for example after a reinstall)
    final me = SocialSession(backend: client, vault: MemoryKeyVault());
    expect(await me.hasKeys(), isFalse);
    await expectLater(me.restoreKeys('AAAA-AAAA-AAAA-AAAA-AAAA-AAAA'), throwsA(isA<SocialException>()));
    await expectLater(me.restoreKeys('nonsense'), throwsA(isA<SocialException>()));

    await StorageService.setSocialEnabled(true);
    await t.pumpWidget(MaterialApp(home: SocialScreen(session: me)));
    await settle(t);
    expect(find.text('This phone lost your key'), findsOneWidget);
    expect(find.text('Enter my recovery code'), findsOneWidget);

    await t.tap(find.text('Enter my recovery code'));
    await settle(t);
    await t.enterText(find.byType(TextField), code);
    await t.tap(find.text('Restore'));
    await settle(t);
    expect(await me.hasKeys(), isTrue);
    expect(find.text('This phone lost your key'), findsNothing);
    expect(find.text('@asha'), findsOneWidget);
  });
}
