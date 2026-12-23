import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/status.dart' as ws_status;

import '../core/connection_state.dart';
import '../models.dart';

/// The token + URL needed to open the signalling WebSocket. Because
/// `POST /api/v1/signal/token` is authenticated with the project SERVER SECRET
/// (which must never live in a client), the host app's backend mints these and
/// hands them to the SDK — see [UTDSignalClient].
class UTDSignalCredentials {
  const UTDSignalCredentials({required this.token, required this.url});

  /// The short-lived signal token (engine `POST /signal/token` → `token`).
  final String token;

  /// The signalling WebSocket URL (engine `POST /signal/token` → `url`).
  final String url;
}

/// The realtime signalling client: presence, incoming-call push, and chat over
/// the engine WebSocket. Request methods return the server `ack` (a Future that
/// completes with the result or throws [UTDStreamException]); unsolicited server
/// pushes are exposed as broadcast streams.
///
/// The host supplies a [credentialsProvider] that mints a fresh
/// [UTDSignalCredentials] (its backend calls `POST /signal/token`). It is called
/// on every (re)connect, so an expired token is refreshed transparently.
class UTDSignalClient {
  UTDSignalClient({
    required this.credentialsProvider,
    this.autoReconnect = true,
    Duration requestTimeout = const Duration(seconds: 10),
  }) : _requestTimeout = requestTimeout;

  /// Mints fresh credentials for each connect (host backend → `POST /signal/token`).
  final Future<UTDSignalCredentials> Function() credentialsProvider;

  /// Whether to auto-reconnect (with backoff) on an unexpected drop.
  final bool autoReconnect;

  final Duration _requestTimeout;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Completer<void>? _authCompleter;
  Timer? _reconnectTimer;
  int _nextId = 1;
  int _reconnectAttempts = 0;
  bool _disposed = false;
  bool _intentionalClose = false;
  String? _selfIdentity;

  final Map<String, Completer<Map<String, dynamic>>> _pending = {};
  final Set<String> _presenceSubs = {};

  /// The signalling connection state.
  final ValueNotifier<UTDConnectionState> connectionState = ValueNotifier(UTDConnectionState.disconnected);

  final _presence = StreamController<UTDPresenceChange>.broadcast();
  final _incomingCalls = StreamController<UTDCallInvitation>.broadcast();
  final _callUpdates = StreamController<UTDCallUpdate>.broadcast();
  final _messages = StreamController<UTDMessage>.broadcast();
  final _recalls = StreamController<UTDMessage>.broadcast();
  final _readReceipts = StreamController<UTDReadReceipt>.broadcast();
  final _conversationEvents = StreamController<Map<String, dynamic>>.broadcast();
  final _forceExit = StreamController<UTDForceExitReason>.broadcast();

  /// Presence transitions for subscribed identities.
  Stream<UTDPresenceChange> get presenceChanges => _presence.stream;

  /// Incoming 1:1 calls (the callee side).
  Stream<UTDCallInvitation> get incomingCalls => _incomingCalls.stream;

  /// Progress on in-flight calls (ringing/accepted/rejected/busy/ended).
  Stream<UTDCallUpdate> get callUpdates => _callUpdates.stream;

  /// New chat messages.
  Stream<UTDMessage> get messages => _messages.stream;

  /// Recalled messages (content cleared).
  Stream<UTDMessage> get recalledMessages => _recalls.stream;

  /// Read receipts from peers.
  Stream<UTDReadReceipt> get readReceipts => _readReceipts.stream;

  /// Group/conversation lifecycle pushes, delivered raw (`conversation.*`).
  Stream<Map<String, dynamic>> get conversationEvents => _conversationEvents.stream;

  /// Fires when the server force-closes this session (single-active-session
  /// takeover, close code 4003).
  Stream<UTDForceExitReason> get forceExit => _forceExit.stream;

  bool get _isConnected => connectionState.value == UTDConnectionState.connected;

  // ── Lifecycle ──

  /// Open the WebSocket, authenticate, and resolve once the server confirms.
  ///
  /// Throws [UTDStreamException] if the socket or auth fails — a failed
  /// `connect()` never leaves a half-open socket behind, and never starts the
  /// auto-reconnect loop (that only covers drops *after* a session is
  /// established, in [_onSocketDone]). Call `connect()` again to retry.
  Future<void> connect() async {
    if (_disposed) return;
    _intentionalClose = false;
    _reconnectTimer?.cancel();
    // Release any prior connection so reassigning _channel/_sub below can never
    // strand a live socket/subscription (#9).
    await _sub?.cancel();
    _sub = null;
    await _channel?.sink.close(ws_status.normalClosure);
    _channel = null;
    if (!_disposed) connectionState.value = UTDConnectionState.connecting;

    final creds = await credentialsProvider();
    if (_disposed) return; // disposed while minting (#5)

    final channel = WebSocketChannel.connect(Uri.parse(creds.url));
    try {
      await channel.ready;
    } catch (e) {
      await channel.sink.close(ws_status.normalClosure);
      if (!_disposed) connectionState.value = UTDConnectionState.disconnected;
      throw UTDStreamException('Signal connect failed: $e', code: UTDErrorCode.network);
    }
    if (_disposed) {
      await channel.sink.close(ws_status.normalClosure); // disposed during ready (#5)
      return;
    }

    _channel = channel;
    final auth = Completer<void>();
    _authCompleter = auth;
    _sub = channel.stream.listen(_onFrame, onError: _onSocketError, onDone: _onSocketDone);
    channel.sink.add(jsonEncode({'type': 'auth', 'token': creds.token}));

    try {
      await auth.future.timeout(
        _requestTimeout,
        onTimeout: () {
          throw const UTDStreamException('Signal authentication timed out', code: UTDErrorCode.timeout);
        },
      );
    } catch (e) {
      // Auth failed/timed out (or disposed mid-auth): tear down the half-open
      // connection before propagating (#1, #10).
      await _sub?.cancel();
      _sub = null;
      await _channel?.sink.close(ws_status.normalClosure);
      _channel = null;
      _authCompleter = null;
      if (!_disposed) connectionState.value = UTDConnectionState.disconnected;
      rethrow;
    }
  }

  void _onFrame(dynamic raw) {
    Map<String, dynamic> frame;
    try {
      frame = jsonDecode(raw as String) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final type = frame['type'] as String?;
    final data = (frame['data'] as Map?)?.cast<String, dynamic>() ?? const {};

    switch (type) {
      case 'connected':
        _reconnectAttempts = 0;
        _selfIdentity = data['identity'] as String?;
        connectionState.value = UTDConnectionState.connected;
        _authCompleter?.complete();
        _authCompleter = null;
        _resubscribePresence();
      case 'ack':
        _resolveAck(frame);
      case 'error':
        // A pre-auth error fails the connect; otherwise it's informational.
        if (!_isConnected) {
          _authCompleter?.completeError(
            UTDStreamException((data['message'] ?? 'Signal auth failed') as String, code: UTDErrorCode.unknown),
          );
          _authCompleter = null;
        }
      case 'presence.changed':
        _presence.add(UTDPresenceChange.fromData(data));
      case 'call.invitation':
        _incomingCalls.add(UTDCallInvitation.fromData(data));
      case 'call.ringing':
      case 'call.accepted':
      case 'call.rejected':
      case 'call.busy':
      case 'call.ended':
        final kind = utdCallSignalKindFromType(type);
        if (kind != null) _callUpdates.add(UTDCallUpdate.fromFrame(kind, data));
      case 'message.received':
        _messages.add(UTDMessage.fromData(data));
      case 'message.recalled':
        _recalls.add(UTDMessage.fromData(data));
      case 'message.read_receipt':
        _readReceipts.add(UTDReadReceipt.fromData(data));
      case 'conversation.group_created':
      case 'conversation.member_joined':
      case 'conversation.member_left':
      case 'conversation.updated':
      case 'conversation.deleted':
        _conversationEvents.add(frame);
    }
  }

  void _resolveAck(Map<String, dynamic> frame) {
    final id = frame['id']?.toString();
    if (id == null) return;
    final completer = _pending.remove(id);
    if (completer == null || completer.isCompleted) return;
    final code = frame['code'] as int? ?? 0;
    final data = (frame['data'] as Map?)?.cast<String, dynamic>() ?? const {};
    if (code == 0) {
      completer.complete(data);
    } else {
      completer.completeError(
        UTDStreamException(
          (frame['message'] ?? 'Signal request failed') as String,
          code: code == 6 ? UTDErrorCode.rateLimited : UTDErrorCode.unknown,
        ),
      );
    }
  }

  void _onSocketError(Object error) {
    _authCompleter?.completeError(UTDStreamException('Signal socket error: $error', code: UTDErrorCode.network));
    _authCompleter = null;
  }

  void _onSocketDone() {
    final closeCode = _channel?.closeCode;
    _failPending('Signal connection closed');
    if (_disposed || _intentionalClose) {
      connectionState.value = UTDConnectionState.disconnected;
      return;
    }
    // 4003 = signed in elsewhere (single-active-session takeover) — terminal.
    if (closeCode == 4003) {
      connectionState.value = UTDConnectionState.forceExit;
      if (!_forceExit.isClosed) _forceExit.add(UTDForceExitReason.signedInElsewhere);
      return;
    }
    connectionState.value = UTDConnectionState.disconnected;
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (!autoReconnect || _disposed || _intentionalClose) return;
    _reconnectTimer?.cancel();
    _reconnectAttempts++;
    // Capped exponential backoff: 1s, 2s, 4s, … max 30s.
    final secs = (1 << (_reconnectAttempts - 1)).clamp(1, 30);
    _reconnectTimer = Timer(Duration(seconds: secs), () {
      connect().catchError((_) {
        /* _scheduleReconnect already re-armed on failure */
      });
    });
  }

  void _failPending(String message) {
    for (final c in _pending.values) {
      if (!c.isCompleted) {
        c.completeError(UTDStreamException(message, code: UTDErrorCode.network));
      }
    }
    _pending.clear();
  }

  Future<void> _resubscribePresence() async {
    if (_presenceSubs.isEmpty) return;
    try {
      await _request('presence.subscribe', {'identities': _presenceSubs.toList()});
    } catch (_) {
      /* best-effort */
    }
  }

  /// Close the connection (no auto-reconnect) but keep the object reusable.
  Future<void> disconnect() async {
    _intentionalClose = true;
    _reconnectTimer?.cancel();
    await _sub?.cancel();
    _sub = null;
    await _channel?.sink.close(ws_status.normalClosure);
    _channel = null;
    if (!_disposed) connectionState.value = UTDConnectionState.disconnected;
  }

  // ── Request/ack core ──

  Future<Map<String, dynamic>> _request(String type, [Map<String, dynamic>? data]) {
    if (!_isConnected || _channel == null) {
      return Future.error(const UTDStreamException('Signal client is not connected', code: UTDErrorCode.notConnected));
    }
    final id = (_nextId++).toString();
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    _channel!.sink.add(jsonEncode({'type': type, 'id': id, if (data != null) 'data': data}));
    return completer.future.timeout(
      _requestTimeout,
      onTimeout: () {
        _pending.remove(id);
        throw UTDStreamException('Signal request "$type" timed out', code: UTDErrorCode.timeout);
      },
    );
  }

  // ── Presence ──

  /// Subscribe to presence for [identities] (1–100) and return their current
  /// statuses. Subscriptions are restored automatically after a reconnect.
  Future<Map<String, UTDPresenceStatus>> subscribePresence(List<String> identities) async {
    final ack = await _request('presence.subscribe', {'identities': identities});
    _presenceSubs.addAll(identities);
    return _statuses(ack);
  }

  /// Stop receiving presence for [identities].
  Future<void> unsubscribePresence(List<String> identities) async {
    await _request('presence.unsubscribe', {'identities': identities});
    _presenceSubs.removeAll(identities);
  }

  /// Query current presence for [identities] without subscribing.
  Future<Map<String, UTDPresenceStatus>> queryPresence(List<String> identities) async =>
      _statuses(await _request('presence.query', {'identities': identities}));

  Map<String, UTDPresenceStatus> _statuses(Map<String, dynamic> ack) {
    final raw = (ack['statuses'] as Map?)?.cast<String, dynamic>() ?? const {};
    return raw.map((k, v) => MapEntry(k, UTDPresenceStatus.fromWire(v as String?)));
  }

  // ── Calls (over the signalling plane) ──

  /// Caller: invite [calleeIdentity] to a call. The returned [UTDCall] carries
  /// the media engine `token`/`url` to join the media room.
  Future<UTDCall> inviteCall({
    required String calleeIdentity,
    required UTDStreamType type,
    Map<String, dynamic>? metadata,
  }) async {
    final ack = await _request('call.invite', {
      'callee_identity': calleeIdentity,
      'type': type == UTDStreamType.videoCall ? 'video' : 'voice',
      if (metadata != null) 'metadata': metadata,
    });
    return UTDCall.fromJson(ack);
  }

  /// Callee: accept an incoming call. The returned [UTDCall] carries the
  /// the media engine `token`/`url` to join.
  Future<UTDCall> acceptCall(String callId) async =>
      UTDCall.fromJson(await _request('call.accept', {'call_id': callId}));

  /// Callee: signal that the device is now ringing.
  Future<void> ringingCall(String callId) => _request('call.ringing', {'call_id': callId});

  /// Callee: reject an incoming call.
  Future<void> rejectCall(String callId) => _request('call.reject', {'call_id': callId});

  /// Callee: signal that the user is busy on another call.
  Future<void> busyCall(String callId) => _request('call.busy', {'call_id': callId});

  /// Either party: end the call.
  Future<void> endCall(String callId) => _request('call.end', {'call_id': callId});

  // ── Chat ──

  /// Send a message to a peer ([toIdentity]) or a group ([conversationId]).
  Future<UTDMessage> sendMessage({
    String? toIdentity,
    String? conversationId,
    required String content,
    String type = 'text',
    Map<String, dynamic>? metadata,
    String? replyTo,
  }) async {
    assert(
      (toIdentity != null) ^ (conversationId != null),
      'provide exactly one of toIdentity (peer) or conversationId (group)',
    );
    final ack = await _request('message.send', {
      if (toIdentity != null) 'to_identity': toIdentity,
      if (conversationId != null) 'conversation_id': conversationId,
      'type': type,
      'content': content,
      if (metadata != null) 'metadata': metadata,
      if (replyTo != null) 'reply_to': replyTo,
    });
    // The ack echoes message_id/conversation_id/created_at; merge the inputs the
    // server doesn't echo so callers get a complete optimistic message.
    return UTDMessage.fromData({
      ...ack,
      'sender_identity': _selfIdentity ?? '',
      'type': type,
      'content': content,
      if (metadata != null) 'metadata': metadata,
      if (replyTo != null) 'reply_to': replyTo,
    });
  }

  /// Recall (unsend) a message you sent.
  Future<void> recallMessage({required String messageId, required String conversationId}) =>
      _request('message.recall', {'message_id': messageId, 'conversation_id': conversationId});

  /// Mark a conversation read.
  Future<void> readConversation(String conversationId) => _request('message.read', {'conversation_id': conversationId});

  // ── Conversations / groups ──

  /// Create a group conversation. Returns the new group's id.
  Future<String> createGroup({required List<String> members, String? name, String? avatarUrl}) async {
    final ack = await _request('conversation.create_group', {
      'members': members,
      if (name != null) 'name': name,
      if (avatarUrl != null) 'avatar_url': avatarUrl,
    });
    return (ack['conversation_id'] ?? '') as String;
  }

  /// Add members to a group.
  Future<void> addMembers(String conversationId, List<String> members) =>
      _request('conversation.add_members', {'conversation_id': conversationId, 'members': members});

  /// Remove a member from a group.
  Future<void> removeMember(String conversationId, String identity) =>
      _request('conversation.remove_member', {'conversation_id': conversationId, 'identity': identity});

  /// Leave a group.
  Future<void> leaveGroup(String conversationId) => _request('conversation.leave', {'conversation_id': conversationId});

  /// Update a group's name/avatar.
  Future<void> updateConversation(String conversationId, {String? name, String? avatarUrl}) => _request(
    'conversation.update',
    {'conversation_id': conversationId, if (name != null) 'name': name, if (avatarUrl != null) 'avatar_url': avatarUrl},
  );

  /// Mute or unmute a conversation for yourself.
  Future<void> muteConversation(String conversationId, bool muted) =>
      _request('conversation.mute', {'conversation_id': conversationId, 'muted': muted});

  /// Soft-delete a conversation for yourself.
  Future<void> deleteConversation(String conversationId) =>
      _request('conversation.delete', {'conversation_id': conversationId});

  /// Dispose the client and all its streams.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _intentionalClose = true;
    _reconnectTimer?.cancel();
    _failPending('Signal client disposed');
    await _sub?.cancel();
    await _channel?.sink.close(ws_status.normalClosure);
    _channel = null;
    await _presence.close();
    await _incomingCalls.close();
    await _callUpdates.close();
    await _messages.close();
    await _recalls.close();
    await _readReceipts.close();
    await _conversationEvents.close();
    await _forceExit.close();
    connectionState.dispose();
  }
}
