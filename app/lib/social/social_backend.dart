/// What the social side needs from a server. The app talks to this interface only, so the real
/// hosted database and the in-memory test server are interchangeable.
library;

import 'dart:typed_data';

/// Usernames: 3 to 20 characters, lowercase letters, digits and underscores, starting with a letter.
/// They are never the registration number or the real name.
class UsernameRules {
  static final _ok = RegExp(r'^[a-z][a-z0-9_]{2,19}$');
  static const _reserved = {'admin', 'support', 'nexus', 'vitap', 'vtop', 'moderator', 'system'};

  /// Lowercases and trims what the person typed.
  static String normalise(String raw) => raw.trim().toLowerCase();

  /// Null when fine, otherwise a short reason to show.
  static String? problem(String raw) {
    final u = normalise(raw);
    if (u.length < 3) return 'Use at least 3 characters.';
    if (u.length > 20) return 'Use at most 20 characters.';
    if (!RegExp(r'^[a-z]').hasMatch(u)) return 'Start with a letter.';
    if (!_ok.hasMatch(u)) return 'Use only letters, numbers and underscores.';
    if (_reserved.contains(u)) return 'That name is reserved.';
    // a registration number such as 24bce0001 must not be used as a username
    if (RegExp(r'^\d{2}[a-z]{3}\d{4}$').hasMatch(u)) return 'Pick a name that is not your registration number.';
    return null;
  }
}

class SocialProfile {
  final String username;
  final String publicKey;
  const SocialProfile(this.username, this.publicKey);
}

enum RelationState { none, requestSent, requestReceived, friends, blockedByMe }

class FriendRequest {
  final String from;
  final String to;
  final DateTime at;
  const FriendRequest(this.from, this.to, this.at);
}

class ChatMessage {
  final String id;
  final String from;
  final String to;

  /// Sealed with end-to-end encryption: the server never holds the readable text.
  final String sealed;
  final DateTime at;
  const ChatMessage(this.id, this.from, this.to, this.sealed, this.at);
}

/// A live, nothing-is-stored line between two friends, used for "typing..." and for the double
/// tick to appear the moment a message is read.
abstract class TypingLine {
  /// What the other person signalled: 't' (typing) or 'r' (read).
  Stream<String> get events;

  /// Sends one signal ('t' or 'r') to the other person.
  void send(String kind);

  /// Fires each time the other person is typing.
  Stream<void> get others => events.where((k) => k == 't');

  /// Fires when the other person has just read my messages.
  Stream<void> get reads => events.where((k) => k == 'r');

  /// Tells the other person I am typing right now.
  void typed() => send('t');

  /// Tells the other person I just read their messages.
  void signalRead() => send('r');

  Future<void> close();
}

/// How far each of you has read in a conversation (message numbers, 0 = nothing yet).
class ReadState {
  /// The newest of MY messages my friend has seen. They only share this if their read receipts are on.
  final int theirRead;

  /// The newest of THEIR messages I have read.
  final int myRead;
  const ReadState(this.theirRead, this.myRead);
  static const none = ReadState(0, 0);
}

/// A friend's shared hours, still sealed.
class SharedBlob {
  final String sealed;
  final DateTime updatedAt;
  const SharedBlob(this.sealed, this.updatedAt);
}

/// A photo I uploaded, and when.
class MediaInfo {
  final String path;
  final DateTime at;
  const MediaInfo(this.path, this.at);
}

/// A rule of the service was broken. [message] is safe to show the person.
class SocialException implements Exception {
  final String message;
  const SocialException(this.message);
  @override
  String toString() => message;
}

/// The photo is gone (expired or deleted), as opposed to a connection problem.
class MediaGoneException extends SocialException {
  const MediaGoneException() : super('That photo has expired or was removed.');
}

abstract class SocialBackend {
  /// The signed-in profile, or null when there is no social account on this phone.
  Future<SocialProfile?> currentProfile();

  /// Creates the account: [username] and the public half of the phone's key pair.
  /// [recoveryHash] is a fingerprint the server keeps so the owner can later reclaim the account.
  Future<SocialProfile> createAccount({required String username, required String publicKey, String recoveryHash = ''});

  /// Reclaims an existing account on a new phone using the secret derived from the recovery code.
  Future<SocialProfile> recoverAccount({required String username, required String recoverySecret});

  /// Deletes the account and everything that belongs to it.
  Future<void> deleteAccount();

  /// Finds one person by their exact username. Null when there is nobody, or when that person
  /// has blocked you (it looks the same as "no such user").
  Future<SocialProfile?> findExact(String username);

  Future<RelationState> relationTo(String username);

  /// Sends a friend request. A request from someone who has been blocked, to yourself, or a
  /// repeat is refused.
  Future<void> sendRequest(String toUsername);

  Future<List<FriendRequest>> incomingRequests();

  Future<void> respond(String fromUsername, {required bool accept});

  Future<List<SocialProfile>> friends();

  Future<void> removeFriend(String username);

  Future<void> block(String username);
  Future<void> unblock(String username);
  Future<void> report(String username, String reason);

  /// Only accepted friends can message each other.
  /// [silent] marks a control signal (a reaction): it never counts as unread or sends an alert.
  Future<void> send(String toUsername, String sealed, {bool silent = false});

  /// Deletes a message I sent, for everyone. Only the sender can.
  Future<void> deleteMessage(String id);

  /// Deletes a sealed photo I uploaded.
  Future<void> deleteMedia(String path);

  /// The photos I have uploaded (used to clear out old ones).
  Future<List<MediaInfo>> myMedia();

  /// Keeps a sealed copy of my class hours for [toUsername] to read (replaces the previous one).
  /// Only friends.
  Future<void> shareSchedule(String toUsername, String sealed);

  /// Stops sharing with [toUsername] and deletes the copy.
  Future<void> stopSharing(String toUsername);

  /// What [fromUsername] is sharing with me. Null when nothing is shared (or we are not friends).
  Future<SharedBlob?> friendSchedule(String fromUsername);

  /// Lets the server wake this phone when a message arrives. [token] is the phone's push address;
  /// the alert carries the sender's name only, never the message.
  Future<void> setPushToken(String token);

  /// Stops message alerts for this account.
  Future<void> clearPushToken();

  /// Records that I have read [username]'s messages up to [upToId]. The server always uses this
  /// for my unread counts; the friend only gets to see it (the double tick) when [share] is true.
  Future<void> markRead(String username, int upToId, {required bool share});

  Future<ReadState> readState(String username);

  /// How many unread messages each friend has sent me (friends with none are left out).
  Future<Map<String, int>> unreadCounts();

  /// Stores an already-sealed file (a photo) and returns where it is. Only friends can fetch it.
  Future<String> uploadMedia(Uint8List sealed);

  /// Fetches a sealed file by the place [uploadMedia] returned.
  Future<Uint8List> downloadMedia(String path);

  /// Opens the live typing line for a pair of friends. [room] is a secret name only the two of
  /// them can work out.
  Future<TypingLine> openTypingLine(String room);

  /// The conversation with [username], oldest first, then new messages as they arrive.
  Stream<List<ChatMessage>> conversation(String username);
}
