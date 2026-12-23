import '../audio/device_identity.dart';
import '../core/device_id.dart';
import '../pk/pk_api.dart';
import '../quality/quality_api.dart';
import '../core/device_info.dart';
import '../models.dart';
import 'utd_api_client.dart';

/// Typed facade over the engine REST endpoints used by the SDK. Pure transport — no the media engine here.
class UTDApi {
  UTDApi(this._c);
  final UTDApiClient _c;

  /// Resolve the `device_id` (defaulting to the persisted [UTDDeviceId]) plus,
  /// when [full] is true, the device facts the token route accepts. Never
  /// throws — a missing fact is simply omitted.
  Future<Map<String, dynamic>> _deviceFields(String? deviceId, {bool full = true}) async {
    final fields = <String, dynamic>{'device_id': deviceId ?? await UTDDeviceId.resolve()};
    if (full) {
      final info = await UTDDeviceInfoCollector.collect();
      if (info.deviceModel != null) fields['device_model'] = info.deviceModel;
      if (info.os != null) fields['os'] = info.os;
      if (info.osVersion != null) fields['os_version'] = info.osVersion;
      if (info.appVersion != null) fields['app_version'] = info.appVersion;
      // The engine picks the audio settings of this handset from these (the `audio_profile` of the answer).
      await UTDDeviceIdentity.resolve();
      if (UTDDeviceIdentity.manufacturer != null) fields['device_manufacturer'] = UTDDeviceIdentity.manufacturer;
      if (UTDDeviceIdentity.androidSdk != null) fields['android_sdk'] = UTDDeviceIdentity.androidSdk;
    }
    return fields;
  }

  /// The PK battle endpoints (`/api/v1/pk`).
  UTDPkApi get pk => UTDPkApi(_c);

  /// The quality-report endpoint (`POST /api/v1/quality`).
  UTDQualityApi get quality => UTDQualityApi(_c);

  /// Whether a per-user bearer has been applied.
  bool get hasUserToken => _c.bearer != null;

  /// The per-user bearer in use, or null before one was applied.
  String? get bearer => _c.bearer;

  /// The engine host the privileged calls go to (no trailing slash).
  String get engineBaseUrl => _c.engineBaseUrl;

  /// Applies a renewed per-user bearer for every later privileged call.
  void adoptBearer(String userToken) => _c.setBearer(userToken);

  /// On a 401 from the engine host, [refresh] runs once and the request is
  /// repeated with the bearer it returns.
  void setUnauthorizedRefresh(Future<String?> Function()? refresh) {
    _c.onUnauthorized = refresh;
    if (refresh != null) _c.installUnauthorizedRetry();
  }

  /// Asks YOUR server (through [provider]) for what [request] describes and checks the answer. The only way the SDK gets a token.
  /// A room request must come back with a media token and url; a session request with a user token. Fills the device facts of
  /// [request] first when it has none. Never mints by itself.
  Future<UTDTokenResponse> requestToken(UTDTokenProvider provider, UTDTokenRequest request) async {
    final withDevice = request.device.isEmpty
        ? request.copyWith(device: await _deviceFields(request.deviceId, full: !request.isSession))
        : request;
    final res = await provider(withDevice);
    if (withDevice.isSession) {
      if (res.userToken.isEmpty) throw const UTDTokenException('Malformed session response: empty user_token');
    } else if (!res.isUsable) {
      // A 2xx with an empty token/url is unusable: fail fast with an actionable error rather than letting Room.connect throw
      // something opaque later.
      throw const UTDTokenException();
    }
    return res;
  }

  /// The LIGHT token renewal: a session request (`POST /api/v1/auth/session` on your server's side) returns the user token and its
  /// lifetime without claiming the identity's single active session and without touching any room. Never use a room mint to renew.
  Future<UTDTokenResponse> refreshSession(UTDTokenProvider provider, {required String identity, String? deviceId}) =>
      requestToken(provider, UTDTokenRequest.session(identity: identity, deviceId: deviceId));

  // ── 1:1 calls (engine host, Bearer) ──

  Future<UTDCall> createCall({
    required String calleeIdentity,
    required UTDStreamType type,
    String? calleeName,
    Map<String, dynamic>? metadata,
  }) async {
    final json = await _c.post('/api/v1/calls', {
      'callee_identity': calleeIdentity,
      'type': type == UTDStreamType.videoCall ? 'video' : 'voice',
      if (calleeName != null) 'callee_name': calleeName,
      if (metadata != null) 'metadata': metadata,
      // Caller platform → lets the engine resolve the per-platform Video Effects
      // entitlement into the signed call token. Null on unsupported platforms.
      if ((await UTDDeviceInfoCollector.collect()).os case final os?) 'os': os,
    });
    return UTDCall.fromJson(json);
  }

  Future<UTDCall> callRinging(String callId) => _callAction(callId, 'ringing');
  // accept mints the callee's token → carry the callee platform for Video Effects.
  Future<UTDCall> acceptCall(String callId) async =>
      _callAction(callId, 'accept', body: {if ((await UTDDeviceInfoCollector.collect()).os case final os?) 'os': os});
  Future<UTDCall> rejectCall(String callId) => _callAction(callId, 'reject');
  Future<UTDCall> markBusy(String callId) => _callAction(callId, 'busy');
  Future<UTDCall> endCall(String callId) => _callAction(callId, 'end');

  Future<UTDCall> _callAction(String callId, String action, {Map<String, dynamic>? body}) async {
    final json = await _c.post('/api/v1/calls/$callId/$action', body);
    // Action responses are partial ({call_id,status,token?,url?,room_name?}); fill the id back in.
    json['call_id'] ??= callId;
    return UTDCall.fromJson(json);
  }

  // ── live_stream stage (engine host, Bearer) ──

  Future<List<UTDStageMember>> getStage(String roomName) async {
    final json = await _c.get('/api/v1/rooms/$roomName/stage');
    final members = (json['members'] as List?) ?? const [];
    return members
        .whereType<Map<dynamic, dynamic>>()
        .map((m) => UTDStageMember.fromJson(m.cast<String, dynamic>()))
        .toList();
  }

  /// Host/admin promotes a viewer to co-publish (audio+video). Unbounded — no engine cap.
  Future<void> addToStage(String roomName, String targetIdentity) =>
      _c.post('/api/v1/rooms/$roomName/stage/add', {'target_identity': targetIdentity});

  Future<void> removeFromStage(String roomName, String targetIdentity) =>
      _c.post('/api/v1/rooms/$roomName/stage/remove', {'target_identity': targetIdentity});

  Future<void> leaveStage(String roomName) => _c.post('/api/v1/rooms/$roomName/stage/leave');

  /// A viewer raises a hand to go on stage (notifies hosts).
  Future<void> requestStage(String roomName) => _c.post('/api/v1/rooms/$roomName/stage/request');

  // ── audio_room seats (engine host, Bearer) ──

  Future<UTDSeatGrid> setupSeats(String roomName, {int? seatCount, String? seatMode, String? modeId}) async =>
      UTDSeatGrid.fromJson(
        await _c.post('/api/v1/rooms/$roomName/seats/setup', {
          if (seatCount != null) 'seat_count': seatCount,
          if (seatMode != null) 'seat_mode': seatMode,
          if (modeId != null) 'mode_id': modeId,
        }),
      );

  Future<UTDSeatGrid> getSeats(String roomName) async =>
      UTDSeatGrid.fromJson(await _c.get('/api/v1/rooms/$roomName/seats'));
  static Map<String, String>? _idem(String? key) => (key == null || key.isEmpty) ? null : {'Idempotency-Key': key};

  /// [idempotencyKey] makes a repeat of the SAME request safe (the engine answers it with the first
  /// answer); [timeout] replaces the request timeout for this call. The answer may carry
  /// `permissions_pending` and the synced `state`.
  Future<Map<String, dynamic>> takeSeat(String roomName, int index, {String? idempotencyKey, Duration? timeout}) =>
      _c.postWith(
        '/api/v1/rooms/$roomName/seats/$index/take',
        null,
        headers: _idem(idempotencyKey),
        timeout: timeout,
      );
  Future<Map<String, dynamic>> leaveSeat(String roomName, {String? idempotencyKey, Duration? timeout}) =>
      _c.postWith('/api/v1/rooms/$roomName/seats/leave', null, headers: _idem(idempotencyKey), timeout: timeout);

  /// Asks the engine to write the caller's publish permission again (seated but cannot publish).
  /// An engine without the route answers 404 (no JSON body) or 405/501.
  Future<Map<String, dynamic>> reassertSeat(String roomName) => _c.post('/api/v1/rooms/$roomName/seats/reassert');
  Future<void> requestToSpeak(String roomName) => _c.post('/api/v1/rooms/$roomName/speakers/request');
  Future<void> approveSpeaker(String roomName, int requestId) =>
      _c.post('/api/v1/rooms/$roomName/speakers/requests/$requestId/approve');
  Future<void> inviteToSpeak(String roomName, String targetIdentity, {int? seatIndex}) => _c.post(
    '/api/v1/rooms/$roomName/speakers/invite',
    {'target_identity': targetIdentity, if (seatIndex != null) 'seat_index': seatIndex},
  );

  // ── audio_room seat ops (host/moderation, Bearer) ──

  Future<Map<String, dynamic>> moveSeat(String roomName, int targetSeat, {String? idempotencyKey, Duration? timeout}) =>
      _c.postWith(
        '/api/v1/rooms/$roomName/seats/move',
        {'target_seat': targetSeat},
        headers: _idem(idempotencyKey),
        timeout: timeout,
      );
  Future<void> kickSeat(String roomName, int index) => _c.post('/api/v1/rooms/$roomName/seats/$index/kick');
  Future<void> lockSeat(String roomName, int index) => _c.post('/api/v1/rooms/$roomName/seats/$index/lock');
  Future<void> unlockSeat(String roomName, int index) => _c.post('/api/v1/rooms/$roomName/seats/$index/unlock');
  Future<void> muteSeat(String roomName, int index) => _c.post('/api/v1/rooms/$roomName/seats/$index/mute');
  Future<void> unmuteSeat(String roomName, int index) => _c.post('/api/v1/rooms/$roomName/seats/$index/unmute');

  // ── speaker flow completion (Bearer) ──

  Future<void> cancelSpeakerRequest(String roomName) => _c.delete('/api/v1/rooms/$roomName/speakers/request');
  /// The room's members, one page at a time (`GET /api/v1/rooms/:room/members`). A server (secret) reads any open
  /// room; a user token reads only a room it is in now (403 `not_a_member`, see `UTDStreamException.isNotAMember`); the
  /// publishable app key is refused. [perPage] is 1 to 100 (the engine's default is 50). The engine caches the list
  /// for 2 seconds, so a join or a leave can take that long to show.
  Future<UTDMemberPage> listMembers(String roomName, {int? page, int? perPage}) async => UTDMemberPage.fromJson(
    await _c.get(
      '/api/v1/rooms/$roomName/members',
      query: {if (page != null) 'page': page, if (perPage != null) 'per_page': perPage},
    ),
  );

  Future<List<UTDSpeakerRequest>> listSpeakerRequests(String roomName) async {
    final json = await _c.get('/api/v1/rooms/$roomName/speakers/requests');
    final list = (json['requests'] as List?) ?? const [];
    return list.map((r) => UTDSpeakerRequest.fromJson((r as Map).cast<String, dynamic>())).toList();
  }

  Future<void> rejectSpeaker(String roomName, int requestId) =>
      _c.post('/api/v1/rooms/$roomName/speakers/requests/$requestId/reject');
  Future<void> acceptInvitation(String roomName, int invitationId) =>
      _c.post('/api/v1/rooms/$roomName/speakers/invitations/$invitationId/accept');
  Future<void> declineInvitation(String roomName, int invitationId) =>
      _c.post('/api/v1/rooms/$roomName/speakers/invitations/$invitationId/decline');

  // ── comment (in-room chat) lock (Bearer) ──

  Future<void> lockComments(String roomName) => _c.post('/api/v1/rooms/$roomName/comments/lock');
  Future<void> unlockComments(String roomName) => _c.post('/api/v1/rooms/$roomName/comments/unlock');

  /// Host/admin force-mute/unmute a participant's track(s) via the in-room
  /// actor hierarchy (PUT /participants/:identity/media).
  Future<void> setParticipantMedia(
    String roomName,
    String identity, {
    bool audio = true,
    bool video = false,
    bool muted = true,
  }) =>
      _c.put('/api/v1/rooms/$roomName/participants/$identity/media', {'audio': audio, 'video': video, 'muted': muted});

  // ── rooms & moderation (Bearer) ──

  /// List active rooms (paginated raw response: `{data, pagination}`).
  Future<Map<String, dynamic>> listRooms({int? page, int? perPage}) =>
      _c.get('/api/v1/rooms', query: {if (page != null) 'page': page, if (perPage != null) 'per_page': perPage});

  /// Get a room with its participant list.
  Future<Map<String, dynamic>> getRoom(String roomName) => _c.get('/api/v1/rooms/$roomName');

  /// Close (end) a room.
  Future<void> closeRoom(String roomName) => _c.delete('/api/v1/rooms/$roomName');

  /// Ban [identity] from [roomName] (bearer mode requires a room scope).
  Future<void> banUser({required String identity, required String roomName, String? reason, int? durationSeconds}) =>
      _c.post('/api/v1/rooms/ban', {
        'identity': identity,
        'room_name': roomName,
        if (reason != null) 'reason': reason,
        if (durationSeconds != null) 'duration': durationSeconds,
      });

  /// Lift a ban on [identity] for [roomName].
  Future<void> unbanUser({required String identity, required String roomName}) =>
      _c.delete('/api/v1/rooms/ban', {'identity': identity, 'room_name': roomName});

  /// List active bans (paginated raw response).
  Future<Map<String, dynamic>> listBans({int? page, int? perPage}) =>
      _c.get('/api/v1/rooms/bans', query: {if (page != null) 'page': page, if (perPage != null) 'per_page': perPage});

  /// List participants grouped by role (paginated raw response).
  Future<Map<String, dynamic>> listParticipantsByRole(String roomName, {int? page, int? perPage}) => _c.get(
    '/api/v1/rooms/$roomName/participants/by-role',
    query: {if (page != null) 'page': page, if (perPage != null) 'per_page': perPage},
  );

  Future<Map<String, dynamic>> getParticipant(String roomName, String identity) =>
      _c.get('/api/v1/rooms/$roomName/participants/$identity');

  /// Change a participant's role (owner-only, server-enforced). Returns the
  /// [UTDRoleChange] result.
  Future<UTDRoleChange> changeRole(String roomName, String identity, UTDRole role) async =>
      UTDRoleChange.fromJson(await _c.put('/api/v1/rooms/$roomName/participants/$identity/role', {'role': role.wire}));

  /// Remove (kick) a participant from the room.
  Future<void> kickParticipant(String roomName, String identity) =>
      _c.delete('/api/v1/rooms/$roomName/participants/$identity');

  /// Set a participant's publish/subscribe permissions (omitted fields keep
  /// their role defaults).
  Future<void> setParticipantPermissions(
    String roomName,
    String identity, {
    bool? canPublish,
    bool? canPublishData,
    bool? canSubscribe,
  }) => _c.put('/api/v1/rooms/$roomName/participants/$identity/permissions', {
    if (canPublish != null) 'can_publish': canPublish,
    if (canPublishData != null) 'can_publish_data': canPublishData,
    if (canSubscribe != null) 'can_subscribe': canSubscribe,
  });

  /// API-owner force-mute (no in-room actor hierarchy).
  Future<void> muteParticipant(
    String roomName,
    String identity, {
    bool audio = true,
    bool video = false,
    bool muted = true,
    String? trackSid,
  }) => _c.put('/api/v1/rooms/$roomName/participants/$identity/mute', {
    'audio': audio,
    'video': video,
    'muted': muted,
    if (trackSid != null) 'track_sid': trackSid,
  });

  Future<void> setParticipantMetadata(String roomName, String identity, Object metadata) =>
      _c.put('/api/v1/rooms/$roomName/participants/$identity/metadata', {'metadata': metadata});

  Future<void> forbidStream(String roomName, String identity) =>
      _c.put('/api/v1/rooms/$roomName/participants/$identity/forbid-stream');
  Future<void> resumeStream(String roomName, String identity) =>
      _c.put('/api/v1/rooms/$roomName/participants/$identity/resume-stream');

  Future<void> setRoomMetadata(String roomName, Object metadata) =>
      _c.put('/api/v1/rooms/$roomName/metadata', {'metadata': metadata});

  /// Server-side send-data (reaches the room even when the caller isn't
  /// publishing). [data] may be a JSON value or a string.
  Future<void> sendRoomData(String roomName, Object data, {List<String>? destinationIdentities}) => _c.post(
    '/api/v1/rooms/$roomName/send-data',
    {'data': data, if (destinationIdentities != null) 'destination_identities': destinationIdentities},
  );

  // ── quality reporting (hybridAuth — bearer works) ──

  /// Post a connection-quality report for [roomName] (rate-limited to 1/10s).
  Future<void> reportQuality(String roomName, UTDQualityReport report) =>
      _c.post('/api/v1/quality', {'room_name': roomName, ...report.toJson()});

  // ── 1:1 call history (Bearer) ──

  /// Fetch a single call by id.
  Future<UTDCall> getCall(String callId) async => UTDCall.fromJson(await _c.get('/api/v1/calls/$callId'));

  /// List call history (paginated raw response: `{data, pagination}`).
  Future<Map<String, dynamic>> listCalls({int? page, int? perPage}) =>
      _c.get('/api/v1/calls', query: {if (page != null) 'page': page, if (perPage != null) 'per_page': perPage});
}
