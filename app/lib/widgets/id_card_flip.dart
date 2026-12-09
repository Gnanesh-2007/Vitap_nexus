import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../services/biometric_service.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';

/// Where one student's ID card picture is kept: the app's private folder, nowhere else.
Future<File> idCardFile(String user) async {
  final safe = user.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
  return File('${(await getApplicationDocumentsDirectory()).path}/id_card_$safe');
}

/// The student pass with a hidden back: swipe it sideways and it turns over to the real ID
/// card. It turns itself back when the app goes to the background.
class IdCardFlip extends StatefulWidget {
  final Widget front;
  final String user;

  /// Replaceable for tests.
  final Future<File> Function(String user) locate;
  const IdCardFlip({super.key, required this.front, required this.user, this.locate = idCardFile});

  @override
  State<IdCardFlip> createState() => IdCardFlipState();
}

class IdCardFlipState extends State<IdCardFlip> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _turn = AnimationController(vsync: this, duration: const Duration(milliseconds: 620));
  File? _card;
  Offset? _start;
  Offset? _last;
  DateTime _at = DateTime.now();
  bool _showingBack = false;
  bool _busy = false;
  int _version = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // not while the photo picker is open: that also sends the app to the background
    if (state == AppLifecycleState.paused && !_busy) {
      _showingBack = false;
      _turn.value = 0;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _turn.dispose();
    super.dispose();
  }

  Future<void> flip() async {
    if (_busy) return;
    if (_showingBack) {
      _showingBack = false;
      HapticFeedback.mediumImpact();
      await _turn.reverse();
      return;
    }
    _busy = true;
    try {
      final file = await widget.locate(widget.user);
      final saved = file.existsSync();
      // with app lock on, seeing the card needs the same fingerprint or face
      if (saved && StorageService.isBiometricEnabledSync() && await BiometricService.isBiometricAvailable()) {
        final ok = await BiometricService.authenticate(title: 'Show ID card', subtitle: 'Verify with your fingerprint or face');
        if (!ok) return;
      }
      if (!mounted) return;
      setState(() => _card = saved ? file : null);
      _showingBack = true;
      HapticFeedback.mediumImpact();
      _turn.forward();
    } finally {
      _busy = false;
    }
  }

  Future<void> _pick(ImageSource source) async {
    _busy = true;
    try {
      final picked = await ImagePicker().pickImage(source: source, maxWidth: 1800, imageQuality: 92);
      if (picked == null) return;
      final file = await widget.locate(widget.user);
      await File(picked.path).copy(file.path);
      try {
        await File(picked.path).delete(); // the picker's temporary copy
      } catch (_) {}
      await FileImage(file).evict();
      if (mounted) {
        setState(() {
          _card = file;
          _version++;
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Couldn't add that picture. Try another.")));
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _remove() async {
    final file = _card;
    if (file == null) return;
    if (file.existsSync()) await file.delete();
    await FileImage(file).evict();
    if (mounted) setState(() => _card = null);
  }

  void _menu() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) {
        Widget item(IconData icon, String label, VoidCallback run) => ListTile(
              leading: Icon(icon),
              title: Text(label),
              onTap: () {
                Navigator.pop(sheet);
                run();
              },
            );
        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            item(Icons.photo_library_rounded, 'Replace from gallery', () => _pick(ImageSource.gallery)),
            item(Icons.photo_camera_rounded, 'Retake with camera', () => _pick(ImageSource.camera)),
            item(Icons.delete_outline_rounded, 'Remove from this phone', _remove),
          ]),
        );
      },
    );
  }

  Widget _back(AppPalette p) {
    final card = _card;
    return Container(
      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(30), border: Border.all(color: p.line)),
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.all(12),
      child: card != null
          ? GestureDetector(
              onLongPress: _menu,
              child: Stack(children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.file(card, key: ValueKey(_version), fit: BoxFit.contain, errorBuilder: (_, _, _) => const Center(child: Text("This picture can't be shown."))),
                  ),
                ),
                Positioned(top: 0, right: 0, child: IconButton.filledTonal(tooltip: 'Change ID card', onPressed: _menu, icon: const Icon(Icons.more_horiz_rounded))),
              ]),
            )
          : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.badge_rounded, size: 46, color: p.inkMuted),
              const SizedBox(height: 12),
              Text('Add your ID card', style: GoogleFonts.bricolageGrotesque(fontSize: 20, fontWeight: FontWeight.w800, color: p.ink)),
              const SizedBox(height: 6),
              Text('Kept only on this phone. Never uploaded.', textAlign: TextAlign.center, style: GoogleFonts.dmSans(fontSize: 12.5, color: p.inkMuted)),
              const SizedBox(height: 16),
              FilledButton.icon(onPressed: () => _pick(ImageSource.gallery), icon: const Icon(Icons.photo_library_rounded, size: 18), label: const Text('Choose photo')),
              TextButton.icon(onPressed: () => _pick(ImageSource.camera), icon: const Icon(Icons.photo_camera_rounded, size: 18), label: const Text('Take one')),
            ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    // A Listener, so it never competes with taps, scrolling or the other gesture on the pass.
    return Listener(
      onPointerDown: (e) {
        _start = _last = e.position;
        _at = DateTime.now();
      },
      onPointerMove: (e) => _last = e.position,
      onPointerCancel: (_) => _start = null,
      onPointerUp: (_) {
        final start = _start, end = _last;
        _start = null;
        if (start == null || end == null) return;
        final d = end - start;
        final quick = DateTime.now().difference(_at) < const Duration(milliseconds: 600);
        if (quick && d.dx.abs() > 90 && d.dy.abs() < d.dx.abs() * 0.4) flip();
      },
      child: AnimatedBuilder(
        animation: _turn,
        builder: (context, _) {
          final t = Curves.easeInOutCubic.transform(_turn.value);
          final back = t > 0.5;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0011)
              ..rotateY(math.pi * (back ? t - 1 : t)),
            child: Stack(children: [
              // the front keeps giving the card its size, even while the back shows
              Visibility(visible: !back, maintainSize: true, maintainAnimation: true, maintainState: true, child: widget.front),
              if (back) Positioned.fill(child: _back(p)),
            ]),
          );
        },
      ),
    );
  }
}
