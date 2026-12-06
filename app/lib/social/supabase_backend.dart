/// The real friends server (Supabase). It is only ever touched after the person turns on
/// Friends mode and creates a social account; nothing here runs otherwise.
library;

import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'social_backend.dart';
import 'social_config.dart';

/// "Typing..." travels over Supabase's live broadcast channel: nothing is stored, and the
/// channel name is a secret only the two friends can compute.
class _SupabaseTypingLine extends TypingLine {
  final SupabaseClient _client;
  final RealtimeChannel _channel;
  final StreamController<String> _incoming = StreamController<String>.broadcast();
  _SupabaseTypingLine(this._client, this._channel);

  @override
  Stream<String> get events => _incoming.stream;

  @override
  void send(String kind) {
    // the kind is the event name, so nothing depends on how the payload arrives
    _channel.sendBroadcastMessage(event: kind, payload: {'x': 1}).catchError((_) => ChannelResponse.error);
  }

  @override
  Future<void> close() async {
    await _incoming.close();
    try {
      await _client.removeChannel(_channel);
    } catch (_) {}
  }
}

class SupabaseBackend implements SocialBackend {
  static Future<SupabaseClient>? _client;

  static Future<SupabaseClient> _connect() => _client ??= () async {
        await Supabase.initialize(url: SocialConfig.url, publishableKey: SocialConfig.publishableKey);
        return Supabase.instance.client;
      }();

  Future<T> _guard<T>(Future<T> Function(SupabaseClient c) run) async {
    try {
      return await run(await _connect());
    } on PostgrestException catch (e) {
      throw SocialException(_clean(e.message, e.code));
    } on AuthException catch (e) {
      throw SocialException(e.message);
    } on StorageException catch (e) {
      final gone = e.statusCode == '404' || e.message.toLowerCase().contains('not found');
      if (gone) throw const MediaGoneException();
      throw SocialException(e.statusCode == '413' ? 'That photo is too big to send.' : 'Could not send or load the photo. Try again.');
    } on SocialException {
      rethrow;
    } catch (_) {
      throw const SocialException('Could not reach the server. Check your internet and try again.');
    }
  }

  static String _clean(String m, [String? code]) {
    // a function the app expects is not on the server: its setup is behind the app
    if (code == 'PGRST202' || m.contains('Could not find the function')) {
      return 'The server needs an update before this works. Ask the app owner to run the latest setup.';
    }
    if (m.contains('permission denied') || m.contains('schema cache')) return 'Something went wrong on the server. Try again later.';
    return m;
  }

  Future<List<Map<String, dynamic>>> _rows(SupabaseClient c, String fn, [Map<String, dynamic>? args]) async {
    final r = await c.rpc(fn, params: args);
    return (r as List).cast<Map<String, dynamic>>();
  }

  @override
  Future<SocialProfile?> currentProfile() async {
    try {
      final c = await _connect();
      if (c.auth.currentSession == null) return null;
      final rows = await _rows(c, 'my_profile');
      if (rows.isEmpty) return null;
      return SocialProfile(rows.first['username'] as String, rows.first['public_key'] as String);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<SocialProfile> createAccount({required String username, required String publicKey, String recoveryHash = ''}) => _guard((c) async {
        // an anonymous sign-in: no email or phone number is ever asked for
        if (c.auth.currentSession == null) await c.auth.signInAnonymously();
        final rows = await _rows(c, 'create_profile', {'p_username': username, 'p_public_key': publicKey, 'p_recovery_hash': recoveryHash});
        return SocialProfile(rows.first['username'] as String, rows.first['public_key'] as String);
      });

  @override
  Future<SocialProfile> recoverAccount({required String username, required String recoverySecret}) => _guard((c) async {
        if (c.auth.currentSession == null) await c.auth.signInAnonymously();
        final rows = await _rows(c, 'recover_account', {'p_username': username, 'p_secret': recoverySecret});
        if (rows.isEmpty) throw const SocialException('Wrong username or recovery code, or too many tries. Try again later.');
        return SocialProfile(rows.first['username'] as String, rows.first['public_key'] as String);
      });

  @override
  Future<void> deleteAccount() => _guard((c) async {
        // remove the sealed photos this account uploaded, then the account itself
        try {
          final me = c.auth.currentUser?.id;
          if (me != null) {
            final files = await c.storage.from(_bucket).list(path: me);
            if (files.isNotEmpty) await c.storage.from(_bucket).remove([for (final f in files) '$me/${f.name}']);
          }
        } catch (_) {
          // the account is deleted regardless
        }
        await c.rpc('delete_account');
        try {
          await c.auth.signOut();
        } catch (_) {
          // the account is already gone from the server
        }
      });

  @override
  Future<SocialProfile?> findExact(String username) => _guard((c) async {
        final rows = await _rows(c, 'find_user', {'p_username': username});
        if (rows.isEmpty) return null;
        return SocialProfile(rows.first['username'] as String, rows.first['public_key'] as String);
      });

  @override
  Future<RelationState> relationTo(String username) => _guard((c) async {
        final rows = await _rows(c, 'find_user', {'p_username': username});
        if (rows.isEmpty) return RelationState.none;
        switch (rows.first['relation']) {
          case 'friends':
            return RelationState.friends;
          case 'sent':
            return RelationState.requestSent;
          case 'received':
            return RelationState.requestReceived;
          case 'blocked':
            return RelationState.blockedByMe;
          default:
            return RelationState.none;
        }
      });

  @override
  Future<void> sendRequest(String toUsername) => _guard((c) => c.rpc('send_request', params: {'p_to': toUsername}));

  @override
  Future<List<FriendRequest>> incomingRequests() => _guard((c) async {
        final me = (await currentProfile())?.username ?? '';
        final rows = await _rows(c, 'incoming_requests');
        return [for (final r in rows) FriendRequest(r['from_username'] as String, me, DateTime.now())];
      });

  @override
  Future<void> respond(String fromUsername, {required bool accept}) =>
      _guard((c) => c.rpc('respond_request', params: {'p_from': fromUsername, 'p_accept': accept}));

  @override
  Future<List<SocialProfile>> friends() => _guard((c) async {
        final rows = await _rows(c, 'list_friends');
        return [for (final r in rows) SocialProfile(r['username'] as String, r['public_key'] as String)];
      });

  @override
  Future<void> removeFriend(String username) => _guard((c) => c.rpc('remove_friend', params: {'p_username': username}));

  @override
  Future<void> block(String username) => _guard((c) => c.rpc('block_user', params: {'p_username': username}));

  @override
  Future<void> unblock(String username) => _guard((c) => c.rpc('unblock_user', params: {'p_username': username}));

  @override
  Future<void> report(String username, String reason) =>
      _guard((c) => c.rpc('report_user', params: {'p_username': username, 'p_reason': reason}));

  @override
  Future<void> send(String toUsername, String sealed, {bool silent = false}) => _guard((c) async {
        try {
          await c.rpc('send_message', params: {'p_to': toUsername, 'p_sealed': sealed, 'p_silent': silent});
        } on PostgrestException catch (e) {
          if (e.code != 'PGRST202') rethrow;
          // an older server without the "silent" option: the message itself must still go through
          await c.rpc('send_message', params: {'p_to': toUsername, 'p_sealed': sealed});
        }
      });

  @override
  Future<void> deleteMessage(String id) => _guard((c) => c.rpc('delete_message', params: {'p_id': int.parse(id)}));

  @override
  Future<void> deleteMedia(String path) => _guard((c) async {
        await c.storage.from(_bucket).remove([path]);
      });

  @override
  Future<List<MediaInfo>> myMedia() => _guard((c) async {
        final me = c.auth.currentUser?.id;
        if (me == null) return <MediaInfo>[];
        final files = await c.storage.from(_bucket).list(path: me, searchOptions: const SearchOptions(limit: 1000));
        return [
          for (final f in files)
            if (f.name.isNotEmpty) MediaInfo('$me/${f.name}', DateTime.tryParse(f.createdAt ?? f.updatedAt ?? '') ?? DateTime.now()),
        ];
      });

  @override
  Future<void> shareSchedule(String toUsername, String sealed) =>
      _guard((c) => c.rpc('share_schedule', params: {'p_to': toUsername, 'p_sealed': sealed}));

  @override
  Future<void> stopSharing(String toUsername) => _guard((c) => c.rpc('stop_sharing', params: {'p_to': toUsername}));

  @override
  Future<SharedBlob?> friendSchedule(String fromUsername) => _guard((c) async {
        final rows = await _rows(c, 'friend_schedule', {'p_from': fromUsername});
        if (rows.isEmpty) return null;
        return SharedBlob(rows.first['sealed'] as String, DateTime.parse(rows.first['updated_at'] as String).toLocal());
      });

  @override
  Future<void> markRead(String username, int upToId, {required bool share}) =>
      _guard((c) => c.rpc('mark_read', params: {'p_username': username, 'p_up_to': upToId, 'p_share': share}));

  @override
  Future<ReadState> readState(String username) => _guard((c) async {
        final rows = await _rows(c, 'read_state', {'p_username': username});
        if (rows.isEmpty) return ReadState.none;
        return ReadState((rows.first['their_read'] as num).toInt(), (rows.first['my_read'] as num).toInt());
      });

  @override
  Future<Map<String, int>> unreadCounts() => _guard((c) async {
        final rows = await _rows(c, 'unread_counts');
        return {for (final r in rows) r['username'] as String: (r['unread'] as num).toInt()};
      });

  static const _bucket = 'chat-media';

  @override
  Future<String> uploadMedia(Uint8List sealed) => _guard((c) async {
        final me = c.auth.currentUser?.id;
        if (me == null) throw const SocialException('Your social account is not set up on this phone.');
        final r = Random.secure();
        final name = [for (var i = 0; i < 16; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
        final path = '$me/$name';
        await c.storage.from(_bucket).uploadBinary(path, sealed, fileOptions: const FileOptions(contentType: 'application/octet-stream'));
        return path;
      });

  @override
  Future<Uint8List> downloadMedia(String path) => _guard((c) => c.storage.from(_bucket).download(path));

  @override
  Future<TypingLine> openTypingLine(String room) => _guard((c) async {
        final channel = c.channel('typing-$room');
        final line = _SupabaseTypingLine(c, channel);
        channel
            .onBroadcast(event: 't', callback: (_) => line._incoming.add('t'))
            .onBroadcast(event: 'r', callback: (_) => line._incoming.add('r'))
            .subscribe();
        return line;
      });

  @override
  Future<void> setPushToken(String token) => _guard((c) => c.rpc('set_push_token', params: {'p_token': token}));

  @override
  Future<void> clearPushToken() => _guard((c) => c.rpc('clear_push_token'));

  @override
  Stream<List<ChatMessage>> conversation(String username) {
    late final StreamController<List<ChatMessage>> out;
    RealtimeChannel? channel;
    Timer? backup;
    var closed = false;

    Future<void> load() async {
      if (closed) return;
      try {
        final c = await _connect();
        final rows = await _rows(c, 'conversation', {'p_username': username});
        if (closed) return;
        out.add([
          for (final r in rows)
            ChatMessage('${r['id']}', r['sender_username'] as String, r['recipient_username'] as String, r['sealed'] as String,
                DateTime.parse(r['created_at'] as String).toLocal()),
        ]);
      } catch (_) {
        // a hiccup in the connection: the next update will try again
      }
    }

    out = StreamController<List<ChatMessage>>(
      onListen: () async {
        await load();
        if (closed) return;
        try {
          final c = await _connect();
          channel = c
              .channel('chat-$username-${DateTime.now().microsecondsSinceEpoch}')
              .onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'messages', callback: (_) => load())
              .subscribe();
        } catch (_) {}
        // a slow safety net in case the live connection drops
        backup = Timer.periodic(const Duration(seconds: 6), (_) => load());
      },
      onCancel: () async {
        closed = true;
        backup?.cancel();
        final ch = channel;
        if (ch != null) {
          try {
            await (await _connect()).removeChannel(ch);
          } catch (_) {}
        }
      },
    );
    return out.stream;
  }
}
