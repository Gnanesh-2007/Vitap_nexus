/// What goes inside a sealed message. A plain message is just its text, exactly as before. A
/// reply or a reaction is a small envelope. Because the envelope is sealed with the message, the
/// server cannot tell a reply or a reaction from any other message, nor which message was reacted to.
library;

import 'dart:convert';

/// The reactions offered in the long-press menu.
const kReactions = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

class ChatPayload {
  /// The words of a message (null for a reaction).
  final String? text;

  /// For a reply: the number of the message being answered, and a short copy of its words.
  final String? replyTo;
  final String? quote;

  /// For a reaction: the message reacted to and the emoji ('' takes the reaction back).
  final String? reactTo;
  final String? emoji;

  /// For a photo: where the sealed picture is kept. [text] is its caption (may be empty).
  final String? imagePath;

  const ChatPayload.message(String this.text, {this.replyTo, this.quote})
      : reactTo = null,
        emoji = null,
        imagePath = null;
  const ChatPayload.reaction(String this.reactTo, String this.emoji)
      : text = null,
        replyTo = null,
        quote = null,
        imagePath = null;
  const ChatPayload.image(String this.imagePath, {String caption = '', this.replyTo, this.quote})
      : text = caption,
        reactTo = null,
        emoji = null;

  bool get isReaction => reactTo != null;
  bool get isImage => imagePath != null;

  /// A photo path is `owner/random`: letters, digits, dashes and underscores only, so a
  /// message can never point anywhere unexpected.
  static final _pathOk = RegExp(r'^[A-Za-z0-9_-]{1,64}/[A-Za-z0-9_-]{8,64}$');
  static bool validPath(String p) => _pathOk.hasMatch(p);

  static const _mark = '\u0001';
  static const maxQuote = 80;

  /// A short, single-line copy of [text] for quoting.
  static String snippet(String text) {
    final one = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return one.length <= maxQuote ? one : '${one.substring(0, maxQuote - 1).trimRight()}…';
  }

  String encode() {
    if (isReaction) return _mark + jsonEncode({'k': 'r', 'to': reactTo, 'e': emoji});
    if (isImage) return _mark + jsonEncode({'k': 'i', 'p': imagePath, 'c': text ?? '', if (replyTo != null) 're': replyTo, if (quote != null) 'q': quote});
    final clean = text!.replaceFirst(RegExp('^\u0001+'), '');
    if (replyTo == null) return clean;
    return _mark + jsonEncode({'t': clean, 're': replyTo, 'q': quote ?? ''});
  }

  /// Reads whatever came out of a sealed message. Anything unexpected is treated as plain words.
  static ChatPayload decode(String raw) {
    if (!raw.startsWith(_mark)) return ChatPayload.message(raw);
    try {
      final j = jsonDecode(raw.substring(1));
      if (j is Map) {
        if (j['k'] == 'r' && j['to'] is String && j['e'] is String) {
          final e = j['e'] as String;
          if (e.length <= 16) return ChatPayload.reaction(j['to'] as String, e);
        }
        if (j['k'] == 'i' && j['p'] is String && validPath(j['p'] as String)) {
          final q = j['q'];
          return ChatPayload.image(
            j['p'] as String,
            caption: j['c'] is String ? j['c'] as String : '',
            replyTo: j['re'] is String ? j['re'] as String : null,
            quote: q is String && q.isNotEmpty ? (q.length > 200 ? q.substring(0, 200) : q) : null,
          );
        }
        if (j['t'] is String) {
          final q = j['q'];
          return ChatPayload.message(
            j['t'] as String,
            replyTo: j['re'] is String ? j['re'] as String : null,
            quote: q is String && q.isNotEmpty ? (q.length > 200 ? q.substring(0, 200) : q) : null,
          );
        }
      }
    } catch (_) {}
    return ChatPayload.message(raw.substring(1));
  }
}
