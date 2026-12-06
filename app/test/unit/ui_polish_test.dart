import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitap_nexus_app/screens/social_chat_screen.dart';
import 'package:vitap_nexus_app/screens/social_screen.dart';
import 'package:vitap_nexus_app/services/storage_service.dart';
import 'package:vitap_nexus_app/social/fake_social_server.dart';
import 'package:vitap_nexus_app/social/social_backend.dart';
import 'package:vitap_nexus_app/social/social_session.dart';
import 'package:vitap_nexus_app/social/social_widgets.dart';

Future<void> settle(WidgetTester t, {int rounds = 8}) async {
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

final _time = RegExp(r'^\d{1,2}:\d{2} [AP]M$');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    StorageService.socialEnabled.value = true;
  });

  void bigScreen(WidgetTester t) {
    t.view.physicalSize = const Size(900, 2200);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
  }

  testWidgets('messages from different days get a day label', (t) async {
    bigScreen(t);
    final (_, asha, ravi, pa, pr) = await pair();
    (asha.backend as FakeSocialClient).now = () => DateTime.now().subtract(const Duration(days: 1, hours: 2));
    await asha.sendText(pr, 'from yesterday');
    (asha.backend as FakeSocialClient).now = DateTime.now;
    await asha.sendText(pr, 'from today');

    await t.pumpWidget(MaterialApp(home: SocialChatScreen(key: UniqueKey(), session: ravi, friend: pa)));
    await settle(t);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('from yesterday'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a run of messages from one person shows the time only once', (t) async {
    bigScreen(t);
    final (_, asha, ravi, pa, pr) = await pair();
    await asha.sendText(pr, 'one');
    await asha.sendText(pr, 'two');
    await asha.sendText(pr, 'three');
    await t.pumpWidget(MaterialApp(home: SocialChatScreen(key: UniqueKey(), session: ravi, friend: pa)));
    await settle(t);
    expect(find.text('three'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Text && _time.hasMatch(w.data ?? '')), findsOneWidget);

    // when the other person replies, a new run starts and shows its own time
    await ravi.sendText(pa, 'reply');
    await settle(t);
    expect(find.byWidgetPredicate((w) => w is Text && _time.hasMatch(w.data ?? '')), findsNWidgets(2));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('scrolling up shows a jump button that brings you back to the newest message', (t) async {
    bigScreen(t);
    final (_, asha, ravi, pa, pr) = await pair();
    for (var i = 1; i <= 30; i++) {
      await asha.sendText(pr, 'message number $i');
    }
    await t.pumpWidget(MaterialApp(home: SocialChatScreen(key: UniqueKey(), session: ravi, friend: pa)));
    await settle(t, rounds: 14);

    // it opens resting on the newest message, with no button in the way
    expect(find.text('message number 30'), findsOneWidget);
    var jump = t.widget<AnimatedOpacity>(find.ancestor(of: find.byIcon(Icons.keyboard_arrow_down_rounded), matching: find.byType(AnimatedOpacity)).first);
    expect(jump.opacity, 0);

    await t.drag(find.byType(ListView).first, const Offset(0, 900));
    await settle(t, rounds: 3);
    jump = t.widget<AnimatedOpacity>(find.ancestor(of: find.byIcon(Icons.keyboard_arrow_down_rounded), matching: find.byType(AnimatedOpacity)).first);
    expect(jump.opacity, 1);

    await t.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
    await settle(t, rounds: 6);
    expect(find.text('message number 30'), findsOneWidget);
    jump = t.widget<AnimatedOpacity>(find.ancestor(of: find.byIcon(Icons.keyboard_arrow_down_rounded), matching: find.byType(AnimatedOpacity)).first);
    expect(jump.opacity, 0);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the send button is off until there is something to send', (t) async {
    bigScreen(t);
    final (_, asha, _, _, pr) = await pair();
    await t.pumpWidget(MaterialApp(home: SocialChatScreen(key: UniqueKey(), session: asha, friend: pr)));
    await settle(t);
    IconButton send() => t.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.send_rounded));
    expect(send().onPressed, isNull);
    await t.enterText(find.byType(TextField), '   ');
    await t.pump(const Duration(milliseconds: 300));
    expect(send().onPressed, isNull); // spaces alone are not a message
    await t.enterText(find.byType(TextField), 'hello');
    await t.pump(const Duration(milliseconds: 300));
    expect(send().onPressed, isNotNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the friends screen shows the shape of the list while it loads', (t) async {
    bigScreen(t);
    final (_, asha, _, _, _) = await pair();
    await t.pumpWidget(MaterialApp(home: Scaffold(body: SocialScreen(session: asha))));
    expect(find.byType(SkeletonRow), findsNWidgets(3)); // before anything has loaded
    await settle(t);
    expect(find.byType(SkeletonRow), findsNothing);
    expect(find.text('@asha'), findsOneWidget);
  });

  testWidgets('with animations turned off in Android, things simply appear', (t) async {
    await t.pumpWidget(const MaterialApp(
      home: MediaQuery(data: MediaQueryData(disableAnimations: true), child: Scaffold(body: FadeSlideIn(child: Text('hello')))),
    ));
    expect(find.text('hello'), findsOneWidget);
    expect(find.byType(Opacity), findsNothing);
  });

  testWidgets('a row shrinks while pressed and springs back', (t) async {
    var taps = 0;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: Pressable(onTap: () => taps++, child: const SizedBox(width: 100, height: 60, child: Text('row')))))));
    final g = await t.startGesture(t.getCenter(find.text('row')));
    await t.pump(const Duration(milliseconds: 150));
    expect(t.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, lessThan(1));
    await g.up();
    await t.pump(const Duration(milliseconds: 150));
    expect(t.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
    expect(taps, 1);
  });
}
