import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vitap_nexus_app/screens/social_chat_screen.dart';
import 'package:vitap_nexus_app/social/fake_social_server.dart';
import 'package:vitap_nexus_app/social/social_session.dart';
import 'package:vitap_nexus_app/widgets/mode_switch.dart';
import 'package:vitap_nexus_app/widgets/sheet_kit.dart';

/// WCAG contrast ratio between two colours (4.5 or more is comfortable for small text).
double contrast(Color a, Color b) {
  double lum(Color c) {
    double ch(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  final l1 = lum(a), l2 = lum(b);
  return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
}

Future<void> settle(WidgetTester t, {int rounds = 8}) async {
  for (var i = 0; i < rounds; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // light and dark themes, the way the app seeds them
  final themes = {
    'dark': ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF8FB4FF), brightness: Brightness.dark), useMaterial3: true),
    'light': ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3B6FE0), brightness: Brightness.light), useMaterial3: true),
  };

  for (final e in themes.entries) {
    testWidgets('my chat bubbles are readable in the ${e.key} theme', (t) async {
      t.view.physicalSize = const Size(900, 2200);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      final server = FakeSocialServer();
      final asha = SocialSession(backend: server.client(), vault: MemoryKeyVault());
      final ravi = SocialSession(backend: server.client(), vault: MemoryKeyVault());
      await asha.createAccount('asha');
      final pr = await ravi.createAccount('ravi');
      final pa = (await asha.profile())!;
      await asha.backend.sendRequest('ravi');
      await ravi.backend.respond('asha', accept: true);
      await asha.sendText(pr, 'readable?');

      await t.pumpWidget(MaterialApp(theme: e.value, home: SocialChatScreen(key: UniqueKey(), session: asha, friend: pr)));
      await settle(t);
      final cs = e.value.colorScheme;
      final text = t.widget<Text>(find.text('readable?'));
      expect(text.style!.color, cs.onPrimary); // the theme's own readable colour, not plain white
      expect(contrast(text.style!.color!, cs.primary), greaterThanOrEqualTo(4.5));
      expect(pa.username, 'asha');
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('the Campus / Social switch is readable in the ${e.key} theme', (t) async {
      AppMode.social.value = false;
      await t.pumpWidget(MaterialApp(theme: e.value, home: const Scaffold(body: Center(child: ModeSwitch()))));
      final cs = e.value.colorScheme;
      final icon = t.widget<Icon>(find.byIcon(Icons.school_rounded));
      expect(icon.color, cs.onPrimary);
      expect(contrast(cs.onPrimary, cs.primary), greaterThanOrEqualTo(4.5));
    });
  }

  testWidgets('an error toast is red with an icon, a normal one is not', (t) async {
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    }))));

    nexusToast(ctx, 'Saved');
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byIcon(Icons.error_outline_rounded), findsNothing);
    expect(t.widget<SnackBar>(find.byType(SnackBar)).backgroundColor, isNot(const Color(0xFFC62F3E)));

    nexusToast(ctx, 'The server needs an update', error: true);
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    expect(find.text('The server needs an update'), findsOneWidget);
    final bar = t.widget<SnackBar>(find.byType(SnackBar));
    expect(bar.backgroundColor, const Color(0xFFC62F3E));
    expect(contrast(Colors.white, bar.backgroundColor!), greaterThanOrEqualTo(4.5));
  });
}
