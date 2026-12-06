import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../providers/auth_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/otp_code.dart';
import 'auth_kit.dart';

/// The whole "enter the code VTOP emailed you" experience, used by both the
/// bottom-sheet popup and the full-page OTP screen so they can never drift
/// apart.
///
/// Behaviour:
///  * one text field takes the code exactly as VTOP writes it: letters and digits, capitals kept,
///    a dash allowed, no fixed length. Verify, the keyboard's Done key, or Paste sends it;
///  * a thin bar counts down the 3 minutes VTOP gives the code, after which
///    "Send a new code" unlocks;
///  * a wrong code shakes the cells; a right one turns them green for a beat
///    before [onVerified] fires.
class OtpVerificationPanel extends ConsumerStatefulWidget {
  /// true = finishing the first login, false = renewing a session mid-use.
  final bool isInitialLogin;
  final VoidCallback onVerified;
  final VoidCallback onCancelled;

  const OtpVerificationPanel({
    super.key,
    required this.isInitialLogin,
    required this.onVerified,
    required this.onCancelled,
  });

  @override
  ConsumerState<OtpVerificationPanel> createState() => _OtpVerificationPanelState();
}

class _OtpVerificationPanelState extends ConsumerState<OtpVerificationPanel>
    with WidgetsBindingObserver {
  static const int _codeLifetime = 180;

  final TextEditingController _otpController = TextEditingController();
  final FocusNode _otpFocusNode = FocusNode();

  bool _isSubmitting = false;
  bool _verified = false;
  int _secondsLeft = _codeLifetime;
  int _shakeTick = 0;
  Timer? _timer;
  String? _localError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startCountdown();
    _otpFocusNode.addListener(() {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusField());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // People leave to read the email; bring the keyboard back when they return.
    if (state == AppLifecycleState.resumed && mounted && !_isSubmitting) {
      Future.delayed(const Duration(milliseconds: 220), _focusField);
    }
  }

  void _focusField() {
    if (!mounted || _isSubmitting || _verified) return;
    _otpFocusNode.requestFocus();
    SystemChannels.textInput.invokeMethod('TextInput.show');
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _secondsLeft = _codeLifetime);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        timer.cancel();
        setState(() => _secondsLeft = 0);
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _otpController.dispose();
    _otpFocusNode.dispose();
    super.dispose();
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (text.trim().isEmpty) {
      setState(() => _localError = 'Nothing to paste. Copy the code from the email first.');
      return;
    }
    // sure about it (a lone word, or the one code-like word in a copied email): fill it and verify.
    // Not sure (some other text): fill it in so it can be checked, but do not send it.
    final sure = OtpCode.extract(text);
    final pasted = sure ?? OtpCode.sanitize(text.split('\n').firstWhere((l) => l.trim().isNotEmpty, orElse: () => ''));
    setState(() {
      _otpController.text = pasted;
      _otpController.selection = TextSelection.collapsed(offset: pasted.length);
      _localError = null;
    });
    if (sure != null) await _submitOtp();
  }

  Future<void> _submitOtp() async {
    final code = OtpCode.forSubmit(_otpController.text);
    if (!OtpCode.isEnough(code)) {
      setState(() {
        _localError = 'Enter the whole code from the email, exactly as written.';
        _shakeTick++;
      });
      return;
    }
    if (_isSubmitting || _verified) return;

    setState(() {
      _isSubmitting = true;
      _localError = null;
    });

    final notifier = ref.read(authProvider.notifier);
    final bool success = widget.isInitialLogin
        ? await notifier.verifyOtp(code)
        : await notifier.verifyInSessionOtp(code);

    if (!mounted) return;

    if (success) {
      HapticFeedback.mediumImpact();
      setState(() {
        _isSubmitting = false;
        _verified = true;
      });
      // Let the green confirmation register before moving on.
      await Future<void>.delayed(const Duration(milliseconds: 520));
      if (mounted) widget.onVerified();
    } else {
      HapticFeedback.heavyImpact();
      final err = ref.read(authProvider).errorMessage ?? 'That code did not work. Try again.';
      setState(() {
        _isSubmitting = false;
        _localError = err;
        _shakeTick++;
        _otpController.clear();
      });
      _focusField();
    }
  }

  Future<void> _handleResend() async {
    if (_secondsLeft > 0 || _isSubmitting) return;
    setState(() {
      _localError = null;
      _otpController.clear();
    });
    await ref.read(authProvider.notifier).resendOtp();
    if (!mounted) return;
    _startCountdown();
    _focusField();
  }

  void _showWhyNeeded(AppPalette palette) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: palette.line),
        ),
        title: Text(
          'Why VTOP asks for a code',
          style: GoogleFonts.bricolageGrotesque(
            color: palette.ink,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          'VTOP emails a one-time code whenever a new portal session is opened '
          'or renewed. It is the university\'s own security step, so Nexus '
          'cannot skip it.\n\n'
          'Once you are verified, the session stays active and your latest '
          'data is saved on this phone for offline use.',
          style: GoogleFonts.dmSans(
            color: palette.inkSoft,
            fontSize: 14,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'Got it',
              style: GoogleFonts.dmSans(color: palette.blue, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final expired = _secondsLeft == 0;

    final cellsState = _verified
        ? OtpFieldState.success
        : (_localError != null ? OtpFieldState.error : OtpFieldState.idle);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ---- header
        Transform.translate(
          offset: const Offset(-16, -8),
          child: AuthPulseBadge(
            icon: _verified ? Icons.check_rounded : Icons.mark_email_unread_outlined,
            color: _verified ? p.green : p.blue,
            pulsing: !_verified,
          ),
        ),
        Text(
          _verified ? 'You\'re in.' : 'Check your email.',
          style: GoogleFonts.bricolageGrotesque(
            color: p.ink,
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.9,
            height: 1.05,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          widget.isInitialLogin
              ? 'VTOP sent a code to your college inbox. Type it exactly as written: letters and numbers, and capitals matter.'
              : 'VTOP wants to confirm it\'s you before syncing. Type the code from your college inbox exactly as written: letters and numbers, and capitals matter.',
          style: GoogleFonts.dmSans(color: p.inkSoft, fontSize: 14, height: 1.45),
        ),
        const SizedBox(height: 24),

        // ---- label + paste
        Row(
          children: [
            const AuthEyebrow('Code from the email'),
            const Spacer(),
            _QuietChip(
              icon: Icons.content_paste_rounded,
              label: 'Paste',
              onTap: (_isSubmitting || _verified) ? null : _pasteFromClipboard,
            ),
          ],
        ),
        const SizedBox(height: 10),

        // ---- the code
        OtpCodeField(
          controller: _otpController,
          focusNode: _otpFocusNode,
          enabled: !_isSubmitting && !_verified,
          state: cellsState,
          shakeTick: _shakeTick,
          onChanged: (_) => setState(() => _localError = null),
          onSubmitted: _submitOtp,
        ),

        // ---- what was typed, so look-alike characters can be checked against the email
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _otpController.text.isEmpty
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: _TypedReadout(code: _otpController.text),
                ),
        ),

        // ---- inline error (no box, just a line that eases in)
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          alignment: Alignment.topLeft,
          child: _localError == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1.5),
                        child: Icon(Icons.error_outline_rounded, size: 15, color: p.red),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          _localError!,
                          style: GoogleFonts.dmSans(
                            color: p.red,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),

        const SizedBox(height: 18),

        // ---- expiry + resend
        OtpExpiryBar(secondsLeft: _secondsLeft, totalSeconds: _codeLifetime),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(
              expired ? Icons.timer_off_outlined : Icons.timer_outlined,
              size: 14,
              color: p.inkMuted,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
              expired ? 'That code has expired' : 'Code expires in ${otpClock(_secondsLeft)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.dmSans(
                color: p.inkSoft,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              ),
            ),
            const SizedBox(width: 8),
            const Spacer(),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 250),
              opacity: expired ? 1 : 0.4,
              child: InkWell(
                onTap: (expired && !_isSubmitting) ? _handleResend : null,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Text(
                    'Send a new code',
                    style: GoogleFonts.dmSans(
                      color: expired ? p.blue : p.inkMuted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 22),

        // ---- primary action
        SizedBox(
          height: 56,
          width: double.infinity,
          child: FilledButton(
            onPressed: (_isSubmitting || _verified) ? null : _submitOtp,
            style: FilledButton.styleFrom(
              backgroundColor: p.navy,
              foregroundColor: p.onNavy,
              disabledBackgroundColor:
                  _verified ? p.green.withValues(alpha: 0.9) : p.navy.withValues(alpha: 0.55),
              disabledForegroundColor: p.onNavy,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: _verified
                  ? Row(
                      key: const ValueKey('done'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.check_rounded, size: 19),
                        const SizedBox(width: 8),
                        Text('Verified', style: _buttonText),
                      ],
                    )
                  : _isSubmitting
                      ? Row(
                          key: const ValueKey('busy'),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Checking with VTOP', style: _buttonText),
                            const SizedBox(width: 10),
                            AuthWaitingDots(color: p.onNavy),
                          ],
                        )
                      : Text('Verify', key: const ValueKey('idle'), style: _buttonText),
            ),
          ),
        ),
        const SizedBox(height: 6),

        // ---- how to copy it
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(14)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.lightbulb_outline_rounded, size: 16, color: p.inkSoft),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Easier than typing: in the email, triple-tap the code to select all of it (a double-tap only gets half, because of the dash), copy it, come back and tap Paste.',
                style: GoogleFonts.dmSans(color: p.inkSoft, fontSize: 12, height: 1.4),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 10),

        // ---- quiet footer
        Row(
          children: [
            Flexible(
              child: TextButton(
              onPressed: () => _showWhyNeeded(p),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                foregroundColor: p.inkSoft,
              ),
              child: Text(
                'Why does VTOP ask for this?',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.dmSans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: p.inkSoft,
                  decoration: TextDecoration.underline,
                  decorationColor: p.line,
                ),
              ),
            ),
            ),
            const Spacer(),
            TextButton(
              onPressed: (_isSubmitting || _verified)
                  ? null
                  : () {
                      ref.read(authProvider.notifier).cancelOtp();
                      widget.onCancelled();
                    },
              style: TextButton.styleFrom(foregroundColor: p.inkSoft),
              child: Text(
                'Cancel',
                style: GoogleFonts.dmSans(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ],
    );
  }

  TextStyle get _buttonText => GoogleFonts.dmSans(
        fontSize: 15,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.1,
      );
}

class _QuietChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _QuietChip({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Material(
      color: p.soft,
      shape: StadiumBorder(side: BorderSide(color: p.line)),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: p.ink),
              const SizedBox(width: 7),
              Text(
                label,
                style: GoogleFonts.dmSans(
                  color: p.ink,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


/// The typed code, one tile per character, tinted by kind: digits blue, CAPITALS orange, lowercase
/// plain. A 1 and an l, or a 0 and an O, look different here even when they look alike in a font.
class _TypedReadout extends StatelessWidget {
  final String code;
  const _TypedReadout({required this.code});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    Widget tile(String ch) {
      final kind = OtpCode.kindOf(ch);
      final (Color bg, Color fg) = switch (kind) {
        OtpChar.digit => (p.blue.withValues(alpha: 0.16), p.blue),
        OtpChar.upper => (p.orange.withValues(alpha: 0.18), p.orange),
        OtpChar.lower => (p.soft, p.ink),
        OtpChar.dash => (Colors.transparent, p.inkMuted),
        OtpChar.symbol => (p.green.withValues(alpha: 0.18), p.green),
        OtpChar.space => (p.line.withValues(alpha: 0.5), p.inkMuted),
      };
      return Container(
        width: kind == OtpChar.dash ? 14 : 26,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
        child: Text(kind == OtpChar.space ? '␣' : ch, semanticsLabel: switch (kind) {
          OtpChar.digit => 'digit $ch',
          OtpChar.upper => 'capital $ch',
          OtpChar.lower => 'small $ch',
          OtpChar.dash => 'dash',
          OtpChar.symbol => 'symbol $ch',
          OtpChar.space => 'space',
        }, style: GoogleFonts.dmMono(fontSize: 17, fontWeight: FontWeight.w700, color: fg)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(spacing: 4, runSpacing: 4, children: [for (final ch in code.split('')) tile(ch)]),
        const SizedBox(height: 6),
        Row(children: [
          _Key(color: p.blue, label: 'digit'),
          const SizedBox(width: 12),
          _Key(color: p.orange, label: 'CAPITAL'),
          const SizedBox(width: 12),
          _Key(color: p.inkMuted, label: 'small'),
          if (code.split('').any((c) => OtpCode.kindOf(c) == OtpChar.symbol)) ...[
            const SizedBox(width: 12),
            _Key(color: p.green, label: 'symbol'),
          ],
        ]),
      ],
    );
  }
}

class _Key extends StatelessWidget {
  final Color color;
  final String label;
  const _Key({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 5),
      Text(label, style: GoogleFonts.dmSans(color: p.inkMuted, fontSize: 11, fontWeight: FontWeight.w700)),
    ]);
  }
}
