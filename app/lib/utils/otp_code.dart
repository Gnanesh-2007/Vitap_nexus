/// The code VTOP emails when it asks to confirm a sign-in. It used to be six digits. Now it is
/// random: any mix of upper and lower case letters, digits, dashes and other symbols, of any
/// length. So nothing here judges it. Every character the person types or pastes is kept exactly
/// as written, and only the stray spaces or line break at either end (a copied code often carries
/// one) are trimmed. VTOP alone decides whether the code is right.
library;

/// What kind of character something is, so look-alikes can be told apart on screen.
enum OtpChar { digit, upper, lower, dash, symbol, space }

class OtpCode {
  OtpCode._();

  /// The longest a code may be. Far longer than any real code: it only stops a huge paste.
  static const maxLength = 64;

  /// Trims spaces and line breaks at the two ends and cuts anything beyond [maxLength]. Nothing
  /// inside the code is changed.
  static String sanitize(String raw) {
    final s = raw.trim();
    return s.length > maxLength ? s.substring(0, maxLength) : s;
  }

  /// True when there is something to send.
  static bool isEnough(String raw) => sanitize(raw).isNotEmpty;

  /// What is sent to VTOP: exactly what is in the field, trimmed at the ends.
  static String forSubmit(String raw) => sanitize(raw);

  /// What a typed character is.
  static OtpChar kindOf(String ch) {
    if (ch == ' ') return OtpChar.space;
    if (ch == '-') return OtpChar.dash;
    if (RegExp(r'[0-9]').hasMatch(ch)) return OtpChar.digit;
    if (ch.toLowerCase() == ch && ch.toUpperCase() != ch) return OtpChar.lower;
    if (ch.toUpperCase() == ch && ch.toLowerCase() != ch) return OtpChar.upper;
    return OtpChar.symbol;
  }

  static final _trailingPunctuation = RegExp(r'[.,;:!?]+$');

  /// How sure the app is about a copied piece of text.
  ///  * a single word with no spaces is taken whole, because that is how a copied code arrives;
  ///  * a longer text (a whole email) yields the one word that mixes a letter with a digit or
  ///    symbol, so "ONE-TIME", "VITian" and a time like 19:21 are never taken;
  ///  * anything else gives null: the caller may still show the text, but must not send it.
  static String? extract(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    if (!RegExp(r'\s').hasMatch(trimmed)) return sanitize(trimmed);

    final words = <String>[];
    for (final raw in trimmed.split(RegExp(r'\s+'))) {
      final w = raw.replaceAll(_trailingPunctuation, '');
      // a letter, plus a digit or a symbol other than a dash
      if (w.length >= 4 && w.length <= maxLength && RegExp(r'[A-Za-z]').hasMatch(w) && RegExp(r'[^A-Za-z\-]').hasMatch(w)) {
        words.add(w);
      }
    }
    if (words.isEmpty) return null;
    // words with a digit are the likeliest (an email address or web link has symbols but no digit)
    final withDigit = [for (final w in words) if (RegExp(r'[0-9]').hasMatch(w)) w];
    final pool = withDigit.isNotEmpty ? withDigit : words;
    return pool.firstWhere((w) => w.contains('-'), orElse: () => pool.first);
  }
}
