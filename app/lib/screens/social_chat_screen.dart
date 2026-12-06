import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../social/chat_payload.dart';
import '../social/gallery_save.dart';
import '../social/photo_prep.dart';
import '../social/social_widgets.dart';
import '../widgets/motion/nexus_illustrations.dart';
import '../social/activity_status.dart';
import '../social/social_backend.dart';
import '../social/social_session.dart';
import '../theme/app_theme.dart';
import '../widgets/sheet_kit.dart';
import 'free_time_screen.dart';

/// A one-to-one chat. Messages are sealed on this phone before they leave it.
class SocialChatScreen extends StatefulWidget {
  final SocialSession session;
  final SocialProfile friend;
  const SocialChatScreen({super.key, required this.session, required this.friend});

  @override
  State<SocialChatScreen> createState() => _SocialChatScreenState();
}

class _SocialChatScreenState extends State<SocialChatScreen> with WidgetsBindingObserver {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  StreamSubscription<List<PlainMessage>>? _sub;
  List<PlainMessage> _list = const [];
  int _theirRead = 0; // the newest of my messages my friend has seen
  int _lastMarked = 0; // the newest of their messages I have told the server I read
  bool _foreground = true;
  bool _sending = false;
  TypingLine? _line;
  StreamSubscription<void>? _typingSub;
  Timer? _typingTimer;
  bool _peerTyping = false;
  PlainMessage? _replyTo; // the message my next message answers
  bool _keyChanged = false; // the friend's security key is not the one first seen
  bool _showJump = false; // scrolled up from the newest message
  final Set<String> _animated = {}; // messages already on screen: only new ones ease in
  bool _historyShown = false;
  StreamSubscription<void>? _readSub;
  DateTime _lastTypedSent = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_onScroll);
    _sub = widget.session.chat(widget.friend).listen((batch) {
      if (!mounted) return;
      // their message has arrived, so they are no longer "typing"
      final arrived = batch.where((m) => !m.mine).length > _list.where((m) => !m.mine).length;
      setState(() {
        _list = batch;
        if (arrived) _peerTyping = false;
      });
      _catchUp(batch);
    });
    _openTyping();
    _checkKey();
    // a toast left over from the friends list must not float over the message box
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.of(context).clearSnackBars();
    });
  }

  Future<void> _checkKey() async {
    final changed = await widget.session.keyChanged(widget.friend);
    if (mounted && changed != _keyChanged) setState(() => _keyChanged = changed);
  }

  Future<void> _openTyping() async {
    try {
      final line = await widget.session.openTyping(widget.friend);
      if (!mounted) {
        await line.close();
        return;
      }
      _line = line;
      // the friend has just read my messages: show the double tick now, not at the next refresh
      _readSub = line.reads.listen((_) => _refreshRead());
      _typingSub = line.others.listen((_) {
        if (!mounted) return;
        setState(() => _peerTyping = true);
        _typingTimer?.cancel();
        // no signal for a few seconds means they stopped
        _typingTimer = Timer(const Duration(seconds: 4), () {
          if (mounted) setState(() => _peerTyping = false);
        });
      });
    } catch (_) {
      // the indicator is a nicety; chat works without it
    }
  }

  /// Tells my friend I am typing, at most every two seconds (and never if I turned it off).
  Future<void> _onTyping(String text) async {
    if (text.trim().isEmpty || _line == null) return;
    final now = DateTime.now();
    if (now.difference(_lastTypedSent) < const Duration(seconds: 2)) return;
    _lastTypedSent = now;
    if (await ActivityStatus.enabled()) _line?.typed();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.removeListener(_onScroll);
    _sub?.cancel();
    _typingSub?.cancel();
    _readSub?.cancel();
    _typingTimer?.cancel();
    _line?.close();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) _catchUp(_list);
  }

  /// Marks what is on screen as read (only while the app is in front) and refreshes my ticks.
  Future<void> _catchUp(List<PlainMessage> batch) async {
    try {
      var newest = 0;
      for (final m in batch) {
        if (!m.mine && m.number > newest) newest = m.number;
      }
      if (_foreground && newest > _lastMarked) {
        _lastMarked = newest;
        await widget.session.markSeen(widget.friend, newest);
        // tell the friend's open chat right away (only if my read receipts are on)
        if (await ActivityStatus.enabled()) _line?.signalRead();
      }
      await _refreshRead();
    } catch (_) {
      // ticks are a nicety: the next update tries again
    }
  }

  Future<void> _refreshRead() async {
    try {
      final state = await widget.session.readState(widget.friend);
      if (mounted && state.theirRead != _theirRead) setState(() => _theirRead = state.theirRead);
    } catch (_) {}
  }

  Future<void> _send() async {
    final t = _text.text;
    if (t.trim().isEmpty || _sending) return;
    setState(() => _sending = true);
    HapticFeedback.selectionClick();
    try {
      await widget.session.sendText(widget.friend, t, replyTo: _replyTo);
      _text.clear();
      if (mounted) setState(() => _replyTo = null);
      WidgetsBinding.instance.addPostFrameCallback((_) => _toLatest());
    } on SocialException catch (e) {
      if (mounted) nexusToast(context, e.message, error: true, lift: 76);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// Camera or gallery, then shrink, preview with a caption box, and send it sealed.
  Future<void> _attach() async {
    if (_sending) return;
    final p = AppPalette.of(context);
    final source = await showNexusSheet<String>(context, (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Send a photo', style: GoogleFonts.bricolageGrotesque(fontSize: 24, fontWeight: FontWeight.w800, color: p.ink)),
          const SizedBox(height: 6),
          ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.photo_camera_outlined, color: p.ink), title: Text('Take a photo', style: GoogleFonts.dmSans(fontWeight: FontWeight.w700, color: p.ink)), onTap: () => Navigator.pop(ctx, 'camera')),
          ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.photo_library_outlined, color: p.ink), title: Text('Choose from gallery', style: GoogleFonts.dmSans(fontWeight: FontWeight.w700, color: p.ink)), onTap: () => Navigator.pop(ctx, 'gallery')),
        ]));
    if (source == null || !mounted) return;
    try {
      final Uint8List? original;
      if (source == 'camera') {
        final shot = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 2000, imageQuality: 92);
        original = shot == null ? null : await shot.readAsBytes();
      } else {
        final picked = await FilePicker.pickFile(type: FileType.image);
        original = picked == null ? null : await picked.readAsBytes();
      }
      if (original == null) return;
      final jpeg = await PhotoPrep.shrink(original);
      if (!mounted) return;
      if (jpeg == null) {
        nexusToast(context, 'That file is not a picture.', error: true, lift: 76);
        return;
      }
      final caption = await _confirmPhoto(jpeg);
      if (caption == null || !mounted) return;
      setState(() => _sending = true);
      HapticFeedback.selectionClick();
      await widget.session.sendImage(widget.friend, jpeg, caption: caption, replyTo: _replyTo);
      if (mounted) setState(() => _replyTo = null);
      WidgetsBinding.instance.addPostFrameCallback((_) => _toLatest());
    } on SocialException catch (e) {
      if (mounted) nexusToast(context, e.message, error: true, lift: 76);
    } catch (_) {
      if (mounted) nexusToast(context, 'Could not send that photo. Please try again.', error: true, lift: 76);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// Shows the picture about to be sent. Returns its caption (possibly empty), or null if cancelled.
  Future<String?> _confirmPhoto(Uint8List jpeg) async {
    final caption = TextEditingController();
    final p = AppPalette.of(context);
    final result = await showNexusSheet<String>(context, (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Send photo', style: GoogleFonts.bricolageGrotesque(fontSize: 24, fontWeight: FontWeight.w800, color: p.ink)),
          const SizedBox(height: 10),
          Center(child: ClipRRect(borderRadius: BorderRadius.circular(16), child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 300), child: Image.memory(jpeg, fit: BoxFit.contain)))),
          const SizedBox(height: 10),
          Row(children: [
            Icon(Icons.lock_rounded, size: 12, color: p.green),
            const SizedBox(width: 4),
            Expanded(child: Text('Encrypted on your phone. Only ${widget.friend.username} can open it. Photos are removed from the server after ${SocialSession.photoLifetime.inDays} days.', style: GoogleFonts.dmSans(fontSize: 12, color: p.inkMuted))),
          ]),
          const SizedBox(height: 10),
          TextField(
            controller: caption,
            maxLength: 300,
            decoration: InputDecoration(counterText: '', hintText: 'Add a caption (optional)', filled: true, fillColor: p.soft, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
          ),
          const SizedBox(height: 10),
          SizedBox(width: double.infinity, height: 50, child: FilledButton.icon(onPressed: () => Navigator.pop(ctx, caption.text), icon: const Icon(Icons.send_rounded), label: const Text('Send'))),
        ]));
    // not disposed here: the sheet is still sliding away and would draw one more frame with it
    return result;
  }

  /// Long-press on a message: react, reply or copy.
  Future<void> _menu(PlainMessage m) async {
    final p = AppPalette.of(context);
    final myName = (await widget.session.profile())?.username;
    if (!mounted) return;
    HapticFeedback.selectionClick();
    await showNexusSheet<void>(context, (ctx) {
      Widget action(IconData i, String label, VoidCallback onTap) => ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(i, color: p.ink),
            title: Text(label, style: GoogleFonts.dmSans(fontWeight: FontWeight.w700, color: p.ink)),
            onTap: () {
              Navigator.pop(ctx);
              onTap();
            },
          );
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (final e in kReactions)
            GestureDetector(
              onTap: () {
                Navigator.pop(ctx);
                _react(m, e);
              },
              child: Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: m.reactions[myName] == e ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.18) : p.soft,
                  shape: BoxShape.circle,
                ),
                child: Text(e, style: const TextStyle(fontSize: 24)),
              ),
            ),
        ]),
        const SizedBox(height: 10),
        if (m.readable) action(Icons.reply_rounded, 'Reply', () => setState(() => _replyTo = m)),
        if (m.readable && m.text.isNotEmpty) action(Icons.copy_rounded, 'Copy', () => Clipboard.setData(ClipboardData(text: m.text))),
        if (m.mine) action(Icons.delete_outline_rounded, 'Delete for everyone', () => _deleteForEveryone(m)),
      ]);
    });
  }

  Future<void> _deleteForEveryone(PlainMessage m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete for everyone?'),
        content: Text('This removes it for both of you${m.imagePath != null ? ' and deletes the photo from the server' : ''}. ${widget.friend.username} may already have seen it.'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete'))],
      ),
    );
    if (ok != true) return;
    try {
      await widget.session.deleteForEveryone(m);
      // drop it from the screen at once; the server confirms on the next refresh
      if (mounted) setState(() => _list = [for (final x in _list) if (x.id != m.id) x]);
    } on SocialException catch (e) {
      if (mounted) nexusToast(context, e.message, error: true, lift: 76);
    }
  }

  Future<void> _react(PlainMessage m, String emoji) async {
    try {
      await widget.session.react(widget.friend, m, emoji);
    } on SocialException catch (e) {
      if (mounted) nexusToast(context, e.message, error: true, lift: 76);
    }
  }

  /// Shown when the friend's security key is not the one first seen.
  Widget _keyBanner(AppPalette p) => Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: p.orange.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(16), border: Border.all(color: p.orange.withValues(alpha: 0.5))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.warning_amber_rounded, color: p.orange, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text('@${widget.friend.username}\'s security code changed', style: GoogleFonts.dmSans(fontWeight: FontWeight.w800, color: p.ink))),
          ]),
          const SizedBox(height: 6),
          Text('This happens if they deleted and remade their account. It can also mean someone is pretending to be them. Compare the safety number with them in person before you keep chatting.',
              style: GoogleFonts.dmSans(fontSize: 12.5, color: p.ink, height: 1.35)),
          const SizedBox(height: 8),
          Wrap(children: [
            TextButton(onPressed: _showSafety, child: const Text('Check safety number')),
            TextButton(
              onPressed: () async {
                await widget.session.trustKey(widget.friend);
                if (mounted) setState(() => _keyChanged = false);
              },
              child: const Text('I trust the new code'),
            ),
          ]),
        ]),
      );

  /// Small pills under a message: each distinct emoji with a count when more than one person used it.
  Widget _reactionChips(AppPalette p, Color accent, PlainMessage m) {
    final counts = <String, int>{};
    for (final e in m.reactions.values) {
      counts[e] = (counts[e] ?? 0) + 1;
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 8, left: 6, right: 6),
      child: Wrap(spacing: 4, children: [
        for (final e in counts.entries)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.line)),
            child: Text(e.value > 1 ? '${e.key} ${e.value}' : e.key, style: GoogleFonts.dmSans(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.ink)),
          ),
      ]),
    );
  }

  Future<void> _showSafety() async {
    final number = await widget.session.safetyNumberWith(widget.friend);
    if (!mounted) return;
    final p = AppPalette.of(context);
    await showNexusSheet<void>(context, (_) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Safety number', style: GoogleFonts.bricolageGrotesque(fontSize: 26, fontWeight: FontWeight.w800, color: p.ink, letterSpacing: -0.6)),
          const SizedBox(height: 10),
          Text('Messages with ${widget.friend.username} are end-to-end encrypted: only your two phones can read them. If you and your friend see this same number when you compare in person, nobody has tampered with the connection.',
              style: GoogleFonts.dmSans(fontSize: 13.5, color: p.inkMuted, height: 1.4)),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(20)),
            child: Text(number, textAlign: TextAlign.center, style: GoogleFonts.dmMono(fontSize: 19, fontWeight: FontWeight.w700, color: p.ink, height: 1.5)),
          ),
          const SizedBox(height: 14),
        ]));
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final away = _scroll.offset > 320; // the list is upside down: 0 is the newest message
    if (away != _showJump) setState(() => _showJump = away);
  }

  void _toLatest() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(0, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
  }

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  String _dayLabel(DateTime d) {
    final now = DateTime.now();
    if (_sameDay(d, now)) return 'Today';
    if (_sameDay(d, now.subtract(const Duration(days: 1)))) return 'Yesterday';
    return DateFormat(d.year == now.year ? 'EEE, d MMM' : 'd MMM yyyy').format(d);
  }

  /// Two messages belong together when the same person sent them within a few minutes.
  static bool _joined(PlainMessage a, PlainMessage b) => a.mine == b.mine && _sameDay(a.at, b.at) && b.at.difference(a.at).inMinutes < 5;

  /// The conversation. The list is turned upside down so it always rests on the newest message:
  /// opening the chat, a keyboard appearing, or a photo finishing loading never leaves you stranded
  /// in the middle.
  Widget _messagesArea(AppPalette p, Color accent) {
    final list = [for (final m in _list) if (!m.hidden) m];
    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const NexusIllustration(kind: NexusIllo.empty, size: 110),
            const SizedBox(height: 10),
            Text('Say hello to ${widget.friend.username}.\nOnly the two of you can read this.', textAlign: TextAlign.center, style: GoogleFonts.dmSans(fontSize: 14, color: p.inkMuted, height: 1.4)),
          ]),
        ),
      );
    }
    if (!_historyShown) {
      _historyShown = true;
      _animated.addAll(list.map((m) => m.id)); // what is already here simply appears
    }
    return Stack(children: [
      ListView.builder(
        reverse: true,
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        itemCount: list.length,
        itemBuilder: (context, i) {
          final k = list.length - 1 - i;
          final m = list[k];
          final prev = k > 0 ? list[k - 1] : null;
          final next = k < list.length - 1 ? list[k + 1] : null;
          final withPrev = prev != null && _joined(prev, m);
          final withNext = next != null && _joined(m, next);
          final newDay = prev == null || !_sameDay(prev.at, m.at);
          final animate = _animated.add(m.id); // true only the first time this message is built
          Widget row = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (newDay)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 12),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(12)),
                    child: Text(_dayLabel(m.at), style: GoogleFonts.dmSans(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.inkMuted)),
                  ),
                ),
              ),
            _bubble(p, accent, m, withPrev: withPrev, withNext: withNext),
          ]);
          if (animate) row = FadeSlideIn(distance: 10, child: row);
          return row;
        },
      ),
      Positioned(
        right: 16,
        bottom: 12,
        child: IgnorePointer(
          ignoring: !_showJump,
          child: AnimatedSlide(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            offset: _showJump ? Offset.zero : const Offset(0, 1.6),
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 160),
              opacity: _showJump ? 1 : 0,
              child: Material(
                color: p.surface,
                elevation: 3,
                shape: CircleBorder(side: BorderSide(color: p.line)),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _toLatest,
                  child: Padding(padding: const EdgeInsets.all(9), child: Icon(Icons.keyboard_arrow_down_rounded, color: p.ink, semanticLabel: 'Jump to the newest message')),
                ),
              ),
            ),
          ),
        ),
      ),
    ]);
  }

  /// One message. Neighbours from the same person are tucked together; only the last of a run
  /// shows the time and the ticks.
  Widget _bubble(AppPalette p, Color accent, PlainMessage m, {required bool withPrev, required bool withNext}) {
    final reacted = m.reactions.isNotEmpty;
    final onMine = Theme.of(context).colorScheme.onPrimary; // readable on the accent, light or dark
    final lightBubble = ThemeData.estimateBrightnessForColor(accent) == Brightness.light;
    const big = Radius.circular(20), small = Radius.circular(6), tail = Radius.circular(5);
    final seen = m.number <= _theirRead && _theirRead > 0;
    // the side the bubble sits on gets tighter corners where it joins a neighbour
    final inner = BorderRadius.only(
      topLeft: m.mine || !withPrev ? big : small,
      topRight: !m.mine || !withPrev ? big : small,
      bottomLeft: m.mine ? big : (withNext ? small : tail),
      bottomRight: !m.mine ? big : (withNext ? small : tail),
    );
    return Align(
      alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: m.mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Pressable(
            scale: 0.985,
            onLongPress: () => _menu(m),
            child: Container(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.76),
              margin: EdgeInsets.only(bottom: reacted ? 2 : (withNext ? 2 : 8)),
              padding: EdgeInsets.fromLTRB(14, 9, 14, withNext ? 9 : 7),
              decoration: BoxDecoration(
                color: m.mine ? accent : p.surface,
                border: m.mine ? null : Border.all(color: p.line),
                borderRadius: inner,
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                if (m.quote != null)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
                    decoration: BoxDecoration(
                      color: (m.mine ? onMine : accent).withValues(alpha: m.mine ? 0.18 : 0.10),
                      borderRadius: BorderRadius.circular(10),
                      border: Border(left: BorderSide(color: m.mine ? onMine : accent, width: 3)),
                    ),
                    child: Text(m.quote!, maxLines: 2, overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontSize: 12, color: (m.mine ? onMine : p.ink).withValues(alpha: 0.85))),
                  ),
                if (m.imagePath != null)
                  Padding(
                    padding: EdgeInsets.only(bottom: m.text.isEmpty ? 0 : 6),
                    child: _PhotoView(key: ValueKey('photo-${m.id}'), session: widget.session, friend: widget.friend, message: m),
                  ),
                if (m.imagePath == null || m.text.isNotEmpty)
                  Text(m.text, style: GoogleFonts.dmSans(fontSize: 14.5, height: 1.3, color: m.mine ? onMine : (m.readable ? p.ink : p.inkMuted), fontStyle: m.readable ? FontStyle.normal : FontStyle.italic)),
                if (!withNext) ...[
                  const SizedBox(height: 2),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(DateFormat('h:mm a').format(m.at), style: GoogleFonts.dmSans(fontSize: 10, color: (m.mine ? onMine : p.inkMuted).withValues(alpha: 0.75))),
                    if (m.mine) ...[
                      const SizedBox(width: 4),
                      // one tick: sent. Two ticks: your friend has seen it
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        transitionBuilder: (child, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: child)),
                        child: Icon(
                          seen ? Icons.done_all_rounded : Icons.done_rounded,
                          key: ValueKey(seen),
                          size: 15,
                          semanticLabel: seen ? 'Seen' : 'Sent',
                          color: seen ? (lightBubble ? const Color(0xFF0B7A45) : const Color(0xFFB9F6CA)) : onMine.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ]),
                ],
              ]),
            ),
          ),
          if (reacted) _reactionChips(p, accent, m),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final accent = Theme.of(context).colorScheme.primary;
    return Scaffold(
      backgroundColor: p.paper,
      appBar: AppBar(
        backgroundColor: p.paper,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        title: Row(children: [
          SocialAvatar(name: widget.friend.username, size: 36),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.friend.username, style: GoogleFonts.bricolageGrotesque(fontSize: 19, fontWeight: FontWeight.w800, color: p.ink)),
          if (_peerTyping)
            Text('typing…', style: GoogleFonts.dmSans(fontSize: 11.5, fontWeight: FontWeight.w800, color: accent))
          else
            Row(children: [
              Icon(Icons.lock_rounded, size: 11, color: p.green),
              const SizedBox(width: 4),
              Text('End-to-end encrypted', style: GoogleFonts.dmSans(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.inkMuted)),
            ]),
          ])),
        ]),
        actions: [
          IconButton(
            tooltip: 'Free time',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FreeTimeScreen(session: widget.session, friend: widget.friend))),
            icon: const Icon(Icons.event_available_outlined),
          ),
          IconButton(tooltip: 'Safety number', onPressed: _showSafety, icon: const Icon(Icons.verified_user_outlined)),
        ],
      ),
      body: Column(children: [
        if (_keyChanged) _keyBanner(p),
        Expanded(child: _messagesArea(p, accent)),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _replyTo == null ? const SizedBox(width: double.infinity) : Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                  decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(16), border: Border(left: BorderSide(color: accent, width: 3))),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_replyTo!.mine ? 'Replying to yourself' : 'Replying to @${widget.friend.username}', style: GoogleFonts.dmSans(fontSize: 11.5, fontWeight: FontWeight.w800, color: accent)),
                        Text(ChatPayload.snippet(_replyTo!.preview), maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontSize: 13, color: p.inkMuted)),
                      ]),
                    ),
                    IconButton(tooltip: 'Cancel reply', visualDensity: VisualDensity.compact, onPressed: () => setState(() => _replyTo = null), icon: Icon(Icons.close_rounded, size: 18, color: p.inkMuted)),
                  ]),
                ),
              ),
              Row(children: [
              IconButton(tooltip: 'Send a photo', onPressed: _sending ? null : _attach, icon: const Icon(Icons.add_photo_alternate_outlined)),
              Expanded(
                child: TextField(
                  controller: _text,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 2000,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: _onTyping,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: 'Message',
                    filled: true,
                    fillColor: p.soft,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _text,
                builder: (context, v, _) {
                  final ready = v.text.trim().isNotEmpty && !_sending;
                  return AnimatedScale(
                    scale: ready ? 1 : 0.88,
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOutBack,
                    child: IconButton.filled(onPressed: ready ? _send : null, icon: const Icon(Icons.send_rounded)),
                  );
                },
              ),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }
}


/// One photo inside a bubble: downloads the sealed picture, opens it with the pair's key and shows it.
class _PhotoView extends StatefulWidget {
  final SocialSession session;
  final SocialProfile friend;
  final PlainMessage message;
  const _PhotoView({super.key, required this.session, required this.friend, required this.message});

  @override
  State<_PhotoView> createState() => _PhotoViewState();
}

class _PhotoViewState extends State<_PhotoView> {
  late Future<Uint8List?> _bytes = _load();
  bool _gone = false; // expired or deleted, as opposed to a connection problem

  Future<Uint8List?> _load() async {
    try {
      return await widget.session.loadImage(widget.friend, widget.message);
    } on MediaGoneException {
      _gone = true;
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    Widget box(Widget child, {VoidCallback? onTap}) => GestureDetector(
          onTap: onTap,
          child: Container(
            width: 200,
            height: 140,
            decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(14)),
            child: Center(child: child),
          ),
        );
    return FutureBuilder<Uint8List?>(
      future: _bytes,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return box(const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.4)));
        }
        final data = snap.data;
        if (data == null && _gone) {
          return box(Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.hourglass_disabled_rounded, color: p.inkMuted),
            const SizedBox(height: 6),
            Text('Photo expired\nor was removed', textAlign: TextAlign.center, style: GoogleFonts.dmSans(fontSize: 12, color: p.inkMuted)),
          ]));
        }
        if (data == null) {
          return box(
            Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.broken_image_outlined, color: p.inkMuted),
              const SizedBox(height: 6),
              Text('Photo unavailable.\nTap to retry', textAlign: TextAlign.center, style: GoogleFonts.dmSans(fontSize: 12, color: p.inkMuted)),
            ]),
            onTap: () => setState(() {
              _gone = false;
              _bytes = _load();
            }),
          );
        }
        return GestureDetector(
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _PhotoViewer(bytes: data))),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 230, maxHeight: 300),
              child: Image.memory(data, fit: BoxFit.contain, cacheWidth: 800, gaplessPlayback: true),
            ),
          ),
        );
      },
    );
  }
}

/// Full-screen photo with pinch-to-zoom.
class _PhotoViewer extends StatelessWidget {
  final Uint8List bytes;
  const _PhotoViewer({required this.bytes});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          actions: [
            Builder(
              builder: (context) => IconButton(
                tooltip: 'Save to gallery',
                icon: const Icon(Icons.download_rounded),
                onPressed: () async {
                  final ok = await GallerySave.save(bytes);
                  if (context.mounted) nexusToast(context, ok ? 'Saved to Pictures/VITAP Nexus' : 'Could not save the photo.', error: !ok, lift: 0);
                },
              ),
            ),
          ],
        ),
        body: Center(child: InteractiveViewer(minScale: 1, maxScale: 5, child: Image.memory(bytes, fit: BoxFit.contain))),
      );
}
