import '../audio/device_audio_profile.dart';
import 'parsing.dart';
import 'stream_type.dart';

/// Result of a room token mint (`POST /api/v1/token`). Carries everything
/// needed to both join the media room and make subsequent privileged calls.
class UTDTokenResponse {
  const UTDTokenResponse({
    required this.token,
    required this.url,
    required this.roomName,
    required this.userToken,
    this.wsUrl,
    this.userTokenExpiresIn,
    this.audioProfile,
    this.audioProfileIsEmpty = false,
  });

  /// The media engine JWT passed to `Room.connect`.
  final String token;

  /// The media engine WebSocket URL to connect to.
  final String url;

  /// The (un-prefixed) room name the engine resolved/created.
  final String roomName;

  /// The engine bearer (HMAC `user_token`) used for all privileged
  /// REST/moderation calls on this session.
  final String userToken;

  /// The engine signalling WebSocket URL, when the engine provided one.
  final String? wsUrl;

  /// Lifetime of [userToken] in SECONDS (engine `user_token_expires_in`), or null
  /// when the engine did not send it. The SDK renews the token ahead of this.
  final int? userTokenExpiresIn;

  /// The audio settings the engine chose for this device (`audio_profile`), or null from an engine that does not send them. Apply
  /// it BEFORE the first dial of the process with `UTDAudioMode.applyDeviceProfile`: the audio engine is built once.
  final UTDDeviceAudioProfile? audioProfile;

  /// The answer carried an `audio_profile` that is empty (`{}`): the server says there is nothing to lock. An answer with no `audio_profile` at all is not this.
  final bool audioProfileIsEmpty;

  /// Whether [token] and [url] are both present — i.e. the response is usable
  /// for a `Room.connect`. An empty pair indicates a malformed mint.
  bool get isUsable => token.isNotEmpty && url.isNotEmpty;

  factory UTDTokenResponse.fromJson(Map<String, dynamic> j) => UTDTokenResponse(
    token: (j['token'] ?? '') as String,
    url: (j['url'] ?? j['ws_url'] ?? '') as String,
    roomName: (j['room_name'] ?? j['roomName'] ?? '') as String,
    userToken: (j['user_token'] ?? j['userToken'] ?? '') as String,
    wsUrl: stringOrNull(j['ws_url'] ?? j['wsUrl']),
    userTokenExpiresIn: _lifetime(j['user_token_expires_in'] ?? j['userTokenExpiresIn']),
    audioProfile: UTDDeviceAudioProfile.tryParse(j['audio_profile']),
    audioProfileIsEmpty: j['audio_profile'] is Map && (j['audio_profile'] as Map).isEmpty,
  );

  static int? _lifetime(Object? v) {
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v);
    return null;
  }
}

/// What the SDK needs your server to mint, handed to your [UTDTokenProvider]. The token comes from ONE place: your own server, which
/// holds the project secret. The SDK never mints on its own and holds no credential that could.
///
/// Send the engine's `POST /api/v1/token` (or, for a session request, `POST /api/v1/auth/session`) with your `X-App-Secret`, from your
/// server; [enginePath] names the route. [toTokenBody] and [toSessionBody] are written by the device: copy to the engine only the
/// fields you allow (the room, the seats, the device facts), and set on your server who this user is, the name, the picture, the role,
/// the room's owner, `attributes` and `metadata`. The engine reads `user_id` before `identity`, so a body forwarded as it is could name
/// another user. Answer with the engine's JSON. See `doc/upgrade-0.5.0-token-provider.md`.
class UTDTokenRequest {
  const UTDTokenRequest({
    required this.identity,
    this.roomName,
    this.type,
    this.name,
    this.role,
    this.roomOwnerId,
    this.deviceId,
    this.metadata,
    this.attributes,
    this.seatCount,
    this.seatMode,
    this.hostSeat,
    this.modeId,
    this.rejoin = false,
    this.joinOnly = false,
    this.device = const <String, dynamic>{},
  }) : assert(roomName == null || type != null, 'a room request needs a type');

  /// A room-less request for a per-user session (renewal of the user token, and the bearer of 1:1 calls).
  const UTDTokenRequest.session({required this.identity, this.name, this.deviceId, this.device = const <String, dynamic>{}})
    : roomName = null,
      type = null,
      role = null,
      roomOwnerId = null,
      metadata = null,
      attributes = null,
      seatCount = null,
      seatMode = null,
      hostSeat = null,
      modeId = null,
      rejoin = false,
      joinOnly = false;

  final String identity;

  /// The room to join; null for a session request ([isSession]).
  final String? roomName;
  final UTDStreamType? type;
  final String? name;
  final String? role;
  final String? roomOwnerId;
  final String? deviceId;
  final Map<String, dynamic>? metadata;
  final Map<String, String>? attributes;
  final int? seatCount;
  final String? seatMode;
  final int? hostSeat;
  final String? modeId;

  /// True for the mint of a redial after a drop. Send `X-UTD-Reason: rejoin` to the engine on it ([engineHeaders]).
  final bool rejoin;

  /// A guest redial must not recreate a closed room ([toTokenBody] carries `join_only`).
  final bool joinOnly;

  /// Device facts the SDK collected (`device_id`, `device_model`, `os`, ...). Already inside the bodies below.
  final Map<String, dynamic> device;

  bool get isSession => roomName == null;

  /// The engine route this request is for.
  String get enginePath => isSession ? '/api/v1/auth/session' : '/api/v1/token';

  /// Headers to add to the engine call (`X-UTD-Reason: rejoin` on a redial).
  Map<String, String> get engineHeaders => rejoin ? const {'X-UTD-Reason': 'rejoin'} : const {};

  UTDTokenRequest copyWith({bool? rejoin, bool? joinOnly, Map<String, dynamic>? device}) => UTDTokenRequest(
    identity: identity,
    roomName: roomName,
    type: type,
    name: name,
    role: role,
    roomOwnerId: roomOwnerId,
    deviceId: deviceId,
    metadata: metadata,
    attributes: attributes,
    seatCount: seatCount,
    seatMode: seatMode,
    hostSeat: hostSeat,
    modeId: modeId,
    rejoin: rejoin ?? this.rejoin,
    joinOnly: joinOnly ?? this.joinOnly,
    device: device ?? this.device,
  );

  /// The body of `POST /api/v1/token` (a room request) or `POST /api/v1/auth/session` (a session request).
  Map<String, dynamic> toEngineBody() => isSession ? toSessionBody() : toTokenBody();

  /// The body of `POST /api/v1/token`.
  Map<String, dynamic> toTokenBody() => {
    'identity': identity,
    'room_name': roomName,
    'type': type!.wire,
    if (name != null) 'name': name,
    if (role != null) 'role': role,
    if (roomOwnerId != null) 'room_owner_id': roomOwnerId,
    ...device,
    if (metadata != null) 'metadata': metadata,
    if (attributes != null) 'attributes': attributes,
    if (seatCount != null) 'seat_count': seatCount,
    if (seatMode != null) 'seat_mode': seatMode,
    if (hostSeat != null) 'host_seat': hostSeat,
    if (modeId != null) 'mode_id': modeId,
    if (joinOnly) 'join_only': true,
  };

  /// The body of `POST /api/v1/auth/session`.
  Map<String, dynamic> toSessionBody() => {'identity': identity, if (name != null) 'name': name, ...device};

  /// JSON for the call from the device to YOUR server (`jsonEncode(request.toJson())`): `kind` ('room' or 'session'), `rejoin`, the
  /// engine `path` and the engine `body` ready to forward to it.
  Map<String, dynamic> toJson() => {
    'kind': isSession ? 'session' : 'room',
    'rejoin': rejoin,
    'path': enginePath,
    'body': toEngineBody(),
  };
}

/// Your server's answer source: the ONLY way the SDK and the kits get a token. Given what the SDK needs ([UTDTokenRequest]) it returns
/// the engine's answer (the JSON of `POST /api/v1/token`, or of `POST /api/v1/auth/session` for [UTDTokenRequest.isSession], as a
/// [UTDTokenResponse]). It runs on every join, every redial and every renewal. Throw to refuse; the SDK retries nothing on its own.
typedef UTDTokenProvider = Future<UTDTokenResponse> Function(UTDTokenRequest request);
