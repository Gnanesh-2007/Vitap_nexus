/// Ties the pieces together for the screens: it owns the phone's key pair, makes the shared key
/// for each friend, and turns sealed messages into readable ones (and back).
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_payload.dart';
import 'e2e_crypto.dart';
import 'free_time.dart';
import 'key_pins.dart';
import 'activity_status.dart';
import 'social_backend.dart';

/// Where the private key is kept. On a phone this is the Android Keystore.
abstract class KeyVault {
  Future<IdentityKeys?> read();
  Future<void> write(IdentityKeys keys);
  Future<String?> readCode();
  Future<void> writeCode(String code);
  Future<void> clear();
}

class SecureKeyVault implements KeyVault {
  static const _pub = 'social_public_key';
  static const _priv = 'social_private_key';
  static const _code = 'social_recovery_code';
  final FlutterSecureStorage _s = const FlutterSecureStorage();

  @override
  Future<IdentityKeys?> read() async {
    final pub = await _s.read(key: _pub), priv = await _s.read(key: _priv);
    return (pub == null || priv == null) ? null : IdentityKeys(publicKey: pub, privateKey: priv);
  }

  @override
  Future<void> write(IdentityKeys k) async {
    await _s.write(key: _pub, value: k.publicKey);
    await _s.write(key: _priv, value: k.privateKey);
  }

  @override
  Future<String?> readCode() => _s.read(key: _code);

  @override
  Future<void> writeCode(String code) => _s.write(key: _code, value: code);

  @override
  Future<void> clear() async {
    await _s.delete(key: _pub);
    await _s.delete(key: _priv);
    await _s.delete(key: _code);
  }
}

class MemoryKeyVault implements KeyVault {
  IdentityKeys? _k;
  String? _c;
  @override
  Future<IdentityKeys?> read() async => _k;
  @override
  Future<void> write(IdentityKeys k) async => _k = k;
  @override
  Future<String?> readCode() async => _c;
  @override
  Future<void> writeCode(String code) async => _c = code;
  @override
  Future<void> clear() async {
    _k = null;
    _c = null;
  }
}

/// One message as the person sees it.
class PlainMessage {
  final String id;
  final bool mine;
  final String text;
  final DateTime at;

  /// False when the message could not be opened (damaged, or the friend's key changed).
  final bool readable;

  /// For a reply: the message answered and a short copy of its words.
  final String? replyTo;
  final String? quote;

  /// Reactions on this message: who reacted (username) -> emoji.
  final Map<String, String> reactions;

  /// True for a reaction signal: it is never drawn as a bubble, it only counts as received.
  final bool hidden;

  /// For a photo message: where the sealed picture is kept ([text] is its caption).
  final String? imagePath;

  const PlainMessage(
    this.id,
    this.mine,
    this.text,
    this.at, {
    this.readable = true,
    this.replyTo,
    this.quote,
    this.reactions = const {},
    this.hidden = false,
    this.imagePath,
  });

  /// A short line describing this message, for quoting it in a reply.
  String get preview => imagePath == null ? text : (text.isEmpty ? '📷 Photo' : '📷 $text');

  /// The message's number on the server (they only ever go up).
  int get number => int.tryParse(id) ?? 0;
}

class SocialSession {
  final SocialBackend backend;
  final KeyVault vault;
  SocialSession({required this.backend, required this.vault});

  final Map<String, SecretKey> _keys = {};

  Future<SocialProfile?> profile() => backend.currentProfile();

  /// Makes a recovery code on first use (the keys are derived from it and kept in the vault),
  /// then registers the username.
  Future<SocialProfile> createAccount(String username) async {
    final saved = await vault.readCode();
    var material = saved == null ? null : await E2ECrypto.fromRecoveryCode(saved);
    if (material == null) {
      material = (await E2ECrypto.fromRecoveryCode(E2ECrypto.newRecoveryCode()))!;
      await vault.write(material.keys);
      await vault.writeCode(material.code);
    }
    try {
      return await backend.createAccount(username: username, publicKey: material.keys.publicKey, recoveryHash: material.serverHash);
    } catch (_) {
      // the name was refused: do not keep keys for an account that does not exist
      if (await backend.currentProfile() == null) await vault.clear();
      rethrow;
    }
  }

  /// False when the account exists but this phone no longer holds its private key (for example
  /// after a reinstall). Chat cannot work until the key is restored.
  Future<bool> hasKeys() async => (await vault.read()) != null;

  /// Puts the private key back on this phone from the recovery code. Nothing is sent to the
  /// server: the code must simply match the account's public key.
  Future<void> restoreKeys(String code) async {
    final material = await E2ECrypto.fromRecoveryCode(code);
    if (material == null) throw const SocialException('That code does not look right. It has 24 letters and numbers.');
    final me = await backend.currentProfile();
    if (me == null) throw const SocialException('Could not reach the server. Try again.');
    if (me.publicKey != material.keys.publicKey) throw SocialException('That recovery code does not belong to @${me.username}.');
    await vault.write(material.keys);
    await vault.writeCode(material.code);
    _keys.clear();
  }

  /// The code that restores this account on a new phone. Null if this phone has no account.
  Future<String?> recoveryCode() => vault.readCode();

  /// Brings an existing account back onto this phone using its recovery code.
  Future<SocialProfile> recoverAccount(String username, String code) async {
    final material = await E2ECrypto.fromRecoveryCode(code);
    if (material == null) throw const SocialException('That code does not look right. It has 24 letters and numbers.');
    final profile = await backend.recoverAccount(username: username, recoverySecret: material.serverSecret);
    if (profile.publicKey != material.keys.publicKey) throw const SocialException('Wrong username or recovery code.');
    await vault.write(material.keys);
    await vault.writeCode(material.code);
    _keys.clear();
    return profile;
  }

  Future<void> deleteAccount() async {
    await backend.deleteAccount();
    await ShareList.clear();
    await KeyPins.clear();
    await vault.clear();
    _keys.clear();
    _photos.clear();
  }

  Future<SecretKey> _keyFor(SocialProfile friend) async {
    final cached = _keys['${friend.username}|${friend.publicKey}'];
    if (cached != null) return cached;
    final me = await backend.currentProfile();
    final mine = await vault.read();
    if (me == null) throw const SocialException('Could not confirm your account. Check your internet and try again.');
    if (mine == null) throw const SocialException('This phone lost your private key. Open Social and restore it with your recovery code.');
    final key = await E2ECrypto.sharedKey(
      myPrivateKey: mine.privateKey,
      myPublicKey: mine.publicKey,
      theirPublicKey: friend.publicKey,
      myUsername: me.username,
      theirUsername: friend.username,
    );
    return _keys['${friend.username}|${friend.publicKey}'] = key;
  }

  /// Sends [text]. Pass [replyTo] to answer a particular message.
  Future<void> sendText(SocialProfile friend, String text, {PlainMessage? replyTo}) async {
    final clean = text.trim();
    if (clean.isEmpty) return;
    await _assertTrusted(friend);
    final payload = replyTo == null || replyTo.hidden
        ? ChatPayload.message(clean)
        : ChatPayload.message(clean, replyTo: replyTo.id, quote: ChatPayload.snippet(replyTo.preview));
    await backend.send(friend.username, await E2ECrypto.encrypt(await _keyFor(friend), payload.encode()));
  }

  /// The biggest photo (after shrinking) the app will send.
  static const maxPhotoBytes = 2500 * 1024;

  /// Sends a photo. [jpeg] should already be shrunk (see PhotoPrep). It is sealed on this phone, so
  /// the server only ever stores unreadable bytes; the message that points to it is sealed too.
  Future<void> sendImage(SocialProfile friend, Uint8List jpeg, {String caption = '', PlainMessage? replyTo}) async {
    if (jpeg.isEmpty) return;
    if (jpeg.length > maxPhotoBytes) throw const SocialException('That photo is too big to send.');
    await _assertTrusted(friend);
    final key = await _keyFor(friend);
    final path = await backend.uploadMedia(await E2ECrypto.encryptBytes(key, jpeg));
    final payload = ChatPayload.image(
      path,
      caption: caption.trim(),
      replyTo: replyTo == null || replyTo.hidden ? null : replyTo.id,
      quote: replyTo == null || replyTo.hidden ? null : ChatPayload.snippet(replyTo.preview),
    );
    await backend.send(friend.username, await E2ECrypto.encrypt(key, payload.encode()));
  }

  /// Photos are kept on the server for this long, then removed to keep the free storage from filling.
  static const photoLifetime = Duration(days: 30);

  /// Removes my photos older than [photoLifetime]. Returns how many were removed. Friends who open
  /// the chat later see "expired" in place of the picture.
  Future<int> purgeOldPhotos({DateTime? now}) async {
    final cutoff = (now ?? DateTime.now()).subtract(photoLifetime);
    var removed = 0;
    for (final m in await backend.myMedia()) {
      if (m.at.isBefore(cutoff)) {
        try {
          await backend.deleteMedia(m.path);
          _photos.remove(m.path);
          removed++;
        } catch (_) {
          // try again next time
        }
      }
    }
    return removed;
  }

  /// Runs [purgeOldPhotos] at most once a day.
  Future<void> purgeOldPhotosDaily() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getInt('social_media_purged_at') ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - last < const Duration(hours: 24).inMilliseconds) return;
      await purgeOldPhotos();
      await prefs.setInt('social_media_purged_at', now);
    } catch (_) {
      // not important enough to bother anyone with
    }
  }

  final Map<String, Uint8List> _photos = {};

  /// Downloads and opens a photo. Null if it is gone or cannot be opened with this friend's key.
  Future<Uint8List?> loadImage(SocialProfile friend, PlainMessage message) async {
    final path = message.imagePath;
    if (path == null) return null;
    final cached = _photos[path];
    if (cached != null) return cached;
    final sealed = await backend.downloadMedia(path);
    final clear = await E2ECrypto.decryptBytes(await _keyFor(friend), sealed);
    if (clear == null) return null;
    if (_photos.length >= 40) _photos.remove(_photos.keys.first); // keeps memory modest
    return _photos[path] = clear;
  }

  /// Reacts to [message] with [emoji]. Reacting with the same emoji again takes it back.
  Future<void> react(SocialProfile friend, PlainMessage message, String emoji) async {
    final me = (await backend.currentProfile())?.username;
    final already = me != null && message.reactions[me] == emoji;
    final payload = ChatPayload.reaction(message.id, already ? '' : emoji);
    await _assertTrusted(friend);
    // silent: a reaction must not count as an unread message or wake the other phone
    await backend.send(friend.username, await E2ECrypto.encrypt(await _keyFor(friend), payload.encode()), silent: true);
  }

  // ----- Key changes -------------------------------------------------------------------------

  /// True when [friend]'s security key is not the one first seen. They may have remade their
  /// account, or someone may be pretending to be them: the person should compare safety numbers.
  Future<bool> keyChanged(SocialProfile friend) async {
    return (await KeyPins.check(friend.username, friend.publicKey)) == PinState.changed;
  }

  /// The person has checked and chooses to trust the friend's new key.
  Future<void> trustKey(SocialProfile friend) => KeyPins.trust(friend.username, friend.publicKey);

  Future<void> _assertTrusted(SocialProfile friend) async {
    if (await keyChanged(friend)) {
      throw SocialException("@${friend.username}'s security code has changed. Open the chat and check it before sending.");
    }
  }

  // ----- Deleting -----------------------------------------------------------------------------

  /// Removes a message I sent, for both of us (and its photo from the server).
  Future<void> deleteForEveryone(PlainMessage message) async {
    if (!message.mine) throw const SocialException('You can only delete your own messages for everyone.');
    final path = message.imagePath;
    if (path != null) {
      try {
        await backend.deleteMedia(path);
      } catch (_) {
        // the message is removed even if the file was already gone
      }
      _photos.remove(path);
    }
    await backend.deleteMessage(message.id);
  }


  /// The conversation, already decrypted, oldest first.
  Stream<List<PlainMessage>> chat(SocialProfile friend) async* {
    final key = await _keyFor(friend);
    await for (final batch in backend.conversation(friend.username)) {
      // open everything first, then lay the reactions (which come later) onto their messages
      final opened = <(ChatMessage, String?)>[];
      for (final m in batch) {
        opened.add((m, await E2ECrypto.decrypt(key, m.sealed)));
      }
      final reactions = <String, Map<String, String>>{}; // message id -> who -> emoji
      for (final (m, text) in opened) {
        if (text == null) continue;
        final p = ChatPayload.decode(text);
        if (!p.isReaction) continue;
        final byWho = reactions.putIfAbsent(p.reactTo!, () => {});
        if (p.emoji!.isEmpty) {
          byWho.remove(m.from);
        } else {
          byWho[m.from] = p.emoji!;
        }
      }
      final out = <PlainMessage>[];
      for (final (m, text) in opened) {
        final mine = m.from != friend.username;
        if (text == null) {
          out.add(PlainMessage(m.id, mine, 'This message could not be opened.', m.at, readable: false));
          continue;
        }
        final p = ChatPayload.decode(text);
        if (p.isReaction) {
          out.add(PlainMessage(m.id, mine, '', m.at, hidden: true));
        } else if (p.isImage) {
          out.add(PlainMessage(m.id, mine, p.text ?? '', m.at, replyTo: p.replyTo, quote: p.quote, reactions: Map.unmodifiable(reactions[m.id] ?? const {}), imagePath: p.imagePath));
        } else {
          out.add(PlainMessage(m.id, mine, p.text!, m.at, replyTo: p.replyTo, quote: p.quote, reactions: Map.unmodifiable(reactions[m.id] ?? const {})));
        }
      }
      yield out;
    }
  }

  // ----- Free time ---------------------------------------------------------

  /// Which friends I am sharing my class hours with.
  Future<Set<String>> sharingWith() => ShareList.read();

  Future<void> _push(SocialProfile friend, BusyWeek week) async =>
      backend.shareSchedule(friend.username, await E2ECrypto.encrypt(await _keyFor(friend), week.toJson()));

  /// Starts sharing my class hours with [friend] (sealed so only their phone can read them).
  Future<void> startSharing(SocialProfile friend, BusyWeek week) async {
    await _push(friend, week);
    await ShareList.add(friend.username);
  }

  Future<void> stopSharing(SocialProfile friend) async {
    await backend.stopSharing(friend.username);
    await ShareList.remove(friend.username);
  }

  /// Sends the latest hours to every friend I am sharing with (the timetable can change).
  Future<void> refreshShares(Iterable<SocialProfile> friends, BusyWeek week) async {
    if (week.isEmpty) return;
    final on = await ShareList.read();
    for (final f in friends) {
      if (!on.contains(f.username)) continue;
      try {
        await _push(f, week);
      } catch (_) {
        // not fatal: the next refresh tries again
      }
    }
  }

  /// A friend's shared hours, opened. Null when they share nothing (or it cannot be opened).
  Future<FriendSchedule?> friendSchedule(SocialProfile friend) async {
    final blob = await backend.friendSchedule(friend.username);
    if (blob == null) return null;
    final text = await E2ECrypto.decrypt(await _keyFor(friend), blob.sealed);
    final week = text == null ? null : BusyWeek.fromJson(text);
    return week == null ? null : FriendSchedule(week, blob.updatedAt);
  }

  // ----- Read ticks and unread counts --------------------------------------

  /// Tells the server I have read [friend]'s messages up to [upToId]. Whether my friend gets to
  /// see that (the double tick) follows my "read receipts" setting.
  Future<void> markSeen(SocialProfile friend, int upToId) async =>
      backend.markRead(friend.username, upToId, share: await ActivityStatus.enabled());

  Future<ReadState> readState(SocialProfile friend) => backend.readState(friend.username);

  /// Unread messages per friend.
  Future<Map<String, int>> unread() => backend.unreadCounts();

  // ----- Typing ----------------------------------------------------------------

  /// Opens the live "typing..." line with [friend].
  Future<TypingLine> openTyping(SocialProfile friend) async =>
      backend.openTypingLine(await E2ECrypto.roomId(await _keyFor(friend)));

  /// The code both friends compare in person to be sure nobody is in the middle.
  Future<String> safetyNumberWith(SocialProfile friend) async {
    final mine = await vault.read();
    if (mine == null) throw const SocialException('Your social account is not set up on this phone.');
    return E2ECrypto.safetyNumber(mine.publicKey, friend.publicKey);
  }
}
