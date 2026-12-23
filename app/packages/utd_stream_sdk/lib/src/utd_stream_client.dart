import 'package:flutter/foundation.dart' show visibleForTesting;

import 'api/utd_api.dart';
import 'api/utd_api_client.dart';
import 'core/reconnect_schedule.dart';
import 'core/rejoin_coordinator.dart' show utdIsTerminalRejoinError;
import 'core/utd_room.dart';
import 'video/video_options.dart';
import 'audio/audio_mode.dart';
import 'foreground/foreground_service.dart';
import 'quality/quality_reporter.dart';
import 'models.dart';
import 'session/utd_audio_room_session.dart';
import 'session/utd_call_session.dart';
import 'session/utd_live_stream_session.dart';
import 'signal/utd_signal_client.dart';

/// Entry point of the headless UTD Stream SDK. One instance per signed-in user. Holds your app id (a public identifier) and the
/// [UTDTokenProvider] that asks YOUR server for every token, and produces logic-only sessions for each of the four product types.
/// The token comes from your server only: the SDK holds no key that could mint one.
///
/// ```dart
/// final client = UTDStreamClient(
///   appId: '123',
///   tokenProvider: (request) async => UTDTokenResponse.fromJson(await myBackend.mint(request.toJson())),
/// );
/// // rooms:
/// final room = await client.joinAudioRoom(identity: 'u1', roomName: 'lobby', asHost: true);
/// final live = await client.joinLiveStream(identity: 'u1', roomName: 'show', asHost: true);
/// await live.goLive();
/// // 1:1 calls (mint a bearer first, then start/accept):
/// await client.authenticate(identity: 'u1'); // asks your server for a session
/// final call = client.callSession(UTDStreamType.videoCall);
/// await call.start(calleeIdentity: 'u2');
/// ```
class UTDStreamClient {
  UTDStreamClient._(this._client, this.tokenProvider, this._reconnectSchedule, this._qualityReports, this._foregroundService)
    : _api = UTDApi(_client);

  /// Build a client from your app id and the [tokenProvider] that asks your server for tokens. The provider is required: without
  /// one nothing can join, so it is refused here, not at the first join.
  factory UTDStreamClient({
    required String appId,
    required UTDTokenProvider tokenProvider,
    String baseUrl = UTDApiClient.defaultBaseUrl,
    UTDReconnectSchedule reconnectSchedule = const UTDReconnectSchedule(),
    UTDQualityConfig qualityReports = const UTDQualityConfig(),
    UTDForegroundServiceConfig foregroundService = UTDForegroundServiceConfig.enabledDefault,
  }) {
    if (appId.trim().isEmpty) throw ArgumentError.value(appId, 'appId', 'must not be empty');
    return UTDStreamClient._(
      UTDApiClient(appId: appId, baseUrl: baseUrl),
      tokenProvider,
      reconnectSchedule,
      qualityReports,
      foregroundService,
    );
  }

  /// Asks your server for every token this client uses (joins, redials, renewals).
  final UTDTokenProvider tokenProvider;

  /// Whether and how often the sessions of this client report audio quality to the engine.
  /// Pass [UTDQualityConfig.disabled] to turn the telemetry off.
  final UTDQualityConfig _qualityReports;

  /// The reconnection table every session of this client follows. Pass
  /// [UTDReconnectSchedule.disabled] to get the 0.3.x behavior back (no redial,
  /// `disconnected` when the media engine gives up, force-exit after 60 s).
  final UTDReconnectSchedule _reconnectSchedule;

  /// The foreground service of the audio rooms of this client (on by default; [UTDForegroundServiceConfig.disabled] if your app
  /// runs its own, or to change the notification).
  final UTDForegroundServiceConfig _foregroundService;

  final UTDApiClient _client;
  final UTDApi _api;

  String? _identity;
  String? get identity => _identity;

  /// Gets a room-less per-user bearer from YOUR server (a session request through [tokenProvider]) and attaches it for privileged
  /// calls. Required before starting/accepting 1:1 calls (rooms get their own bearer on join). Returns the user_token.
  Future<String> authenticate({required String identity, String? name, String? deviceId}) async {
    final res = await _api.requestToken(tokenProvider, UTDTokenRequest.session(identity: identity, name: name, deviceId: deviceId));
    _client.setBearer(res.userToken);
    _identity = identity;
    return res.userToken;
  }

  /// Adopts a session minted OUTSIDE this client — the server-signed pattern
  /// where your backend calls `POST /api/v1/auth/session` with `X-App-Secret`
  /// and a verified identity, then hands the resulting `user_token` to the app.
  /// Attaches the bearer for privileged calls exactly like [authenticate].
  void adoptSession({required String userToken, required String identity}) {
    if (userToken.isEmpty) {
      throw ArgumentError.value(userToken, 'userToken', 'must not be empty');
    }
    _client.setBearer(userToken);
    _identity = identity;
  }

  /// Create a 1:1 call session (audio or video). Call [authenticate] first. The session's `start`
  /// (caller) / `accept` (callee) drives the call lifecycle and joins the media room.
  UTDCallSession callSession(UTDStreamType type) {
    assert(type.isCall, 'callSession expects audio_call or video_call');
    // Runtime guard (not just an assert): calls need the bearer minted by
    // authenticate(), and the contract must hold in release builds too.
    if (_client.bearer == null) {
      throw StateError('Call authenticate() before creating a call session');
    }
    return UTDCallSession(api: _api, type: type);
  }

  /// Join a live stream. Host publishes A/V via `goLive()`; viewers subscribe and may `requestStage()`.
  ///
  /// [videoOptions] (opt-in, see [UTDVideoOptions]) gives the session's [UTDRoom] the video options of a live stream (the quality tier, the camera, the processor). Without it the room is what it was in 0.7.0.
  Future<UTDLiveStreamSession> joinLiveStream({
    required String identity,
    required String roomName,
    bool asHost = false,
    String? name,
    String? deviceId,
    UTDVideoOptions? videoOptions,
  }) async {
    final request = UTDTokenRequest(
      identity: identity,
      roomName: roomName,
      type: UTDStreamType.liveStream,
      name: name,
      role: asHost ? 'host' : 'audience',
      roomOwnerId: asHost ? identity : null,
      deviceId: deviceId,
    );
    final res = await requestLiveToken(request);
    return joinLiveStreamWithToken(res, identity: identity, asHost: asHost, deviceId: deviceId, request: request, videoOptions: videoOptions);
  }

  /// The waits before [tokenProvider] is asked again when a live stream join could not get its token: a failed ask is asked again after
  /// each of them (two retries), then the provider's own error reaches the app. The app does not add retries of its own.
  static const List<Duration> tokenRetryDelays = [Duration(milliseconds: 400), Duration(milliseconds: 1200)];

  /// Asks [tokenProvider] for the token of a live stream join, again after each of [tokenRetryDelays] when it fails. A final answer of
  /// the engine (a ban, a suspended project, a room that does not exist) and a [StateError] (the app has no way to mint) are not asked
  /// again, and neither is anything after [dispose]. Test seam: the join itself needs the media engine.
  @visibleForTesting
  Future<UTDTokenResponse> requestLiveToken(UTDTokenRequest request) async {
    for (var attempt = 0;; attempt++) {
      try {
        return await _api.requestToken(tokenProvider, request);
      } catch (e) {
        if (e is StateError || utdIsTerminalRejoinError(e) || _disposed || attempt >= tokenRetryDelays.length) rethrow;
        await Future<void>.delayed(tokenRetryDelays[attempt]);
        // The client can be disposed while the retry waits: do not ask the developer's server again for a client that is gone.
        if (_disposed) rethrow;
      }
    }
  }

  /// Test seam: how the media room of a live stream is dialed (the default is `room.connect(url, token)`). Do not set it.
  @visibleForTesting
  Future<void> Function(UTDRoom room, String url, String token)? connectLiveRoom;

  /// Join a live stream with a token minted OUTSIDE this client — the
  /// server-signed pattern where your backend calls `POST /api/v1/token` with
  /// `X-App-Secret` and a verified identity, then hands the response to the
  /// app as a [UTDTokenResponse]. Applies the per-user bearer for privileged
  /// calls and connects the media room, exactly like [joinLiveStream] does
  /// after its own mint.
  ///
  /// [request] is the request that token was minted for (room, type, role, owner, seats): redials and renewals ask your server
  /// through [tokenProvider] with it, on the published schedule. It is required: a session that could not redial would drop for
  /// good. Build it like [joinLiveStream] / [joinAudioRoom] do.
  ///
  /// [videoOptions]: see [joinLiveStream].
  Future<UTDLiveStreamSession> joinLiveStreamWithToken(
    UTDTokenResponse res, {
    required String identity,
    bool asHost = false,
    required UTDTokenRequest request,
    UTDReconnectSchedule? reconnectSchedule,
    String? deviceId,
    UTDVideoOptions? videoOptions,
  }) async {
    _client.setBearer(res.userToken);
    _identity = identity;
    // The audio engine is built once, at the first dial: the settings the engine chose for this handset must reach it before.
    UTDAudioMode.applyDeviceProfile(res.audioProfile, explicitlyEmpty: res.audioProfileIsEmpty);
    final session = UTDLiveStreamSession(
      api: _api,
      roomName: res.roomName,
      isHost: asHost,
      reconnectSchedule: reconnectSchedule ?? _reconnectSchedule,
      videoOptions: videoOptions,
    );
    if (deviceId != null) session.room.mintedDeviceId = deviceId;
    session.enableRecovery(
      identity: identity,
      tokenProvider: tokenProvider,
      rejoinRequest: request.copyWith(rejoin: true, joinOnly: !asHost),
      userTokenExpiresIn: res.userTokenExpiresIn,
      deviceId: deviceId,
    );
    await (connectLiveRoom ?? (room, url, token) => room.connect(url, token))(session.room, res.url, res.token);
    session.startQualityReports(roomName: res.roomName, identity: identity, config: _qualityReports);
    return session;
  }

  /// Join an audio room. Host may seed the seat grid via [seatCount]/[seatMode]; speakers take seats.
  Future<UTDAudioRoomSession> joinAudioRoom({
    required String identity,
    required String roomName,
    bool asHost = false,
    String? name,
    String? deviceId,
    int? seatCount,
    String? seatMode,
  }) async {
    final request = UTDTokenRequest(
      identity: identity,
      roomName: roomName,
      type: UTDStreamType.audioRoom,
      name: name,
      role: asHost ? 'host' : 'audience',
      roomOwnerId: asHost ? identity : null,
      deviceId: deviceId,
      seatCount: asHost ? seatCount : null,
      seatMode: asHost ? seatMode : null,
    );
    final res = await _api.requestToken(tokenProvider, request);
    return joinAudioRoomWithToken(res, identity: identity, asHost: asHost, deviceId: deviceId, request: request);
  }

  /// Join an audio room with a token minted OUTSIDE this client — the
  /// server-signed pattern where your backend calls `POST /api/v1/token` with
  /// `X-App-Secret` and a verified identity, then hands the response to the
  /// app as a [UTDTokenResponse]. Applies the per-user bearer for privileged
  /// calls and connects the media room, exactly like [joinAudioRoom] does
  /// after its own mint.
  ///
  /// [request] is the request that token was minted for (room, type, role, owner, seats): redials and renewals ask your server
  /// through [tokenProvider] with it, on the published schedule. It is required: a session that could not redial would drop for
  /// good. Build it like [joinLiveStream] / [joinAudioRoom] do.
  Future<UTDAudioRoomSession> joinAudioRoomWithToken(
    UTDTokenResponse res, {
    required String identity,
    bool asHost = false,
    required UTDTokenRequest request,
    UTDReconnectSchedule? reconnectSchedule,
    String? deviceId,
  }) async {
    _client.setBearer(res.userToken);
    _identity = identity;
    // The audio engine is built once, at the first dial: the settings the engine chose for this handset must reach it before.
    UTDAudioMode.applyDeviceProfile(res.audioProfile, explicitlyEmpty: res.audioProfileIsEmpty);
    final session = UTDAudioRoomSession(
      api: _api,
      roomName: res.roomName,
      isHost: asHost,
      reconnectSchedule: reconnectSchedule ?? _reconnectSchedule,
      foregroundService: _foregroundService,
    );
    if (deviceId != null) session.room.mintedDeviceId = deviceId;
    session.enableRecovery(
      identity: identity,
      tokenProvider: tokenProvider,
      rejoinRequest: request.copyWith(rejoin: true, joinOnly: !asHost),
      userTokenExpiresIn: res.userTokenExpiresIn,
      deviceId: deviceId,
    );
    await session.room.connect(res.url, res.token);
    session.startQualityReports(roomName: res.roomName, identity: identity, config: _qualityReports);
    return session;
  }

  /// Fetch a single call by id (history). Requires [authenticate] first.
  Future<UTDCall> getCall(String callId) => _api.getCall(callId);

  /// List the signed-in user's call history (paginated raw `{data, pagination}`).
  /// Requires [authenticate] first.
  Future<Map<String, dynamic>> listCalls({int? page, int? perPage}) => _api.listCalls(page: page, perPage: perPage);

  /// Create a realtime signalling client (presence, incoming-call push, chat).
  ///
  /// Because `POST /api/v1/signal/token` requires the project server secret, the
  /// SDK cannot mint the token itself: pass a [credentialsProvider] backed by
  /// your server (it returns the engine's `{token, url}`). The provider is
  /// invoked on every (re)connect so an expired token is refreshed transparently.
  UTDSignalClient signalClient({
    required Future<UTDSignalCredentials> Function() credentialsProvider,
    bool autoReconnect = true,
  }) => UTDSignalClient(credentialsProvider: credentialsProvider, autoReconnect: autoReconnect);

  bool _disposed = false;

  /// Release the underlying HTTP pools. Dispose sessions and signal clients
  /// separately.
  void dispose() {
    _disposed = true;
    _client.close();
  }
}
