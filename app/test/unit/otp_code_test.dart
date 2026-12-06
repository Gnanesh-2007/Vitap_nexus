import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vitap_nexus_app/providers/auth_provider.dart';
import 'package:vitap_nexus_app/utils/otp_code.dart';
import 'package:vitap_nexus_app/widgets/auth/otp_panel.dart';

/// VTOP's emailed code is no longer six digits: it is random, with any mix of letters, digits and
/// symbols, and no fixed length. The app judges none of it. (The samples below are made up.)
void main() {
  group('OtpCode', () {
    test('keeps capitals and the dash exactly as written', () {
      expect(OtpCode.sanitize('k4Tq9-xP2'), 'k4Tq9-xP2');
      expect(OtpCode.forSubmit('k4Tq9-xP2'), 'k4Tq9-xP2');
      expect(OtpCode.forSubmit('AbC'), 'AbC');
    });

    test('no length and no alphabet is assumed: any code passes through untouched', () {
      for (final code in ['a1B2c3', 'Zx81Qm-7pL', 'q9-W3', '4F7k2-Lm8-Pt5', 'AAAA1111', 'x#9@Qm!7', r'P$w9&k_2', 'a.b,c;d:1', 'zZ+9=Q%7/k']) {
        expect(OtpCode.forSubmit(code), code, reason: code);
        expect(OtpCode.isEnough(code), isTrue, reason: code);
      }
      expect(OtpCode.forSubmit('123456'), '123456'); // the old six-digit style still works
    });

    test('symbols and doubled dashes are kept, because they may be part of the code', () {
      expect(OtpCode.sanitize('k4T!q9@-xP2#'), 'k4T!q9@-xP2#');
      expect(OtpCode.sanitize('k4Tq9--xP2'), 'k4Tq9--xP2');
      expect(OtpCode.forSubmit('-k4Tq9-xP2-'), '-k4Tq9-xP2-');
    });

    test('nothing inside the code is changed: spaces, odd dashes and symbols stay, only the two ends are trimmed', () {
      final enDash = String.fromCharCode(0x2013);
      final newline = String.fromCharCode(10);
      expect(OtpCode.sanitize(' k4 Tq9 $enDash xP2 '), 'k4 Tq9 $enDash xP2');
      expect(OtpCode.forSubmit('  k4Tq9-xP2  '), 'k4Tq9-xP2');
      expect(OtpCode.forSubmit('${newline}k4Tq9-xP2$newline'), 'k4Tq9-xP2');
    });

    test('anything that is not empty can be sent; there is only a ceiling', () {
      expect(OtpCode.isEnough(''), isFalse);
      expect(OtpCode.isEnough('   '), isFalse);
      expect(OtpCode.isEnough('a'), isTrue);
      expect(OtpCode.isEnough('a1-'), isTrue);
      expect(OtpCode.sanitize('a' * 100).length, OtpCode.maxLength);
    });

    test('a copied code arrives alone, symbols and all; a copied email gives just the code', () {
      expect(OtpCode.extract('k4Tq9-xP2'), 'k4Tq9-xP2');
      expect(OtpCode.extract('  k4Tq9-xP2\n'), 'k4Tq9-xP2');
      expect(OtpCode.extract('x#9@Qm!7'), 'x#9@Qm!7');
      const email = 'Dear VITian, Use the OTP below to complete your login. YOUR ONE-TIME PASSWORD k4Tq9-xP2 Expires in 3 minutes. It arrived at 19:21. Regards, VTOP Team';
      expect(OtpCode.extract(email), 'k4Tq9-xP2');
      expect(OtpCode.extract('Your code is x#9@Qm!7 Thanks'), 'x#9@Qm!7');
      expect(OtpCode.extract('Dear VITian, nothing useful here'), isNull);
      expect(OtpCode.extract(''), isNull);
      expect(OtpCode.extract('ab'), 'ab'); // a lone word is taken whole, however short
    });
  });

  group('helpers for copied codes and the typed readout', () {
    test('each character is told apart by kind, so 1 and l, or 0 and O, do not blur together', () {
      expect(OtpCode.kindOf('1'), OtpChar.digit);
      expect(OtpCode.kindOf('l'), OtpChar.lower);
      expect(OtpCode.kindOf('I'), OtpChar.upper);
      expect(OtpCode.kindOf('0'), OtpChar.digit);
      expect(OtpCode.kindOf('O'), OtpChar.upper);
      expect(OtpCode.kindOf('o'), OtpChar.lower);
      expect(OtpCode.kindOf('-'), OtpChar.dash);
      for (final ch in ['#', '@', '!', r'$', '%', '&', '_', '.', '+', '=']) {
        expect(OtpCode.kindOf(ch), OtpChar.symbol, reason: ch);
      }
    });
  });

  group('the field and the panel', () {
    Future<void> pumpPanel(WidgetTester t, _FakeAuth auth) async {
      t.view.physicalSize = const Size(900, 2200);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [authProvider.overrideWith((ref) => auth)],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: OtpVerificationPanel(isInitialLogin: true, onVerified: () {}, onCancelled: () {}),
            ),
          ),
        ),
      ));
      await t.pump(const Duration(milliseconds: 300));
    }

    Future<void> close(WidgetTester t) async {
      await t.pumpWidget(const SizedBox()); // unmount, then let the shake animation finish
      await t.pump(const Duration(seconds: 1));
    }

    testWidgets('typing keeps every character, and sends the code exactly as written', (t) async {
      final auth = _FakeAuth();
      await pumpPanel(t, auth);
      expect(find.textContaining('6-digit'), findsNothing); // the old wording is gone

      await t.enterText(find.byType(TextField), 'k4Tq9 -xP2');
      await t.pump();
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'k4Tq9 -xP2'); // nothing is filtered

      await t.tap(find.text('Verify'));
      await t.pump(const Duration(milliseconds: 100));
      expect(auth.sent, ['k4Tq9 -xP2']); // capitals, the dash and even the space survive
      await close(t);
    });

    testWidgets('symbols are not dropped: the code is sent exactly as typed', (t) async {
      final auth = _FakeAuth();
      await pumpPanel(t, auth);
      await t.enterText(find.byType(TextField), r'x#9@Qm!7-Zk&2');
      await t.pump(const Duration(milliseconds: 300));
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, r'x#9@Qm!7-Zk&2');
      expect(find.text('symbol'), findsOneWidget); // the key under the tiles mentions symbols
      await t.tap(find.text('Verify'));
      await t.pump(const Duration(milliseconds: 100));
      expect(auth.sent, [r'x#9@Qm!7-Zk&2']);
      await close(t);
    });

    testWidgets('typing does not send by itself: the length is not known', (t) async {
      final auth = _FakeAuth();
      await pumpPanel(t, auth);
      await t.enterText(find.byType(TextField), 'AbC123');
      await t.pump(const Duration(milliseconds: 200));
      await t.enterText(find.byType(TextField), 'AbC123xYz');
      await t.pump(const Duration(milliseconds: 200));
      expect(auth.sent, isEmpty);
      await close(t);
    });

    testWidgets('an empty field is refused with a clear message, and a one-character code is not', (t) async {
      final auth = _FakeAuth();
      await pumpPanel(t, auth);
      await t.tap(find.text('Verify'));
      await t.pump(const Duration(milliseconds: 200));
      expect(find.textContaining('whole code from the email'), findsOneWidget);
      expect(auth.sent, isEmpty);

      await t.enterText(find.byType(TextField), 'a');
      await t.tap(find.text('Verify'));
      await t.pump(const Duration(milliseconds: 100));
      expect(auth.sent, ['a']); // VTOP decides, not the app
      await close(t);
    });

    testWidgets('pasted text that is not clearly a code is filled in for checking, but not sent', (t) async {
      final auth = _FakeAuth();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.getData') return {'text': 'see you at the library'};
        return null;
      });
      addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await pumpPanel(t, auth);
      await t.tap(find.text('Paste'));
      await t.pump(const Duration(milliseconds: 300));
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'see you at the library');
      expect(auth.sent, isEmpty); // not sure it is a code, so it waits for Verify
      await close(t);
    });

    testWidgets('paste takes the code out of whatever was copied and sends it', (t) async {
      final auth = _FakeAuth();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.getData') return {'text': 'YOUR ONE-TIME PASSWORD k4Tq9-xP2 Expires in 3 minutes'};
        return null;
      });
      addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await pumpPanel(t, auth);
      await t.tap(find.text('Paste'));
      await t.pump(const Duration(milliseconds: 300));
      expect(auth.sent, ['k4Tq9-xP2']);
      await close(t);
    });

    testWidgets('the app never reads the clipboard by itself: only Paste does', (t) async {
      final auth = _FakeAuth();
      var reads = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.getData') {
          reads++;
          return {'text': 'k4Tq9-xP2'};
        }
        return null;
      });
      addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await pumpPanel(t, auth);
      await t.pump(const Duration(milliseconds: 500));
      expect(reads, 0); // opening the screen reads nothing

      // coming back from the email app (the app being resumed) reads nothing either
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump(const Duration(milliseconds: 600));
      expect(reads, 0);
      expect(auth.sent, isEmpty);
      expect(find.text('Use the code you copied'), findsNothing);

      // only tapping Paste looks at the clipboard
      await t.tap(find.text('Paste'));
      await t.pump(const Duration(milliseconds: 300));
      expect(reads, 1);
      expect(auth.sent, ['k4Tq9-xP2']);
      await close(t);
    });

    testWidgets('what is typed appears as tiles that tell digits, capitals and small letters apart', (t) async {
      final auth = _FakeAuth();
      await pumpPanel(t, auth);
      expect(find.text('digit'), findsNothing); // nothing typed, no readout

      await t.enterText(find.byType(TextField), 'k4Tq9-xP2');
      await t.pump(const Duration(milliseconds: 300));
      String label(String ch) => t.widget<Text>(find.text(ch)).semanticsLabel!;
      expect(label('4'), 'digit 4');
      expect(label('T'), 'capital T');
      expect(label('q'), 'small q');
      expect(label('P'), 'capital P');
      expect(find.text('CAPITAL'), findsOneWidget); // the key under the tiles
      await close(t);
    });
  });
}

/// Records what the panel sends instead of calling VTOP.
class _FakeAuth extends AuthNotifier {
  final List<String> sent = [];

  @override
  Future<bool> verifyOtp(String otp) async {
    sent.add(otp);
    return false; // a wrong code: the panel shows its error and stays open
  }

  @override
  Future<bool> verifyInSessionOtp(String otp) async {
    sent.add(otp);
    return false;
  }
}
