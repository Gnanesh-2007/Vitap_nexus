import 'dart:io';

import 'package:flutter/material.dart';

import '../services/widget_character.dart';
import '../utils/today_logic.dart';

/// The user's own picture (the same one as on the widgets), shown inside the app as a round
/// sticker. Without one, nothing is drawn: the app ships no characters of its own.
class CharacterBadge extends StatefulWidget {
  final DayMood mood;
  final double size;
  const CharacterBadge({super.key, this.mood = DayMood.free, this.size = 96});

  @override
  State<CharacterBadge> createState() => _CharacterBadgeState();
}

class _CharacterBadgeState extends State<CharacterBadge> {
  File? _custom;
  int _stamp = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      if (await WidgetCharacter.mode() != WidgetCharacter.custom) return;
      final f = await WidgetCharacter.customFile();
      if (!mounted || !f.existsSync()) return;
      setState(() {
        _custom = f;
        _stamp = f.lastModifiedSync().millisecondsSinceEpoch;
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final picture = _custom;
    if (picture == null) return SizedBox(width: s, height: s);
    return Container(
      width: s,
      height: s,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: s * 0.04),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: s * 0.15, offset: Offset(0, s * 0.06))],
      ),
      child: ClipOval(child: Image.file(picture, fit: BoxFit.cover, key: ValueKey(_stamp))),
    );
  }
}
