/// A pretend server that lives in memory. It enforces the same rules the real one must, so the
/// rules can be tested now, and it lets several "phones" talk to each other in tests.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'social_backend.dart';

class FakeSocialServer {
  final Map<String, SocialProfile> _users = {};
  final Map<String, String> _recovery = {}; // username -> recovery fingerprint
  final Set<(String, String)> _requests = {}; // (from, to)
  final Set<(String, String)> _friends = {}; // stored both ways
  final Set<(String, String)> _blocks = {}; // (blocker, blocked)
  final List<(String, String, String)> _reports = []; // (by, about, reason)
  final List<ChatMessage> _messages = [];
  final Map<(String, String), SharedBlob> _shares = {}; // (owner, viewer) -> sealed hours
  final Map<String, String> _pushTokens = {}; // username -> push address
  final Map<(String, String), (int, int)> _reads = {}; // (reader, peer) -> (last read, shared with peer)
  final Map<String, StreamController<(String, String)>> _rooms = {}; // live rooms: (who, what)
  final Map<String, (String, Uint8List, DateTime)> _media = {}; // path -> (owner, sealed bytes, uploaded)
  final Set<String> _silent = {}; // ids of control messages (reactions)

  /// The biggest photo the server accepts (the real one enforces the same).
  static const maxMediaBytes = 3 * 1024 * 1024;

  /// What is stored, so a test can check that none of it is readable.
  Iterable<Uint8List> get storedMedia => _media.values.map((e) => e.$2);

  /// What the pretend server would have sent as alerts: (to, from). Tests read this.
  final List<(String, String)> pushed = [];
  final Map<String, List<DateTime>> _requestLog = {};
  final _changes = StreamController<void>.broadcast();
  int _nextId = 1;

  /// How many requests one person may send per hour.
  static const requestsPerHour = 20;

  /// Reports are visible so a test (and later an admin) can read them.
  List<(String, String, String)> get reports => List.unmodifiable(_reports);

  FakeSocialClient client() => FakeSocialClient(this);

  /// Makes two existing users friends straight away (used to set up the demo).
  void makeFriends(String a, String b) {
    _friends..add((a, b))..add((b, a));
    _changes.add(null);
  }

  bool _blockedEitherWay(String a, String b) => _blocks.contains((a, b)) || _blocks.contains((b, a));
}

class _FakeTypingLine extends TypingLine {
  final String _me;
  final StreamController<(String, String)> _bus;
  _FakeTypingLine(this._me, this._bus);

  @override
  Stream<String> get events => _bus.stream.where((e) => e.$1 != _me).map((e) => e.$2);

  @override
  void send(String kind) => _bus.add((_me, kind));

  @override
  Future<void> close() async {}
}

class FakeSocialClient implements SocialBackend {
  final FakeSocialServer _s;
  String? _me;
  DateTime Function() now = DateTime.now;

  /// Called after an account is created (the demo uses it to bring its pretend friends in).
  Future<void> Function(SocialProfile me)? onCreated;

  FakeSocialClient(this._s);

  String get _self {
    final me = _me;
    if (me == null) throw const SocialException('Turn on social mode and create an account first.');
    return me;
  }

  @override
  Future<SocialProfile?> currentProfile() async => _me == null ? null : _s._users[_me];

  @override
  Future<SocialProfile> createAccount({required String username, required String publicKey, String recoveryHash = ''}) async {
    final problem = UsernameRules.problem(username);
    if (problem != null) throw SocialException(problem);
    final u = UsernameRules.normalise(username);
    if (_s._users.containsKey(u)) throw const SocialException('That username is taken.');
    final p = SocialProfile(u, publicKey);
    _s._users[u] = p;
    _s._recovery[u] = recoveryHash;
    _me = u;
    await onCreated?.call(p);
    return p;
  }

  @override
  Future<SocialProfile> recoverAccount({required String username, required String recoverySecret}) async {
    const wrong = SocialException('Wrong username or recovery code.');
    if (_me != null) throw const SocialException('This phone already has an account.');
    final u = UsernameRules.normalise(username);
    final stored = _s._recovery[u];
    if (stored == null || stored.isEmpty || !RegExp(r'^[0-9a-f]{64}$').hasMatch(recoverySecret)) throw wrong;
    final bytes = [for (var i = 0; i < 64; i += 2) int.parse(recoverySecret.substring(i, i + 2), radix: 16)];
    final hash = (await Sha256().hash(bytes)).bytes.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    if (hash != stored) throw wrong;
    _me = u;
    return _s._users[u]!;
  }

  @override
  Future<void> deleteAccount() async {
    final me = _self;
    _s._users.remove(me);
    _s._recovery.remove(me);
    _s._requests.removeWhere((r) => r.$1 == me || r.$2 == me);
    _s._friends.removeWhere((r) => r.$1 == me || r.$2 == me);
    _s._blocks.removeWhere((r) => r.$1 == me || r.$2 == me);
    _s._messages.removeWhere((m) => m.from == me || m.to == me);
    _s._shares.removeWhere((k, _) => k.$1 == me || k.$2 == me);
    _s._pushTokens.remove(me);
    _s._reads.removeWhere((k, _) => k.$1 == me || k.$2 == me);
    _s._media.removeWhere((_, v) => v.$1 == me);
    _s._changes.add(null);
    _me = null;
  }

  @override
  Future<SocialProfile?> findExact(String username) async {
    _self;
    final u = UsernameRules.normalise(username);
    if (u == _me) return null;
    // someone who blocked you looks exactly like someone who does not exist
    if (_s._blocks.contains((u, _me!))) return null;
    return _s._users[u];
  }

  @override
  Future<RelationState> relationTo(String username) async {
    final me = _self;
    final u = UsernameRules.normalise(username);
    if (_s._blocks.contains((me, u))) return RelationState.blockedByMe;
    if (_s._friends.contains((me, u))) return RelationState.friends;
    if (_s._requests.contains((me, u))) return RelationState.requestSent;
    if (_s._requests.contains((u, me))) return RelationState.requestReceived;
    return RelationState.none;
  }

  @override
  Future<void> sendRequest(String toUsername) async {
    final me = _self;
    final to = UsernameRules.normalise(toUsername);
    if (to == me) throw const SocialException('You cannot add yourself.');
    if (!_s._users.containsKey(to) || _s._blocks.contains((to, me))) throw const SocialException('No one with that username.');
    if (_s._blocks.contains((me, to))) throw const SocialException('Unblock this person first.');
    if (_s._friends.contains((me, to))) throw const SocialException('You are already friends.');
    if (_s._requests.contains((me, to))) throw const SocialException('Request already sent.');
    // they already asked you: sending one back just accepts
    if (_s._requests.contains((to, me))) return respond(to, accept: true);

    final t = now();
    final log = (_s._requestLog[me] ??= [])..removeWhere((x) => t.difference(x) > const Duration(hours: 1));
    if (log.length >= FakeSocialServer.requestsPerHour) throw const SocialException('Too many requests. Try again later.');
    log.add(t);
    _s._requests.add((me, to));
    _s._changes.add(null);
  }

  @override
  Future<List<FriendRequest>> incomingRequests() async {
    final me = _self;
    return [for (final r in _s._requests) if (r.$2 == me) FriendRequest(r.$1, me, now())];
  }

  @override
  Future<void> respond(String fromUsername, {required bool accept}) async {
    final me = _self;
    final from = UsernameRules.normalise(fromUsername);
    if (!_s._requests.remove((from, me))) throw const SocialException('That request is no longer there.');
    if (accept && !_s._blocks.contains((me, from)) && !_s._blocks.contains((from, me))) {
      _s._friends..add((me, from))..add((from, me));
    }
    _s._changes.add(null);
  }

  @override
  Future<List<SocialProfile>> friends() async {
    final me = _self;
    return [for (final f in _s._friends) if (f.$1 == me && _s._users.containsKey(f.$2)) _s._users[f.$2]!];
  }

  @override
  Future<void> removeFriend(String username) async {
    final me = _self;
    final u = UsernameRules.normalise(username);
    _s._friends..remove((me, u))..remove((u, me));
    _s._shares..remove((me, u))..remove((u, me));
    _s._changes.add(null);
  }

  @override
  Future<void> block(String username) async {
    final me = _self;
    final u = UsernameRules.normalise(username);
    if (u == me) throw const SocialException('You cannot block yourself.');
    _s._blocks.add((me, u));
    _s._friends..remove((me, u))..remove((u, me));
    _s._shares..remove((me, u))..remove((u, me));
    _s._requests..remove((me, u))..remove((u, me));
    _s._changes.add(null);
  }

  @override
  Future<void> unblock(String username) async {
    _s._blocks.remove((_self, UsernameRules.normalise(username)));
    _s._changes.add(null);
  }

  @override
  Future<void> report(String username, String reason) async {
    final text = reason.trim();
    if (text.isEmpty) throw const SocialException('Say what happened.');
    _s._reports.add((_self, UsernameRules.normalise(username), text.length > 500 ? text.substring(0, 500) : text));
  }

  @override
  Future<void> send(String toUsername, String sealed, {bool silent = false}) async {
    final me = _self;
    final to = UsernameRules.normalise(toUsername);
    if (!_s._friends.contains((me, to)) || _s._blockedEitherWay(me, to)) {
      throw const SocialException('You can only message your friends.');
    }
    if (sealed.isEmpty || sealed.length > 8000) throw const SocialException('That message cannot be sent.');
    final id = '${_s._nextId++}';
    _s._messages.add(ChatMessage(id, me, to, sealed, now()));
    if (silent) _s._silent.add(id);
    if (!silent && _s._pushTokens.containsKey(to)) _s.pushed.add((to, me));
    _s._changes.add(null);
  }

  @override
  Future<void> deleteMessage(String id) async {
    final me = _self;
    _s._messages.removeWhere((m) => m.id == id && m.from == me);
    _s._silent.remove(id);
    _s._changes.add(null);
  }

  @override
  Future<void> deleteMedia(String path) async {
    final me = _self;
    final e = _s._media[path];
    if (e != null && e.$1 == me) _s._media.remove(path);
  }

  @override
  Future<List<MediaInfo>> myMedia() async {
    final me = _self;
    return [for (final e in _s._media.entries) if (e.value.$1 == me) MediaInfo(e.key, e.value.$3)];
  }

  @override
  Future<void> markRead(String username, int upToId, {required bool share}) async {
    final me = _self;
    final other = UsernameRules.normalise(username);
    if (!_s._friends.contains((me, other)) || _s._blockedEitherWay(me, other)) return;
    // never beyond what they actually sent
    var newest = 0;
    for (final m in _s._messages) {
      final n = int.tryParse(m.id) ?? 0;
      if (m.from == other && m.to == me && n > newest) newest = n;
    }
    final v = upToId < newest ? upToId : newest;
    final old = _s._reads[(me, other)] ?? (0, 0);
    _s._reads[(me, other)] = (v > old.$1 ? v : old.$1, share && v > old.$2 ? v : old.$2);
  }

  @override
  Future<ReadState> readState(String username) async {
    final me = _self;
    final other = UsernameRules.normalise(username);
    return ReadState(_s._reads[(other, me)]?.$2 ?? 0, _s._reads[(me, other)]?.$1 ?? 0);
  }

  @override
  Future<Map<String, int>> unreadCounts() async {
    final me = _self;
    final out = <String, int>{};
    for (final m in _s._messages) {
      if (m.to != me || _s._silent.contains(m.id) || !_s._friends.contains((me, m.from))) continue;
      if ((int.tryParse(m.id) ?? 0) > (_s._reads[(me, m.from)]?.$1 ?? 0)) out[m.from] = (out[m.from] ?? 0) + 1;
    }
    return out;
  }

  @override
  Future<String> uploadMedia(Uint8List sealed) async {
    final me = _self;
    if (sealed.isEmpty || sealed.length > FakeSocialServer.maxMediaBytes) {
      throw const SocialException('That photo is too big to send.');
    }
    final path = '$me/${(_s._nextId++).toRadixString(16).padLeft(16, '0')}${sealed.length.toRadixString(16).padLeft(8, '0')}';
    _s._media[path] = (me, Uint8List.fromList(sealed), now());
    return path;
  }

  @override
  Future<Uint8List> downloadMedia(String path) async {
    final me = _self;
    final entry = _s._media[path];
    if (entry == null) throw const MediaGoneException();
    // only the owner and their friends may fetch it
    if (entry.$1 != me && (!_s._friends.contains((me, entry.$1)) || _s._blockedEitherWay(me, entry.$1))) {
      throw const SocialException('That photo is not available to you.');
    }
    return entry.$2;
  }

  @override
  Future<TypingLine> openTypingLine(String room) async {
    final me = _self;
    final bus = _s._rooms.putIfAbsent(room, () => StreamController<(String, String)>.broadcast());
    return _FakeTypingLine(me, bus);
  }

  @override
  Future<void> setPushToken(String token) async {
    if (token.length < 20 || token.length > 4096) throw const SocialException('That alert address is not valid.');
    _s._pushTokens[_self] = token;
  }

  @override
  Future<void> clearPushToken() async {
    _s._pushTokens.remove(_self);
  }

  @override
  Future<void> shareSchedule(String toUsername, String sealed) async {
    final me = _self;
    final to = UsernameRules.normalise(toUsername);
    if (!_s._friends.contains((me, to)) || _s._blockedEitherWay(me, to)) {
      throw const SocialException('You can only share with your friends.');
    }
    if (sealed.isEmpty || sealed.length > 20000) throw const SocialException('That cannot be shared.');
    _s._shares[(me, to)] = SharedBlob(sealed, now());
  }

  @override
  Future<void> stopSharing(String toUsername) async {
    _s._shares.remove((_self, UsernameRules.normalise(toUsername)));
  }

  @override
  Future<SharedBlob?> friendSchedule(String fromUsername) async {
    final me = _self;
    final from = UsernameRules.normalise(fromUsername);
    if (!_s._friends.contains((me, from)) || _s._blockedEitherWay(me, from)) return null;
    return _s._shares[(from, me)];
  }

  @override
  Stream<List<ChatMessage>> conversation(String username) {
    final me = _self;
    final other = UsernameRules.normalise(username);
    List<ChatMessage> snapshot() => [
          for (final m in _s._messages)
            if ((m.from == me && m.to == other) || (m.from == other && m.to == me)) m,
        ];
    late final StreamController<List<ChatMessage>> controller;
    StreamSubscription<void>? changes;
    controller = StreamController<List<ChatMessage>>(
      onListen: () {
        controller.add(snapshot());
        changes = _s._changes.stream.listen((_) => controller.add(snapshot()));
      },
      onCancel: () => changes?.cancel(),
    );
    return controller.stream;
  }
}
