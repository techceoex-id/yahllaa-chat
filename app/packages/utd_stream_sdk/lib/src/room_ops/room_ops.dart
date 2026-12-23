import '../api/utd_api_client.dart';
import '../core/server_owned_attributes.dart';

/// One HTTP call to the engine's in-room routes: the transport [UTDRoomOps] runs on. It answers the JSON body (an empty
/// map for no body) and throws whatever its client throws: [UTDRoomOps] does not catch or translate, so a caller keeps
/// the error type of the HTTP stack it supplied (the SDK's own client throws `UTDStreamException`; the UIKit's Dio
/// throws `DioException`, which is what its apps already handle).
abstract class UTDRoomHttp {
  /// [method] is `GET`, `POST`, `PUT` or `DELETE`.
  Future<Map<String, dynamic>> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
  });
}

/// The SDK's own client as a [UTDRoomHttp].
class UTDClientRoomHttp implements UTDRoomHttp {
  const UTDClientRoomHttp(this._c);
  final UTDApiClient _c;

  @override
  Future<Map<String, dynamic>> send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
  }) {
    switch (method) {
      case 'GET':
        return _c.get(path, query: query);
      case 'PUT':
        return _c.put(path, body);
      case 'DELETE':
        return _c.delete(path, body);
      default:
        return _c.post(path, body);
    }
  }
}

/// The speaker flow (request, invitation), bans, roles and the chat lock of one room, in one place, so the UIKit and an
/// SDK-only app run the same code on the same wire.
///
/// [roomName] and [actor] are read at each call (a controller learns them after it is built). When [actor] answers a
/// non-empty identity it is sent in the body as `identity` (`actor_identity` for a role change): the engine in bearer
/// mode takes the actor from the token and ignores it, an engine in the legacy body mode needs it. An SDK-only app on
/// bearer tokens leaves it null.
class UTDRoomOps {
  UTDRoomOps(
    this._http, {
    required String? Function() roomName,
    String? Function()? actor,
    void Function(String message)? onIntegrationError,
    DateTime Function()? now,
  }) : _roomName = roomName,
       _actor = actor,
       _onIntegrationError = onIntegrationError ?? utdIntegrationError,
       _now = now ?? DateTime.now;

  final UTDRoomHttp _http;
  final String? Function() _roomName;
  final String? Function()? _actor;
  final void Function(String message) _onIntegrationError;
  final DateTime Function() _now;

  String _room() {
    final r = _roomName();
    if (r == null || r.isEmpty) throw StateError('No room to act on yet');
    return r;
  }

  Map<String, dynamic> _withActor([Map<String, dynamic>? more, String key = 'identity']) {
    final me = _actor?.call();
    return {if (me != null && me.isNotEmpty) key: me, ...?more};
  }

  /// The room these calls target right now, or null before the room is known.
  String? get currentRoom => _roomName();

  // ── speaker requests (seat_mode "request") ──

  /// `POST .../speakers/request` → `{request_id}`.
  Future<Map<String, dynamic>> requestToSpeak() async =>
      _http.send('POST', '/api/v1/rooms/${_room()}/speakers/request', body: _withActor());

  /// `DELETE .../speakers/request`.
  Future<Map<String, dynamic>> cancelSpeakerRequest() async =>
      _http.send('DELETE', '/api/v1/rooms/${_room()}/speakers/request', body: _withActor());

  /// `GET .../speakers/requests` → `{requests: [...]}`.
  Future<Map<String, dynamic>> listSpeakerRequests() async =>
      _http.send('GET', '/api/v1/rooms/${_room()}/speakers/requests');

  /// Host/admin: approve; the engine seats the requester and may answer the synced seat `state`.
  Future<Map<String, dynamic>> approveRequest(int requestId) async =>
      _http.send('POST', '/api/v1/rooms/${_room()}/speakers/requests/$requestId/approve', body: _withActor());

  /// Host/admin: reject.
  Future<Map<String, dynamic>> rejectRequest(int requestId) async =>
      _http.send('POST', '/api/v1/rooms/${_room()}/speakers/requests/$requestId/reject', body: _withActor());

  // ── speaker invitations ──

  /// Host/admin: invite [targetIdentity] to speak, optionally on [seatIndex]. [expiresIn] is how long the invitation
  /// stays acceptable (the engine clamps it to 10 s to 10 min); null = no expiry.
  Future<Map<String, dynamic>> inviteToSpeak(String targetIdentity, {int? seatIndex, Duration? expiresIn}) =>
      _http.send(
        'POST',
        '/api/v1/rooms/${_room()}/speakers/invite',
        body: _withActor({
          'target_identity': targetIdentity,
          if (seatIndex != null) 'seat_index': seatIndex,
          if (expiresIn != null) 'expires_in': expiresIn.inSeconds,
        }),
      );

  /// Accept an invitation; the engine seats the user and may answer the synced seat `state`.
  Future<Map<String, dynamic>> acceptInvitation(int invitationId) async =>
      _http.send('POST', '/api/v1/rooms/${_room()}/speakers/invitations/$invitationId/accept', body: _withActor());

  /// Decline an invitation.
  Future<Map<String, dynamic>> declineInvitation(int invitationId) async =>
      _http.send('POST', '/api/v1/rooms/${_room()}/speakers/invitations/$invitationId/decline', body: _withActor());

  // ── bans ──

  /// Ban [identity]. [roomName] null = a project-wide ban; [durationSeconds] null = permanent.
  Future<Map<String, dynamic>> ban(String identity, {String? roomName, String? reason, int? durationSeconds}) =>
      _http.send(
        'POST',
        '/api/v1/rooms/ban',
        body: {
          'identity': identity,
          if (roomName != null) 'room_name': roomName,
          if (reason != null) 'reason': reason,
          if (durationSeconds != null) 'duration': durationSeconds,
        },
      );

  /// Lift a ban. [roomName] null lifts every ban on [identity] in the project.
  Future<Map<String, dynamic>> unban(String identity, {String? roomName}) => _http.send(
    'DELETE',
    '/api/v1/rooms/ban',
    body: {'identity': identity, if (roomName != null) 'room_name': roomName},
  );

  /// The project's active bans, one page (`{data, pagination}`).
  Future<Map<String, dynamic>> listBans({int page = 1, int perPage = 20}) =>
      _http.send('GET', '/api/v1/rooms/bans', query: {'page': page, 'per_page': perPage});

  // ── roles ──

  /// Owner only (the engine answers 403 to anyone else): change [targetIdentity]'s role to [role] (a wire string).
  Future<Map<String, dynamic>> changeRole(String targetIdentity, String role) async => _http.send(
    'PUT',
    '/api/v1/rooms/${Uri.encodeComponent(_room())}/participants/${Uri.encodeComponent(targetIdentity)}/role',
    body: _withActor({'role': role}, 'actor_identity'),
  );

  /// The participants holding [role], one page.
  Future<Map<String, dynamic>> listByRole(String role, {int page = 1, int perPage = 20}) => _http.send(
    'GET',
    '/api/v1/rooms/${Uri.encodeComponent(_room())}/participants/by-role',
    query: {'role': role, 'page': page, 'per_page': perPage},
  );

  // ── chat lock ──

  /// Shortest gap between two chat-lock calls.
  static const Duration commentLockMinGap = Duration(seconds: 1);

  /// Dropped calls in a row before the loop is announced.
  static const int commentLockLoopThreshold = 10;

  DateTime? _lastCommentLockAt;
  int _commentLockSuppressed = 0;

  /// Calls dropped since the last one the server accepted.
  int get commentLockSuppressed => _commentLockSuppressed;

  /// A new session starts with no gap and no count: a room must not inherit them from the last one.
  void resetCommentLockGuard() {
    _lastCommentLockAt = null;
    _commentLockSuppressed = 0;
  }

  /// Whether a chat-lock call made at [now] may leave the device.
  ///
  /// A floor on the RATE, never a no-op on the VALUE: a control bound to the lock state that calls back into
  /// [setCommentsLocked] sent 10,568 calls in nine minutes on 2026-09-18, every one refused 429. A host pressing
  /// "unlock" on a room that really is locked must still be able to, whatever this side believes. The clock is taken
  /// BEFORE the request leaves, so it is also the single-flight guard, and a dropped call does not move it.
  bool allowCommentLockCall(DateTime now) {
    final last = _lastCommentLockAt;
    if (last != null && now.difference(last) < commentLockMinGap) {
      _commentLockSuppressed++;
      if (_commentLockSuppressed == commentLockLoopThreshold) {
        _onIntegrationError(
          'setCommentsLocked() is being called in a loop: $commentLockLoopThreshold calls were dropped in a row. '
          'This is almost always a control bound to commentsLocked that calls back into setCommentsLocked when the '
          'server updates it. Drive the widget from commentsLocked and call setCommentsLocked only from a real user '
          'gesture.',
        );
      }
      return false;
    }
    _lastCommentLockAt = now;
    return true;
  }

  /// Lock ([locked] true) or unlock the room chat (host/admin only). Returns false when the rate guard dropped the
  /// call; throws what the transport throws on a refusal. The state is not flipped here: the engine's `_chat_lock`
  /// broadcast and the `chat_locked` metadata carry it to every device.
  Future<bool> setCommentsLocked(bool locked) async {
    if (!allowCommentLockCall(_now())) return false;
    await _http.send(
      'POST',
      '/api/v1/rooms/${Uri.encodeComponent(_room())}/comments/${locked ? 'lock' : 'unlock'}',
      body: _withActor(),
    );
    _commentLockSuppressed = 0;
    return true;
  }
}
