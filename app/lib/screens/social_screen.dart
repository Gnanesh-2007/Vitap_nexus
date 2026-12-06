import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/storage_service.dart';
import '../social/free_time.dart';
import '../social/message_alerts.dart';
import '../social/activity_status.dart';
import '../social/social_backend.dart';
import '../social/social_runtime.dart';
import '../social/social_session.dart';
import '../social/social_widgets.dart';
import '../theme/app_theme.dart';
import '../widgets/mode_switch.dart';
import '../widgets/motion/nexus_illustrations.dart';
import '../widgets/sheet_kit.dart';
import 'free_time_screen.dart';
import 'social_chat_screen.dart';

/// Friends. Social mode is off until the person turns it on, and it is the only part of the app
/// that ever talks to a server.
class SocialScreen extends StatefulWidget {
  final SocialSession? session; // tests pass their own
  const SocialScreen({super.key, this.session});

  @override
  State<SocialScreen> createState() => _SocialScreenState();
}

class _SocialScreenState extends State<SocialScreen> {
  SocialSession get _s => widget.session ?? SocialRuntime.session;

  SocialProfile? _me;
  List<SocialProfile> _friends = [];
  List<FriendRequest> _requests = [];
  Map<String, FriendSchedule> _schedules = {};
  bool _keysOk = true;
  Map<String, int> _unread = {};
  Timer? _poll;
  bool _loading = true;
  int _tab = 0;

  final _username = TextEditingController();
  String? _usernameError;
  final _search = TextEditingController();
  SocialProfile? _found;
  RelationState? _foundState;
  String? _searchNote;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    StorageService.socialEnabled.addListener(_onSwitch);
    _refresh();
    // new messages show up as badges while Social is open (this screen only exists then)
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => _refreshUnread());
  }

  @override
  void dispose() {
    _poll?.cancel();
    StorageService.socialEnabled.removeListener(_onSwitch);
    _username.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onSwitch() {
    if (mounted) setState(() {});
    _refresh();
  }

  Future<void> _refreshUnread() async {
    if (!mounted || _me == null || !_keysOk || !StorageService.socialEnabled.value) return;
    try {
      final counts = await _s.unread();
      if (mounted) setState(() => _unread = counts);
    } catch (_) {}
  }

  Future<void> _refresh() async {
    if (!StorageService.socialEnabled.value) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final me = await _s.profile();
      final friends = me == null ? <SocialProfile>[] : await _s.backend.friends();
      final reqs = me == null ? <FriendRequest>[] : await _s.backend.incomingRequests();
      final keysOk = me == null ? true : await _s.hasKeys();
      if (!mounted) return;
      setState(() {
        _keysOk = keysOk;
        _me = me;
        _friends = friends;
        _requests = reqs;
        _loading = false;
      });
      if (me != null && keysOk) {
        _s.purgeOldPhotosDaily();
        MessageAlerts.clearSeen();
        MessageAlerts.sync(_s.backend);
      }
      if (me != null && keysOk) await _refreshUnread();
      if (me != null && keysOk && friends.isNotEmpty) await _loadFreeTime(friends);
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Keeps my shared hours fresh for the friends I share with, and reads theirs so each friend
  /// can show "free now" or "in class" on the list.
  Future<void> _loadFreeTime(List<SocialProfile> friends) async {
    try {
      await _s.refreshShares(friends, await BusyWeek.mine());
      final found = <String, FriendSchedule>{};
      await Future.wait([
        for (final f in friends)
          () async {
            try {
              final s = await _s.friendSchedule(f);
              if (s != null) found[f.username] = s;
            } catch (_) {}
          }(),
      ]);
      if (mounted) setState(() => _schedules = found);
    } catch (_) {}
  }

  Future<void> _run(Future<void> Function() action, {String? done}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (done != null && mounted) nexusToast(context, done);
    } on SocialException catch (e) {
      if (mounted) nexusToast(context, e.message, error: true);
    } catch (_) {
      if (mounted) nexusToast(context, 'Something went wrong. Please try again.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
      await _refresh();
    }
  }

  Future<void> _create() async {
    final problem = UsernameRules.problem(_username.text);
    if (problem != null) {
      setState(() => _usernameError = problem);
      return;
    }
    setState(() => _usernameError = null);
    var made = false;
    await _run(() async {
      await _s.createAccount(_username.text);
      made = true;
    }, done: 'Welcome, ${UsernameRules.normalise(_username.text)}');
    if (made && mounted) await _showRecoveryCode(firstTime: true);
  }

  Future<void> _showRecoveryCode({bool firstTime = false}) async {
    final code = await _s.recoveryCode();
    if (!mounted) return;
    final p = AppPalette.of(context);
    if (code == null) {
      // an account made before recovery codes existed, or the phone lost its saved code
      final again = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('No recovery code on this phone'),
          content: const Text(
              'This account was made before recovery codes existed, so it has none. To get one, delete this social account and create it again. You lose its friends and chats, which is fine while you are only testing.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Close')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete and start again')),
          ],
        ),
      );
      if (again == true) await _delete();
      return;
    }
    await showDialog<void>(
      context: context,
      barrierDismissible: !firstTime,
      builder: (ctx) => AlertDialog(
        title: Text(firstTime ? 'Save your recovery code' : 'Your recovery code'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            'If you lose this phone or reinstall the app, this code brings back your account, friends and chats on a new phone. Write it down or keep it somewhere safe. Anyone who has it can take over your account, and nobody, including us, can recover it for you.',
            style: GoogleFonts.dmSans(fontSize: 13, color: p.inkMuted, height: 1.4),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(16)),
            child: SelectableText(code, textAlign: TextAlign.center, style: GoogleFonts.dmMono(fontSize: 17, fontWeight: FontWeight.w700, color: p.ink, height: 1.5)),
          ),
        ]),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: code));
              nexusToast(ctx, 'Copied');
            },
            child: const Text('Copy'),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(firstTime ? 'I have saved it' : 'Close')),
        ],
      ),
    );
  }

  Future<void> _restore() async {
    final name = TextEditingController(text: _username.text);
    final code = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore my account'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, autocorrect: false, decoration: const InputDecoration(prefixText: '@', labelText: 'Username')),
          const SizedBox(height: 8),
          TextField(controller: code, autocorrect: false, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Recovery code', hintText: 'XXXX-XXXX-XXXX-XXXX-XXXX-XXXX')),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Restore'))],
      ),
    );
    // not disposed here: the dialog is still sliding away and would draw one more frame with them
    final u = name.text, c = code.text;
    if (go != true) return;
    await _run(() => _s.recoverAccount(u, c), done: 'Welcome back');
  }

  /// The account exists but this phone no longer has its private key.
  Future<void> _restoreKeys() async {
    final code = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Enter your recovery code'),
        content: TextField(controller: code, autocorrect: false, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Recovery code', hintText: 'XXXX-XXXX-XXXX-XXXX-XXXX-XXXX')),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Restore'))],
      ),
    );
    // not disposed here: the dialog is still sliding away and would draw one more frame with it
    final c = code.text;
    if (go != true) return;
    await _run(() => _s.restoreKeys(c), done: 'Your key is back. Chats work again.');
  }

  List<Widget> _lostKeys(AppPalette p) => [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(28), border: Border.all(color: p.line)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.key_off_rounded, size: 34, color: p.orange),
            const SizedBox(height: 12),
            Text('This phone lost your key', style: GoogleFonts.bricolageGrotesque(fontSize: 24, fontWeight: FontWeight.w800, color: p.ink, letterSpacing: -0.6)),
            const SizedBox(height: 8),
            Text('Your account @${_me!.username} is fine, but the private key that opens your chats is no longer stored on this phone (this can happen after a reinstall). Enter your recovery code to bring it back. Your friends and chats stay.',
                style: GoogleFonts.dmSans(fontSize: 14, color: p.inkMuted, height: 1.4)),
            const SizedBox(height: 18),
            SizedBox(width: double.infinity, height: 52, child: FilledButton(onPressed: _busy ? null : _restoreKeys, child: const Text('Enter my recovery code'))),
            const SizedBox(height: 6),
            Center(child: TextButton(onPressed: _busy ? null : _delete, child: Text('No code? Delete this account and start again', style: TextStyle(color: p.red)))),
          ]),
        ),
      ];

  Future<void> _doSearch() async {
    final q = UsernameRules.normalise(_search.text);
    if (q.isEmpty) return;
    await _run(() async {
      final p = await _s.backend.findExact(q);
      _foundState = p == null ? null : await _s.backend.relationTo(p.username);
      _found = p;
      _searchNote = p == null ? 'No one with that exact username.' : null;
    });
  }

  Future<void> _friendMenu(SocialProfile f) async {
    final p = AppPalette.of(context);
    await showNexusSheet<void>(context, (ctx) {
      Widget item(IconData i, String label, VoidCallback onTap, {Color? color}) => ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(i, color: color ?? p.ink),
            title: Text(label, style: GoogleFonts.dmSans(fontWeight: FontWeight.w700, color: color ?? p.ink)),
            onTap: () {
              Navigator.pop(ctx);
              onTap();
            },
          );
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(f.username, style: GoogleFonts.bricolageGrotesque(fontSize: 24, fontWeight: FontWeight.w800, color: p.ink)),
        const SizedBox(height: 8),
        item(Icons.person_remove_outlined, 'Remove friend', () => _run(() => _s.backend.removeFriend(f.username), done: 'Removed')),
        item(Icons.block_rounded, 'Block', () => _run(() => _s.backend.block(f.username), done: 'Blocked'), color: p.red),
        item(Icons.flag_outlined, 'Report', () => _report(f), color: p.red),
      ]);
    });
  }

  Future<void> _report(SocialProfile f) async {
    final c = TextEditingController();
    final p = AppPalette.of(context);
    final text = await showNexusSheet<String>(context, (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Report ${f.username}', style: GoogleFonts.bricolageGrotesque(fontSize: 24, fontWeight: FontWeight.w800, color: p.ink)),
          const SizedBox(height: 6),
          Text('Messages are private, so tell us what happened in your own words.', style: GoogleFonts.dmSans(fontSize: 13, color: p.inkMuted)),
          const SizedBox(height: 12),
          TextField(controller: c, minLines: 3, maxLines: 5, maxLength: 500, decoration: InputDecoration(filled: true, fillColor: p.soft, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none))),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Send report'))),
        ]));
    // not disposed here: the sheet is still sliding away and would draw one more frame with it
    if (text == null) return;
    await _run(() => _s.backend.report(f.username, text), done: 'Report sent. Thank you.');
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete social account?'),
        content: const Text('Your username, friends and messages are removed from the server. This cannot be undone. Your VTOP data on this phone is not affected.'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete'))],
      ),
    );
    if (ok != true) return;
    await MessageAlerts.disable(_s.backend);
    await _run(() async {
      await _s.deleteAccount();
      await StorageService.setSocialEnabled(false);
      AppMode.social.value = false;
    }, done: 'Social account deleted');
  }

  /// Switches message alerts on or off. Returns whether they are on afterwards.
  Future<bool> _setAlerts(bool on) async {
    if (!on) {
      await MessageAlerts.disable(_s.backend);
      if (mounted) nexusToast(context, 'Message alerts are off.');
      return false;
    }
    final r = await MessageAlerts.enable(_s.backend);
    if (!mounted) return r == AlertsResult.on;
    switch (r) {
      case AlertsResult.on:
        nexusToast(context, 'Message alerts are on.');
      case AlertsResult.notAllowed:
        nexusToast(context, 'Allow notifications for VITAP Nexus in your phone settings first.');
      case AlertsResult.unavailable:
        nexusToast(context, 'Alerts are not set up in this version of the app yet.');
      case AlertsResult.failed:
        nexusToast(context, 'Could not reach the server. Try again.');
    }
    return r == AlertsResult.on;
  }

  Future<void> _turnOff() async {
    // one last call so the server stops waking this phone
    await MessageAlerts.disable(_s.backend);
    if (!mounted) return;
    nexusToast(context, 'Social mode is off. Nothing is sent to the server now.');
    await StorageService.setSocialEnabled(false);
    AppMode.social.value = false;
  }

  Future<void> _openSettings() async {
    final p = AppPalette.of(context);
    var alerts = await MessageAlerts.enabled();
    var activity = await ActivityStatus.enabled();
    if (!mounted) return;
    await showNexusSheet<void>(context, (ctx) {
      Widget item(IconData i, String title, String sub, VoidCallback onTap, {Color? color}) => ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(backgroundColor: (color ?? p.ink).withValues(alpha: 0.1), child: Icon(i, color: color ?? p.ink, size: 20)),
            title: Text(title, style: GoogleFonts.dmSans(fontWeight: FontWeight.w800, color: color ?? p.ink)),
            subtitle: Text(sub, style: GoogleFonts.dmSans(fontSize: 12, color: p.inkMuted)),
            onTap: () {
              Navigator.pop(ctx);
              onTap();
            },
          );
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Social settings', style: GoogleFonts.bricolageGrotesque(fontSize: 24, fontWeight: FontWeight.w800, color: p.ink, letterSpacing: -0.5)),
        const SizedBox(height: 8),
        if (_me != null)
          StatefulBuilder(
            builder: (c, setSheet) => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: CircleAvatar(backgroundColor: p.ink.withValues(alpha: 0.1), child: Icon(Icons.notifications_active_outlined, color: p.ink, size: 20)),
              title: Text('Message alerts', style: GoogleFonts.dmSans(fontWeight: FontWeight.w800, color: p.ink)),
              subtitle: Text('A ping when a friend writes. It shows their name only, never the message.', style: GoogleFonts.dmSans(fontSize: 12, color: p.inkMuted)),
              value: alerts,
              onChanged: (v) async {
                final now = await _setAlerts(v);
                setSheet(() => alerts = now);
              },
            ),
          ),
        if (_me != null)
          StatefulBuilder(
            builder: (c, setSheet) => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: CircleAvatar(backgroundColor: p.ink.withValues(alpha: 0.1), child: Icon(Icons.done_all_rounded, color: p.ink, size: 20)),
              title: Text('Activity status', style: GoogleFonts.dmSans(fontWeight: FontWeight.w800, color: p.ink)),
              subtitle: Text('Let friends see when you are typing and when you have read their messages.', style: GoogleFonts.dmSans(fontSize: 12, color: p.inkMuted)),
              value: activity,
              onChanged: (v) async {
                await ActivityStatus.set(v);
                setSheet(() => activity = v);
              },
            ),
          ),
        if (_me != null) item(Icons.vpn_key_outlined, 'My recovery code', 'Restores your account on a new phone', _showRecoveryCode),
        item(Icons.power_settings_new_rounded, 'Turn social mode off', 'Keeps your account, stops all contact with the server', _turnOff),
        if (_me != null) ...[
          const Divider(height: 24),
          item(Icons.delete_outline_rounded, 'Delete my social account', 'Removes your username, friends and messages. Cannot be undone', _delete, color: p.red),
        ],
        const SizedBox(height: 8),
      ]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final on = StorageService.socialEnabled.value;
    return Scaffold(
      backgroundColor: p.paper,
      body: _loading
          ? ListView(
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
              children: [
                _header(p, StorageService.socialEnabled.value),
                const SkeletonRow(),
                const SkeletonRow(),
                const SkeletonRow(),
              ],
            )
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                children: [
                  _header(p, on),
                  if (!on) ..._intro(p) else if (_me == null) ..._signup(p) else if (!_keysOk) ..._lostKeys(p) else ..._home(p),
                ],
              ),
            ),
    );
  }

  Widget _header(AppPalette p, bool on) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(children: [
          Expanded(child: Text('Social', style: GoogleFonts.bricolageGrotesque(fontSize: 34, fontWeight: FontWeight.w800, color: p.ink, letterSpacing: -1))),
          if (on) IconButton.filledTonal(tooltip: 'Social settings', onPressed: _openSettings, icon: const Icon(Icons.tune_rounded)),
        ]),
      );

  List<Widget> _intro(AppPalette p) {
    Widget point(IconData i, String t) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(color: p.green.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
              child: Icon(i, size: 18, color: p.green),
            ),
            const SizedBox(width: 12),
            Expanded(child: Padding(padding: const EdgeInsets.only(top: 2), child: Text(t, style: GoogleFonts.dmSans(fontSize: 13.5, color: p.ink, height: 1.35)))),
          ]),
        );
    return [
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(28), border: Border.all(color: p.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Social mode', style: GoogleFonts.bricolageGrotesque(fontSize: 26, fontWeight: FontWeight.w800, color: p.ink, letterSpacing: -0.8)),
          const SizedBox(height: 6),
          Text('Add friends by username, plan things together, and chat privately. Flip back to Campus any time with the switch at the top.', style: GoogleFonts.dmSans(fontSize: 14, color: p.inkMuted, height: 1.4)),
          const SizedBox(height: 20),
          point(Icons.dns_outlined, 'This is the only mode that uses a server. Everything else in the app stays on your phone.'),
          point(Icons.lock_outline_rounded, 'Chats are end-to-end encrypted. Only you and your friend can read them.'),
          point(Icons.person_search_outlined, 'People find you only by your exact username, and you choose who to accept.'),
          point(Icons.visibility_outlined, 'The server can see who talks to whom and when, but never what is said.'),
          point(Icons.key_off_outlined, 'Your VTOP password and marks are never sent anywhere.'),
          point(Icons.vpn_key_outlined, 'You get a recovery code. Keep it safe: it restores your account and chats on a new phone. Without it, they are gone.'),
          const SizedBox(height: 6),
          SizedBox(width: double.infinity, height: 54, child: FilledButton(onPressed: () => StorageService.setSocialEnabled(true), child: const Text('Turn on social mode'))),
        ]),
      ),
    ];
  }

  List<Widget> _signup(AppPalette p) => [
        Text('Pick a username', style: GoogleFonts.bricolageGrotesque(fontSize: 26, fontWeight: FontWeight.w800, color: p.ink, letterSpacing: -0.8)),
        const SizedBox(height: 6),
        Text('Friends find you by this. Use a made-up name, not your registration number or real name. You cannot change it later.', style: GoogleFonts.dmSans(fontSize: 13.5, color: p.inkMuted, height: 1.4)),
        const SizedBox(height: 16),
        TextField(
          controller: _username,
          autocorrect: false,
          maxLength: 20,
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9_]'))],
          decoration: InputDecoration(prefixText: '@', errorText: _usernameError, filled: true, fillColor: p.soft, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
          onSubmitted: (_) => _create(),
        ),
        const SizedBox(height: 8),
        SizedBox(width: double.infinity, height: 54, child: FilledButton(onPressed: _busy ? null : _create, child: const Text('Create account'))),
        const SizedBox(height: 6),
        Center(child: TextButton(onPressed: _busy ? null : _restore, child: const Text('I already have an account: restore it'))),
      ];

  List<Widget> _home(AppPalette p) {
    final accent = Theme.of(context).colorScheme.primary;
    final onAccent = Theme.of(context).colorScheme.onPrimary;
    Widget tab(int i, String label, {int badge = 0}) {
      final sel = _tab == i;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (_tab == i) return;
            HapticFeedback.selectionClick();
            setState(() => _tab = i);
          },
          child: SizedBox(
            height: 42,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                style: GoogleFonts.dmSans(fontSize: 13.5, fontWeight: FontWeight.w800, color: sel ? onAccent : p.inkMuted),
                child: Text(label),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
                child: badge > 0
                    ? Container(
                        key: ValueKey(badge),
                        margin: const EdgeInsets.only(left: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(color: sel ? onAccent : p.red, borderRadius: BorderRadius.circular(10)),
                        child: Text('$badge', style: GoogleFonts.dmSans(fontSize: 11, fontWeight: FontWeight.w800, color: sel ? accent : Colors.white)),
                      )
                    : const SizedBox.shrink(key: ValueKey(0)),
              ),
            ]),
          ),
        ),
      );
    }

    return [
      FadeSlideIn(
       child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(24), border: Border.all(color: p.line)),
        child: Row(children: [
          SocialAvatar(name: _me!.username, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('@${_me!.username}', style: GoogleFonts.dmSans(fontSize: 16, fontWeight: FontWeight.w800, color: p.ink)),
              const SizedBox(height: 2),
              Row(children: [
                Icon(Icons.lock_rounded, size: 11, color: p.green),
                const SizedBox(width: 4),
                Flexible(child: Text('Only friends you accept can message you', maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.inkMuted))),
              ]),
            ]),
          ),
        ]),
       ),
      ),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(20)),
        child: Stack(children: [
          // one thumb that glides to the chosen tab
          Positioned.fill(
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              alignment: Alignment(_tab - 1.0, 0),
              child: FractionallySizedBox(widthFactor: 1 / 3, heightFactor: 1, child: DecoratedBox(decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(16)))),
            ),
          ),
          Row(children: [tab(0, 'Friends', badge: _unread.values.fold(0, (a, b) => a + b)), tab(1, 'Requests', badge: _requests.length), tab(2, 'Add')]),
        ]),
      ),
      const SizedBox(height: 16),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: SlideTransition(position: Tween(begin: const Offset(0, 0.03), end: Offset.zero).animate(anim), child: child),
        ),
        layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
        child: Column(
          key: ValueKey(_tab),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _tab == 0 ? _friendsTab(p) : (_tab == 1 ? _requestsTab(p) : _addTab(p)),
        ),
      ),
    ];
  }

  Widget _empty(AppPalette p, NexusIllo kind, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
        child: Column(children: [
          NexusIllustration(kind: kind, size: 120),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center, style: GoogleFonts.dmSans(color: p.inkMuted, height: 1.4)),
        ]),
      );

  Widget _row(AppPalette p, {required String title, String? sub, Color? subColor, required List<Widget> trailing, VoidCallback? onTap, VoidCallback? onLong, int index = 0}) => FadeSlideIn(
       delay: Duration(milliseconds: 45 * (index > 6 ? 6 : index)),
       child: Pressable(
        onTap: onTap,
        onLongPress: onLong,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: p.line)),
          child: Row(children: [
            SocialAvatar(name: title, size: 44),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('@$title', style: GoogleFonts.dmSans(fontSize: 15, fontWeight: FontWeight.w800, color: p.ink)),
              if (sub != null) Text(sub, style: GoogleFonts.dmSans(fontSize: 12, fontWeight: subColor == null ? FontWeight.w400 : FontWeight.w700, color: subColor ?? p.inkMuted)),
            ])),
            ...trailing,
          ]),
        ),
       ),
      );

  List<Widget> _friendsTab(AppPalette p) {
    if (_friends.isEmpty) {
      return [_empty(p, NexusIllo.empty, 'No friends yet.\nOpen Add and type their exact username.')];
    }
    return [
      for (final (i, f) in _friends.indexed)
        _row(
          p,
          index: i,
          title: f.username,
          sub: _schedules[f.username]?.week.statusAt(DateTime.now()).label ?? 'Tap to chat, hold for more',
          subColor: _schedules[f.username] == null ? null : (_schedules[f.username]!.week.statusAt(DateTime.now()).free ? p.green : p.orange),
          trailing: [
            IconButton(
              tooltip: 'Free time',
              visualDensity: VisualDensity.compact,
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FreeTimeScreen(session: _s, friend: f))).then((_) => _refresh()),
              icon: Icon(Icons.event_available_outlined, color: p.inkMuted, size: 22),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack), child: child),
              child: (_unread[f.username] ?? 0) > 0
                  ? Container(
                      key: ValueKey(_unread[f.username]),
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: p.red, borderRadius: BorderRadius.circular(12)),
                      child: Text('${_unread[f.username]}', style: GoogleFonts.dmSans(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
                    )
                  : const SizedBox.shrink(key: ValueKey(0)),
            ),
            Icon(Icons.chat_bubble_outline_rounded, color: p.inkMuted, size: 20),
          ],
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SocialChatScreen(session: _s, friend: f))).then((_) => _refreshUnread()), onLong: () => _friendMenu(f),
        ),
    ];
  }

  List<Widget> _requestsTab(AppPalette p) {
    if (_requests.isEmpty) {
      return [_empty(p, NexusIllo.rest, 'No requests waiting.')];
    }
    return [
      for (final (i, r) in _requests.indexed)
        _row(p, index: i, title: r.from, sub: 'wants to be your friend', trailing: [
          IconButton(tooltip: 'Decline', onPressed: _busy ? null : () => _run(() => _s.backend.respond(r.from, accept: false)), icon: const Icon(Icons.close_rounded)),
          IconButton.filled(tooltip: 'Accept', onPressed: _busy ? null : () => _run(() => _s.backend.respond(r.from, accept: true), done: 'You are now friends with ${r.from}'), icon: const Icon(Icons.check_rounded)),
        ]),
    ];
  }

  List<Widget> _addTab(AppPalette p) {
    final f = _found;
    final st = _foundState;
    Widget action() {
      switch (st) {
        case RelationState.friends:
          return Text('Friends', style: GoogleFonts.dmSans(fontWeight: FontWeight.w800, color: p.green));
        case RelationState.requestSent:
          return Text('Request sent', style: GoogleFonts.dmSans(fontWeight: FontWeight.w800, color: p.inkMuted));
        case RelationState.blockedByMe:
          return TextButton(onPressed: () => _run(() async {
                await _s.backend.unblock(f!.username);
              }, done: 'Unblocked'), child: const Text('Unblock'));
        case RelationState.requestReceived:
          return FilledButton(onPressed: () => _run(() => _s.backend.respond(f!.username, accept: true), done: 'You are now friends'), child: const Text('Accept'));
        default:
          return FilledButton(onPressed: _busy ? null : () => _run(() async {
                await _s.backend.sendRequest(f!.username);
                _foundState = RelationState.requestSent;
              }, done: 'Request sent'), child: const Text('Add'));
      }
    }

    return [
      Text('Type their exact username. There is no list of people to browse.', style: GoogleFonts.dmSans(fontSize: 13, color: p.inkMuted)),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: TextField(
            controller: _search,
            autocorrect: false,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9_@]'))],
            decoration: InputDecoration(prefixText: '@', hintText: 'username', filled: true, fillColor: p.soft, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
            onSubmitted: (_) => _doSearch(),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filled(onPressed: _busy ? null : _doSearch, icon: const Icon(Icons.search_rounded)),
      ]),
      const SizedBox(height: 16),
      if (f != null) _row(p, title: f.username, trailing: [action()]),
      if (_searchNote != null) _empty(p, NexusIllo.search, _searchNote!),
    ];
  }
}
