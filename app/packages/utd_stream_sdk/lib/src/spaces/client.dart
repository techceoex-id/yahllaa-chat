import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'join.dart';
import 'transport.dart';
import 'url_policy.dart';
import 'wire.dart';
import 'world.dart';

/// Where the client is.
enum CityState {
  /// Not started, or stopped.
  idle,

  /// Asking your server for a token.
  joining,

  /// The WebSocket is open and HELLO is sent; waiting for WELCOME.
  connecting,

  /// WELCOME received: INPUT goes out and the world is live.
  playing,

  /// Waiting before the next try (back-off, a rate limit, a cooldown).
  waiting,

  /// Over. See [UTDCityClient.endReason]; some endings can be resumed by the user ([UTDCityClient.resume]).
  ended,
}

/// Why the client stopped for good (until the user acts).
enum CityEndReason {
  /// [UTDCityClient.stop] was called.
  stopped,

  /// KICK 10: the user did nothing for `afk_s` seconds. Show "you were away"; reconnect only when the user acts ([UTDCityClient.resume]).
  afk,

  /// KICK 9 (replaced): the same user joined elsewhere, or was banned. The session is over.
  replaced,

  /// KICK 11: this kit and the shard do not speak the same protocol. Do not retry; ask the user to update the app.
  updateRequired,

  /// KICK 1, 3, 4, 6: the shard saw replayed, oversized, invalid or badly started messages. A bug or a cheat: no retry loop.
  protocolViolation,

  /// The engine refused the join for good (403: `city_disabled`, `banned`).
  refused,

  /// KICK 13: the service of the project is suspended and every session was ended at once. Show "the service is suspended" and do not
  /// reconnect: a new join is refused until the project is active again. The cause is never in the message. Added in 0.11.0: a `switch`
  /// over this enum that has no default must add the case.
  serviceSuspended,
}

/// What the client does after a KICK.
class KickAction {
  const KickAction.end(this.endReason)
      : retry = false,
        minWait = Duration.zero,
        growing = false;
  const KickAction.retry({this.minWait = const Duration(seconds: 2), this.growing = true})
      : retry = true,
        endReason = null;
  final bool retry;
  final CityEndReason? endReason;

  /// The first wait before the new join; later ones grow ([growing]) with each consecutive refusal.
  final Duration minWait;
  final bool growing;
}

/// The rules of `PROTOCOL.md` for each KICK reason.
KickAction kickAction(int reason) {
  switch (KickReason.known(reason)) {
    case KickReason.travelled:
      // the player travelled to another city: this session is over and the shard is not to be asked again (only a client that says caps bit4 is sent this; the kit does not yet)
      return const KickAction.end(CityEndReason.stopped);
    case KickReason.suspended:
      return const KickAction.end(CityEndReason.serviceSuspended);
    case KickReason.afk:
      return const KickAction.end(CityEndReason.afk);
    case KickReason.replaced:
      return const KickAction.end(CityEndReason.replaced);
    case KickReason.unsupportedProtocol:
      return const KickAction.end(CityEndReason.updateRequired);
    case KickReason.replay:
    case KickReason.size:
    case KickReason.violations:
    case KickReason.badHello:
      return const KickAction.end(CityEndReason.protocolViolation);
    case KickReason.rate:
      return const KickAction.retry(minWait: Duration(minutes: 1), growing: false);
    case KickReason.cooldown:
      // The cooldown is up to 10 minutes and the shard does not say how much is left: start at 30 s and double, up to 10 minutes.
      return const KickAction.retry(minWait: Duration(seconds: 30));
    default: // 5 (server), 8 (full) and anything unknown (counted as 5)
      return const KickAction.retry();
  }
}

sealed class CityEvent {
  const CityEvent();
}

/// WELCOME arrived: the connection is live. [attempt] is 0 for the first connection of a run.
class CityConnected extends CityEvent {
  const CityConnected(this.welcome, this.reconnect, {this.travelled = false});
  final WireWelcome welcome;
  final bool reconnect;

  /// True when this connection is the arrival of a [UTDCityClient.travel] or a [UTDCityClient.switchInstance] (the map may be another one: see [welcome]'s `mapVersion`).
  final bool travelled;
}

/// The shard refused an INPUT and put the user at ([x], [y]) metres. The client has moved its own position there too.
class CityCorrected extends CityEvent {
  const CityCorrected({required this.seq, required this.x, required this.y, required this.reason});
  final int seq;
  final double x, y;
  final int reason;
}

class CityKicked extends CityEvent {
  const CityKicked(this.reason, this.action);
  final int reason;
  final KickAction action;
}

/// Where the user is changed: [building] is the id of the building he is in, null when he is on the street; [room] is the room inside it (`''` when the building has none). From `ZONE`, `ENTER_OK`, `ROOM_OK` and `EXIT_OK`.
class CityZoneChanged extends CityEvent {
  const CityZoneChanged(this.building, {this.room = ''});
  final String? building;
  final String room;
}

/// EVENT 12: the instance the player is in (a copy of the city), the people in it ([ccu]) and its cap (0 = no limit). Sent after every WELCOME.
class CityInstanceChanged extends CityEvent {
  const CityInstanceChanged({required this.instance, required this.ccu, required this.cap});
  final int instance, ccu, cap;
}

/// TRAVEL_OK (or the answer of SWITCH_INSTANCE) came: the client closes this connection and opens the new one by itself. The world is empty until the new WELCOME
/// ([CityConnected] with `travelled: true`).
class CityTravelling extends CityEvent {
  const CityTravelling(this.city);
  final String city;
}

/// The client refused to open an address the shard sent (the `ws_url` of `TRAVEL_OK`, or the `url` of a voice plan, see [CityUrlPolicy]). It holds no token: [url] is the address, [reason] says why.
class CityUntrustedAddress extends CityEvent {
  const CityUntrustedAddress(this.what, this.url, this.reason);

  /// `travel` or `voice`.
  final String what;
  final String url;
  final String reason;

  @override
  String toString() => 'CityUntrustedAddress($what, $url: $reason)';
}

/// The shard says there is no voice for the user now (EVENT 9): the voice is shut until a plan with rooms comes. [CityVoice] closes everything and tells the app.
class CityVoiceUnavailableNotice extends CityEvent {
  const CityVoiceUnavailableNotice();
}

/// What came of [UTDCityClient.enterBuilding] / [UTDCityClient.exitBuilding].
sealed class CityBuildingResult {
  const CityBuildingResult();
}

/// The user is inside [building] now, at ([x], [y]) metres; [role] and [title] are the owner's answer (`guest` for a public building).
class CityEntered extends CityBuildingResult {
  const CityEntered({required this.building, required this.role, required this.title, required this.x, required this.y, this.room = ''});
  final String building, role, title;
  final double x, y;

  /// The room the user appears in (`''` for a building without rooms).
  final String room;
}

/// The user is on the street again, at ([x], [y]) metres.
class CityExited extends CityBuildingResult {
  const CityExited({required this.x, required this.y});
  final double x, y;
}

enum CityBuildingRefusal {
  /// BUILDING_CLOSED: see [CityBuildingRefused.reason] ([ClosedReason]).
  closed,

  /// BUILDING_FULL: see [CityBuildingRefused.capacity].
  full,

  /// The place where the user would stand is crowded: try again in a moment.
  tileFull,

  /// Too many requests, or the owner's server is being protected: try again after [CityBuildingRefused.retryAfterSeconds].
  busy,

  /// EXIT from the street.
  notInBuilding,

  /// Not connected (the client is not playing).
  notPlaying,

  /// No answer within the time (5 s): ask again.
  timeout,

  /// The connection was lost while waiting.
  lost,

  /// The shard sent an address for the travel that [UTDCityClient.urlPolicy] does not allow (not `wss`, or not a host of yours): the client did not open it and joins again through your server.
  untrustedAddress,
}

class CityBuildingRefused extends CityBuildingResult {
  const CityBuildingRefused(this.kind, {this.reason, this.capacity, this.retryAfterSeconds});
  final CityBuildingRefusal kind;
  final int? reason, capacity, retryAfterSeconds;
}

/// What came of [UTDCityClient.moveRoom], [UTDCityClient.travel] and [UTDCityClient.switchInstance] (a result of its own: the answers of `enterBuilding` and `exitBuilding` keep theirs).
sealed class CityMoveResult {
  const CityMoveResult();
}

/// The user is in [room] now, at ([x], [y]) metres (the door's spawn); [title] is the owner's answer.
class CityRoomMoved extends CityMoveResult {
  const CityRoomMoved({required this.room, required this.title, required this.x, required this.y});
  final String room, title;
  final double x, y;
}

/// `travel` or `switchInstance` worked: the client closed the old connection and is connected to the new one ([UTDCityClient.cityId] is [city] now). The user stands where the new shard placed him.
class CityArrived extends CityMoveResult {
  const CityArrived({required this.city, required this.mapVersion});
  final String city;
  final int mapVersion;
}

/// The same kinds of refusal as for the buildings: `closed` with its [reason] ([ClosedReason]), `full` with the [capacity], `tileFull`, `busy` with [retryAfterSeconds], `notInBuilding`,
/// `notPlaying`, `timeout` and `lost` (the connection was lost, also while travelling: the client then joins again by itself). A bad argument (a door outside 0 to 255, a gate that is not an id, an instance outside 0 to 65535) is an [ArgumentError], as for `enterBuilding`.
class CityMoveRefused extends CityMoveResult {
  const CityMoveRefused(this.kind, {this.reason, this.capacity, this.retryAfterSeconds});
  final CityBuildingRefusal kind;
  final int? reason, capacity, retryAfterSeconds;
}

/// A voice plan to apply (see [CityVoice]). The client already dropped a plan whose epoch is not higher than the last one of THIS connection.
class CityVoicePlan extends CityEvent {
  const CityVoicePlan(this.plan);
  final WireVoicePlan plan;

  /// The plan holds the tokens of the rooms: [WireVoicePlan.toString] leaves them out, and so does this.
  @override
  String toString() => 'CityVoicePlan($plan)';
}

/// The connection is lost or refused and the client will try again in [wait].
class CityReconnecting extends CityEvent {
  const CityReconnecting(this.attempt, this.wait, this.cause);
  final int attempt;
  final Duration wait;
  final String cause;
}

class CityEnded extends CityEvent {
  const CityEnded(this.reason, {this.kick, this.joinError});
  final CityEndReason reason;
  final int? kick;
  final CityJoinException? joinError;

  /// True when only the user can start it again (call [UTDCityClient.resume]).
  bool get needsUserAction => reason == CityEndReason.afk;
}

/// The client of a UTD Stream city shard: join through YOUR server, the WebSocket, HELLO/WELCOME, INPUT at 10 Hz, CORRECT, KICK, reconnect with
/// a NEW token each time, and the world around the user ([world]).
class UTDCityClient {
  UTDCityClient({
    required this.tokenProvider,
    required String cityId,
    this.deviceId,
    int profileRef = 0,
    CityTransport? transport,
    Duration Function()? now,
    this.isActive,
    this.clientVersion = 'utd_stream_sdk-spaces/0.8.0',
    int caps = 0,
    bool voice = false,
    this.inputInterval = const Duration(milliseconds: 100),
    this.welcomeTimeout = const Duration(seconds: 5),
    this.stableAfter = const Duration(seconds: 30),
    bool rooms = true,
    bool windows = false,
    this.supportsInstances = true,
    this.urlPolicy = const CityUrlPolicy(),
  })  : transport = transport ?? const WebSocketCityTransport(),
        caps = (voice ? caps | WireCaps.voice | WireCaps.blockedPlans : caps) | WireCaps.profileRef | (rooms ? WireCaps.roomsAndTravel : 0) | (windows ? WireCaps.windows : 0),
        _cityId = cityId,
        profileRef = CityJoinRequest.checkProfileRef(profileRef),
        _now = now ?? _stopwatchClock() {
    world = CityWorld(now: _now);
  }

  static Duration Function() _stopwatchClock() {
    final sw = Stopwatch()..start();
    return () => sw.elapsed;
  }

  final CityTokenProvider tokenProvider;
  String _cityId;

  /// The city the client is in. It changes when a [travel] arrives: a reconnect then asks your server for a join to the NEW city.
  String get cityId => _cityId;
  final String? deviceId;

  /// The avatar of this player in YOUR avatar catalogue (an index into a small catalogue of yours, 0 to 65535, NOT a user id; 0 = none, the default avatar): it goes into every join request ([CityJoinRequest.profileRef])
  /// for your token provider to pass to `city/join`, and every other player sees it as [CityEntity.profileRef].
  final int profileRef;
  final CityTransport transport;
  final Duration Function() _now;

  /// Which addresses the client opens when the SHARD sends one (the `ws_url` of `TRAVEL_OK`): `wss` only, under the domain of the address your server gave at the join or one of
  /// [CityUrlPolicy.allowedHosts] (`*.udt-stream.com` by default). An address that is not is refused ([CityBuildingRefusal.untrustedAddress], [CityUntrustedAddress]). Give the same policy to [CityVoice].
  final CityUrlPolicy urlPolicy;

  /// The address your server gave at the last join (`CityJoin.wsUrl`): the domain the shard's own addresses are judged against. Null before the first join.
  String? get joinWsUrl => _joinWsUrl;
  String? _joinWsUrl;

  /// True while the user is doing something the shard cannot see: touching the screen, or the local voice activity detection says he is
  /// speaking. It sets the `active` bit of INPUT, so somebody standing still in a cafe, talking, is not kicked as AFK.
  final bool Function()? isActive;
  final String clientVersion;

  /// HELLO capability bits ([WireCaps]). `windows: true` in the constructor adds bit 6 (people seen through the window of a room, see [CityEntity.isViaWindow]); it is off by default,
  /// so an app that does not draw them is never shown one.
  final int caps;

  /// Plans of the voice (VOICE_PLAN) with an epoch higher than the last one applied on this connection; the epoch starts again at 1 on every
  /// connection (a reconnect, a new token).
  Stream<WireVoicePlan> get voicePlans => _plans.stream;
  final _plans = StreamController<WireVoicePlan>.broadcast();
  int _lastEpoch = 0;
  final Duration inputInterval, welcomeTimeout, stableAfter;

  late final CityWorld world;

  /// Every spawn and every change of the entities around the user (see [CityWorld.sample] for the interpolated view).
  Stream<CityEntity> get entities => world.updates;

  final _events = StreamController<CityEvent>.broadcast();
  Stream<CityEvent> get events => _events.stream;

  CityState _state = CityState.idle;
  CityState get state => _state;
  CityEndReason? endReason;

  WireWelcome? _welcome;
  WireWelcome? get welcome => _welcome;

  /// Own position in metres (the app moves the user with [moveTo]; a CORRECT moves it back).
  double x = 0, y = 0;
  int dir = 0, anim = 0;
  bool _positioned = false;
  bool _everConnected = false;

  int _seq = 0;
  int _req = 0;
  final Map<int, Completer<WireEvent>> _pending = {};

  /// The MOVE_ROOM, TRAVEL or SWITCH_INSTANCE in the air (one at a time, and never together with an ENTER or an EXIT).
  _Move? _move;
  bool _travelling = false;
  CityJoin? _travelJoin;
  void Function(_Outcome)? _finishSession;
  int _joinInstance = 0;
  int _nextInstance = 0;
  int _instanceFullRun = 0;
  static const int _maxInstanceFullRetries = 5;

  /// Asks for instances in every join (`supports_instances`). True by default: the kit knows the room-name grammar and EVENT 12.
  final bool supportsInstances;

  /// The building the user is in (null: on the street), from the shard's `ZONE`, `ENTER_OK` and `EXIT_OK`.
  String? zone;

  /// The room the user is in inside that building (`''` when the building has none, or on the street), from `ZONE`, `ENTER_OK` and `ROOM_OK`.
  String room = '';

  /// The instance of the city the user is in (a copy of the street): 1 when the city has no instances. From the answer of `city/join` and EVENT 12.
  int instance = 1;

  /// The people in that instance and its cap (0 = no limit), from EVENT 12 (0 until it arrives).
  int instanceCcu = 0, instanceCap = 0;
  Timer? _inputTimer;
  Duration _lastTouch = const Duration(days: -1);
  CityConnection? _conn;
  bool _stopped = false;
  bool _running = false;
  Completer<void>? _firstSettled;
  int _failures = 0;
  int _kickFailures = 0;
  int _dropped = 0;

  /// Messages from the shard that did not parse and were dropped.
  int get droppedMessages => _dropped;

  void _setState(CityState s) => _state = s;

  /// Starts the client. Completes when the first connection is live ([CityState.playing]) or the client ended.
  Future<void> start() {
    if (_running) return _firstSettled?.future ?? Future.value();
    _stopped = false;
    endReason = null;
    _running = true;
    _firstSettled = Completer<void>();
    unawaited(_loop().whenComplete(() => _running = false));
    return _firstSettled!.future;
  }

  /// The user acted after an AFK ending: join again.
  Future<void> resume() {
    if (_running) return _firstSettled?.future ?? Future.value();
    _failures = 0;
    _kickFailures = 0;
    return start();
  }

  /// Leaves: closes the connection and stops for good.
  Future<void> stop() async {
    _stopped = true;
    _travelling = false;
    _failMove(CityBuildingRefusal.lost);
    _wake?.complete();
    _inputTimer?.cancel();
    final c = _conn;
    if (c != null) _closeQuietly(c);
    _setState(CityState.ended);
    endReason ??= CityEndReason.stopped;
    _settle();
  }

  /// The app moved the user (metres).
  void moveTo(double nx, double ny, {int? dir, int? anim}) {
    x = nx;
    y = ny;
    if (dir != null) this.dir = dir;
    if (anim != null) this.anim = anim;
    _positioned = true;
  }

  int _nextReq() {
    _req = _req >= 0xFFFF ? 1 : _req + 1; // 1 to 65535: a counter that wraps skips 0
    return _req;
  }

  Future<CityBuildingResult> _ask(Uint8List message, int req, Duration timeout) async {
    final c = Completer<WireEvent>();
    _pending[req] = c;
    try {
      _conn!.send(message);
    } catch (_) {
      _pending.remove(req);
      return const CityBuildingRefused(CityBuildingRefusal.lost);
    }
    try {
      final ev = await c.future.timeout(timeout);
      return switch (ev) {
        WireEnterOk() => CityEntered(building: ev.building, role: ev.role, title: ev.title, x: _welcome!.dims.unquant(ev.x), y: _welcome!.dims.unquant(ev.y), room: ev.room ?? ''),
        WireExitOk() => CityExited(x: _welcome!.dims.unquant(ev.x), y: _welcome!.dims.unquant(ev.y)),
        WireBuildingClosed() => CityBuildingRefused(CityBuildingRefusal.closed, reason: ev.reason),
        WireBuildingFull() => CityBuildingRefused(CityBuildingRefusal.full, capacity: ev.capacity),
        WireTileFull() => const CityBuildingRefused(CityBuildingRefusal.tileFull),
        WireBusy() => CityBuildingRefused(CityBuildingRefusal.busy, retryAfterSeconds: ev.retryAfterSeconds),
        WireNotInBuilding() => const CityBuildingRefused(CityBuildingRefusal.notInBuilding),
        _ => const CityBuildingRefused(CityBuildingRefusal.lost),
      };
    } on TimeoutException {
      return const CityBuildingRefused(CityBuildingRefusal.timeout);
    } on StateError {
      return const CityBuildingRefused(CityBuildingRefusal.lost);
    } finally {
      _pending.remove(req);
    }
  }

  /// Asks to go into the building [id] (the user must stand at one of its entrances; the shard decides). One request at a time: a second while one waits is
  /// answered locally with `busy`. The answer is the shard's EVENT with the same `req`, awaited for [timeout] (5 s: the owner's server may take 2 s).
  /// On [CityEntered] the user's own position is already where the shard put him and the prediction restarts there.
  Future<CityBuildingResult> enterBuilding(String id, {Duration timeout = const Duration(seconds: 5)}) {
    if (!isBuildingId(id)) throw ArgumentError.value(id, 'id', 'a building id is 1 to 40 of A-Z a-z 0-9 - _');
    if (_state != CityState.playing || _conn == null) return Future.value(const CityBuildingRefused(CityBuildingRefusal.notPlaying));
    if (_pending.isNotEmpty || _move != null) return Future.value(const CityBuildingRefused(CityBuildingRefusal.busy, retryAfterSeconds: 1));
    final req = _nextReq();
    return _ask(encodeEnterBuilding(WireEnterBuilding(req: req, building: id)), req, timeout);
  }

  /// Asks to go out of the building the user is in.
  Future<CityBuildingResult> exitBuilding({Duration timeout = const Duration(seconds: 5)}) {
    if (_state != CityState.playing || _conn == null) return Future.value(const CityBuildingRefused(CityBuildingRefusal.notPlaying));
    if (_pending.isNotEmpty || _move != null) return Future.value(const CityBuildingRefused(CityBuildingRefusal.busy, retryAfterSeconds: 1));
    final req = _nextReq();
    return _ask(encodeExitBuilding(WireExitBuilding(req)), req, timeout);
  }


  void _setPlace(String? building, String newRoom) {
    if (zone == building && room == newRoom) return;
    zone = building;
    room = newRoom;
    _emit(CityZoneChanged(building, room: newRoom));
  }

  void _onBuildingEvent(WireEvent ev) {
    final dims = _welcome!.dims;
    switch (ev) {
      case WireEnterOk():
        // the shard moved the player: no CORRECT follows, the prediction restarts where he stands now
        x = dims.unquant(ev.x);
        y = dims.unquant(ev.y);
        _positioned = true;
        _setPlace(ev.building, ev.room ?? '');
      case WireExitOk():
        x = dims.unquant(ev.x);
        y = dims.unquant(ev.y);
        _positioned = true;
        _setPlace(null, '');
      case WireRoomOk():
        x = dims.unquant(ev.x);
        y = dims.unquant(ev.y);
        _positioned = true;
        _setPlace(zone, ev.room);
      case WireZone():
        _setPlace(ev.building.isEmpty ? null : ev.building, ev.room ?? '');
      case WireInstance():
        instance = ev.instance;
        instanceCcu = ev.ccu;
        instanceCap = ev.cap;
        _emit(CityInstanceChanged(instance: ev.instance, ccu: ev.ccu, cap: ev.cap));
      case WireVoiceUnavailable():
        _emit(const CityVoiceUnavailableNotice());
      default:
        break;
    }
    final m = _move;
    if (m != null && ev.req != 0 && ev.req == m.req) _answerMove(ev, m);
    final c = _pending[ev.req];
    if (ev.req != 0 && c != null && !c.isCompleted) c.complete(ev);
  }

  /// The answer of the MOVE_ROOM, TRAVEL or SWITCH_INSTANCE in the air.
  void _answerMove(WireEvent ev, _Move m) {
    final dims = _welcome!.dims;
    final CityMoveResult r;
    switch (ev) {
      case WireRoomOk() when m.op == _Op.moveRoom:
        r = CityRoomMoved(room: ev.room, title: ev.title, x: dims.unquant(ev.x), y: dims.unquant(ev.y));
      case WireTravelOk() when m.op != _Op.moveRoom:
        _beginTravel(ev, m); // the request stays open: it is answered when the new WELCOME comes, or refused as `lost` if the new connection cannot be made
        return;
      case WireBuildingClosed():
        r = CityMoveRefused(CityBuildingRefusal.closed, reason: ev.reason);
      case WireBuildingFull():
        r = CityMoveRefused(CityBuildingRefusal.full, capacity: ev.capacity);
      case WireTileFull():
        r = const CityMoveRefused(CityBuildingRefusal.tileFull);
      case WireBusy():
        r = CityMoveRefused(CityBuildingRefusal.busy, retryAfterSeconds: ev.retryAfterSeconds);
      case WireNotInBuilding():
        r = const CityMoveRefused(CityBuildingRefusal.notInBuilding);
      default:
        return;
    }
    _move = null;
    m.timer?.cancel();
    m.done.complete(r);
  }

  /// TRAVEL_OK: the old session is over at the engine. Close this connection and open the new one with the token of the answer.
  void _beginTravel(WireTravelOk ev, _Move m) {
    // the address comes from the shard and the token of the answer goes with it: an address that is not encrypted, or not the owner's, is not opened
    final why = urlPolicy.checkShard(ev.wsUrl, joinUrl: _joinWsUrl);
    if (why != null) {
      _move = null;
      m.timer?.cancel();
      _emit(CityUntrustedAddress('travel', ev.wsUrl, why));
      if (!m.done.isCompleted) m.done.complete(const CityMoveRefused(CityBuildingRefusal.untrustedAddress));
      _finishSession?.call(_Outcome.retry(const Duration(seconds: 1), 'untrusted address in TRAVEL_OK: $why'));
      return;
    }
    final sameCity = ev.city == _cityId;
    _travelling = true;
    m.timer?.cancel();
    _emit(CityTravelling(ev.city));
    world.reset(_welcome!.dims, _welcome!.tickHz);
    zone = null;
    room = '';
    _cityId = ev.city;
    if (!sameCity) {
      _joinInstance = 0;
      instance = 1;
      instanceCcu = 0;
      instanceCap = 0;
    } else if (m.op == _Op.switchInstance) {
      _joinInstance = m.targetInstance;
    }
    _travelJoin = CityJoin(cityToken: ev.cityToken, wsUrl: ev.wsUrl, mapVersion: ev.mapVersion);
    _finishSession?.call(const _Outcome.travel());
  }

  /// Ends the MOVE_ROOM, TRAVEL or SWITCH_INSTANCE in the air with a refusal.
  void _failMove(CityBuildingRefusal kind) {
    final m = _move;
    _move = null;
    m?.timer?.cancel();
    if (m != null && !m.done.isCompleted) m.done.complete(CityMoveRefused(kind));
  }

  Future<CityMoveResult> _askMove(_Op op, Uint8List Function(int req) build, Duration timeout, {int target = 0}) {
    if (_state != CityState.playing || _conn == null) return Future.value(const CityMoveRefused(CityBuildingRefusal.notPlaying));
    if ((caps & WireCaps.roomsAndTravel) == 0) return Future.value(const CityMoveRefused(CityBuildingRefusal.closed, reason: ClosedReason.clientTooOld));
    if (_pending.isNotEmpty || _move != null) return Future.value(const CityMoveRefused(CityBuildingRefusal.busy, retryAfterSeconds: 1));
    final req = _nextReq();
    final m = _Move(req, op, target);
    _move = m;
    try {
      _conn!.send(build(req));
    } catch (_) {
      _move = null;
      return Future.value(const CityMoveRefused(CityBuildingRefusal.lost));
    }
    m.timer = Timer(timeout, () {
      if (identical(_move, m)) {
        _move = null;
        m.done.complete(const CityMoveRefused(CityBuildingRefusal.timeout));
      }
    });
    return m.done.future;
  }

  /// Through the door ([door]: the index in the `doors` of the room the user is in) to the next room of the building. The user must stand at the door; the shard decides. The answer is a
  /// [CityRoomMoved] (the user is already in the new room, at the door's spawn; the voice is the new room's plan, which follows) or a [CityMoveRefused]. The cut of the old room's audio is made
  /// by the server before this answer; the client only applies the plan that follows.
  Future<CityMoveResult> moveRoom(int door, {Duration timeout = const Duration(seconds: 5)}) {
    if (door < 0 || door > 255) throw ArgumentError.value(door, 'door', 'a door is 0 to 255');
    return _askMove(_Op.moveRoom, (req) => encodeMoveRoom(WireMoveRoom(req: req, door: door)), timeout);
  }

  /// To the city that the gate [gate] (of THIS city's map) names. The user must stand at the gate and be on the street. On TRAVEL_OK the client does everything itself: it closes this connection,
  /// opens the new shard with the token of the answer within its 45 s (HELLO; the position comes from the token), and [cityId] becomes the new city, so that a reconnect later asks your server
  /// for a join to it. The future completes with [CityArrived] when the new WELCOME came, or with a [CityMoveRefused] (`lost` when the new connection could not be made: the client then joins the new
  /// city again by the normal path). Events: [CityTravelling], then [CityConnected] with `travelled: true`. The voice of the old city is left at [CityTravelling].
  Future<CityMoveResult> travel(String gate, {Duration timeout = const Duration(seconds: 5)}) {
    if (!isBuildingId(gate)) throw ArgumentError.value(gate, 'gate', 'a gate id is 1 to 40 of A-Z a-z 0-9 - _');
    return _askMove(_Op.travel, (req) => encodeTravel(WireTravel(req: req, gate: gate)), timeout);
  }

  /// To the instance [instance] of this city (0: the placement of the engine). Made as a trip between cities: the same answer, the same new connection. A user inside a building leaves it first (the shard
  /// answers `closed`, reason 5, until he is on the street). One switch every 10 s per user. The reconnects that follow ask your server for that instance ([CityJoinRequest.instance]).
  Future<CityMoveResult> switchInstance(int instance, {Duration timeout = const Duration(seconds: 5)}) {
    if (instance < 0 || instance > 0xFFFF) throw ArgumentError.value(instance, 'instance', 'an instance is 0 to 65535');
    return _askMove(_Op.switchInstance, (req) => encodeSwitchInstance(WireSwitchInstance(req: req, instance: instance)), timeout, target: instance);
  }

  /// The user touched the screen: INPUT carries `active` for the next second.
  void markActive() => _lastTouch = _now();

  Completer<void>? _wake;

  void _settle() {
    final c = _firstSettled;
    if (c != null && !c.isCompleted) c.complete();
  }

  void _emit(CityEvent e) {
    if (!_events.isClosed) _events.add(e);
  }

  Future<void> _sleep(Duration d) async {
    _setState(CityState.waiting);
    final c = _wake = Completer<void>();
    final t = Timer(d, () {
      if (!c.isCompleted) c.complete();
    });
    await c.future;
    t.cancel();
    _wake = null;
  }

  Duration _backoff(int n, {Duration base = const Duration(seconds: 2), Duration cap = const Duration(seconds: 60)}) {
    final ms = base.inMilliseconds * math.pow(2, math.min(n, 12)).toInt();
    return Duration(milliseconds: math.min(ms, cap.inMilliseconds));
  }

  Future<void> _loop() async {
    var attempt = 0;
    while (!_stopped) {
      // after a TRAVEL_OK the next session opens the new shard at once with the token of the answer: no join through your server, no waiting
      final travelJoin = _travelJoin;
      _travelJoin = null;
      final out = await _session(reconnect: travelJoin == null && (_everConnected || attempt > 0), travelJoin: travelJoin);
      if (_stopped) break;
      if (out.travel) continue;
      // a request in the air is lost with the connection (the TRAVEL that made a session end is the one exception: the new WELCOME answers it)
      _travelling = false;
      _failMove(CityBuildingRefusal.lost);
      attempt++;
      if (out.end != null) {
        _end(out.end!, kick: out.kick, joinError: out.joinError);
        return;
      }
      final wait = out.wait!;
      _emit(CityReconnecting(attempt, wait, out.cause));
      await _sleep(wait);
    }
  }

  void _end(CityEndReason r, {int? kick, CityJoinException? joinError}) {
    endReason = r;
    _setState(CityState.ended);
    _emit(CityEnded(r, kick: kick, joinError: joinError));
    _settle();
  }

  Future<_Outcome> _session({required bool reconnect, CityJoin? travelJoin}) async {
    // 1. a NEW token from your server, every time (except right after a TRAVEL_OK: its token came with the answer)
    CityJoin? joined = travelJoin;
    if (joined == null) {
      _setState(CityState.joining);
      try {
        joined = await tokenProvider(CityJoinRequest(
          cityId: cityId,
          deviceId: deviceId,
          rejoin: reconnect,
          profileRef: profileRef,
          supportsInstances: supportsInstances,
          instance: _nextInstance != 0 ? _nextInstance : _joinInstance,
        ));
        _joinWsUrl = joined.wsUrl; // the domain the addresses of the shard are judged against (CityUrlPolicy)
      } on CityJoinException catch (e) {
        if (e.isFinal) return _Outcome.end(CityEndReason.refused, joinError: e);
        if (e.isInstanceFull) {
          // the instance asked for is at its cap: ask again at once, in the one the answer names (auto), or let the city place the player; never a minute of waiting
          _nextInstance = e.auto ?? 0;
          if (++_instanceFullRun <= _maxInstanceFullRetries) return const _Outcome.retry(Duration(seconds: 1), 'instance_full');
          // the instances keep filling up as fast as we ask: stop asking in a row, and back off like any other failure
          _failures++;
          return _Outcome.retry(_backoff(_failures - 1), 'instance_full ($_maxInstanceFullRetries asks in a row)');
        }
        _failures++;
        if (e.isRateLimited) return const _Outcome.retry(Duration(minutes: 1), 'join rate limited');
        return _Outcome.retry(_backoff(_failures - 1), 'join ${e.statusCode}');
      } catch (e) {
        _failures++;
        return _Outcome.retry(_backoff(_failures - 1), 'join failed: $e');
      }
      if (_stopped) return const _Outcome.retry(Duration.zero, 'stopped');
      _nextInstance = 0;
      _instanceFullRun = 0;
      if (joined.instance > 0) instance = joined.instance;
    }
    final join = joined;

    // 2. the WebSocket, then HELLO at once (the shard closes a connection that is silent for 3 s)
    _setState(CityState.connecting);
    final CityConnection conn;
    try {
      conn = await transport.connect(join.wsUrl);
    } catch (e) {
      _failures++;
      return _Outcome.retry(_backoff(_failures - 1, base: const Duration(seconds: 1), cap: const Duration(seconds: 30)), 'connect failed: $e');
    }
    _conn = conn;
    final done = Completer<_Outcome>();
    final started = _now();
    Timer? welcomeTimer;

    void finish(_Outcome o) {
      if (!done.isCompleted) done.complete(o);
    }

    _finishSession = finish;

    final lastDims = _welcome?.dims;
    final hello = WireHello(
      caps: caps,
      clientVer: clientVersion,
      hasLast: reconnect && _positioned && lastDims != null,
      lastX: _positioned && lastDims != null ? lastDims.quant(x) : 0,
      lastY: _positioned && lastDims != null ? lastDims.quant(y) : 0,
      cityToken: join.cityToken,
    );
    try {
      conn.send(encodeHello(hello));
    } catch (e) {
      _closeQuietly(conn);
      _failures++;
      return _Outcome.retry(_backoff(_failures - 1), 'hello failed: $e');
    }
    welcomeTimer = Timer(welcomeTimeout, () {
      finish(_Outcome.retry(_backoff(_failures++), 'no WELCOME'));
    });

    final sub = conn.messages.listen(
      (bytes) {
        // the session is over (a TRAVEL_OK moved the client to another shard, or it ended another way): nothing more of this connection counts, not even its KICK 12
        if (done.isCompleted) return;
        final Object m;
        try {
          m = decodeServerMessage(bytes);
        } on WireException {
          _dropped++;
          return;
        }
        if (m is WireWelcome) {
          welcomeTimer?.cancel();
          if (m.proto != protoVersion) {
            finish(const _Outcome.end(CityEndReason.updateRequired, kick: KickReason.unsupportedProtocol));
            return;
          }
          _onWelcome(m, reconnect);
          _startInput(conn, m.dims);
          _settle();
        } else if (m is WireKick) {
          final a = kickAction(m.reason);
          _emit(CityKicked(m.reason, a));
          if (!a.retry) {
            finish(_Outcome.end(a.endReason!, kick: m.reason));
          } else {
            final n = _kickFailures++;
            final wait = a.growing ? _grow(a.minWait, n) : a.minWait;
            finish(_Outcome.retry(wait, 'kick ${m.reason}'));
          }
        } else if (_state == CityState.playing) {
          _onPlaying(m);
        }
      },
      onDone: () => finish(_Outcome.retry(_connectionLostWait(started), 'connection closed')),
      onError: (Object e) => finish(_Outcome.retry(_connectionLostWait(started), 'connection error: $e')),
      cancelOnError: true,
    );

    final o = await done.future;
    for (final c in _pending.values) {
      if (!c.isCompleted) c.completeError(StateError('the connection was lost'));
    }
    if (identical(_finishSession, finish)) _finishSession = null;
    welcomeTimer.cancel();
    _inputTimer?.cancel();
    unawaited(sub.cancel());
    _closeQuietly(conn);
    if (_conn == conn) _conn = null;
    return o;
  }

  /// A close is never awaited: a half-dead connection can take a long time to answer it, and the client must go on.
  void _closeQuietly(CityConnection c) {
    unawaited(c.close().timeout(const Duration(seconds: 2), onTimeout: () {}).catchError((Object _) {}));
  }

  Duration _grow(Duration first, int n) {
    final ms = first.inMilliseconds * math.pow(2, math.min(n, 10)).toInt();
    // 5 and 8 back off up to a minute; a cooldown (7) up to its own 10 minutes
    final cap = first >= const Duration(seconds: 30) ? const Duration(minutes: 10) : const Duration(minutes: 1);
    return Duration(milliseconds: math.min(ms, cap.inMilliseconds));
  }

  Duration _connectionLostWait(Duration started) {
    final up = _now() - started;
    if (_state == CityState.playing && up >= stableAfter) {
      _failures = 0;
      _kickFailures = 0;
    }
    final n = _failures++;
    return _backoff(n, base: const Duration(seconds: 1), cap: const Duration(seconds: 30));
  }

  void _onWelcome(WireWelcome w, bool reconnect) {
    _welcome = w;
    world.reset(w.dims, w.tickHz);
    // the first connection starts where the shard says; a reconnect keeps the position the app had unless the shard moved it
    final spawnX = w.dims.unquant(w.spawnX), spawnY = w.dims.unquant(w.spawnY);
    if (!_positioned || !reconnect) {
      x = spawnX;
      y = spawnY;
      _positioned = true;
    } else {
      // the claim in HELLO was answered with the shard's own position when it was too far: trust the shard
      x = spawnX;
      y = spawnY;
    }
    _seq = 0;
    _lastEpoch = 0;
    zone = null; // the shard says where he is right after WELCOME (ZONE)
    room = '';
    _setState(CityState.playing);
    final was = _everConnected;
    _everConnected = true;
    _failures = 0;
    final arrived = _travelling;
    _travelling = false;
    _emit(CityConnected(w, was, travelled: arrived));
    final m = _move;
    if (arrived && m != null && m.op != _Op.moveRoom) {
      _move = null;
      m.timer?.cancel();
      m.done.complete(CityArrived(city: _cityId, mapVersion: w.mapVersion));
    }
  }

  void _onPlaying(Object m) {
    if (m is WireDelta) {
      world.applyDelta(m);
    } else if (m is WireSpawn) {
      world.applySpawn(m);
    } else if (m is WireDespawn) {
      world.applyDespawn(m.id);
    } else if (m is WireEvent) {
      if (m is! WireUnknownEvent) _onBuildingEvent(m);
    } else if (m is WireVoicePlan) {
      if (m.epoch > _lastEpoch) {
        _lastEpoch = m.epoch;
        if (!_plans.isClosed) _plans.add(m);
        _emit(CityVoicePlan(m));
      }
    } else if (m is WireCorrect) {
      final d = _welcome!.dims;
      x = d.unquant(m.x);
      y = d.unquant(m.y);
      _emit(CityCorrected(seq: m.seq, x: x, y: y, reason: m.reason));
    }
  }

  void _startInput(CityConnection conn, Dims dims) {
    _inputTimer?.cancel();
    final t0 = _now();
    _inputTimer = Timer.periodic(inputInterval, (_) {
      if (_state != CityState.playing) return;
      final now = _now();
      final active = (isActive?.call() ?? false) || (now - _lastTouch) < const Duration(seconds: 1);
      _seq = (_seq + 1) & 0xFFFF;
      try {
        conn.send(encodeInput(
          dims,
          WireInput(
            seq: _seq,
            tClient: (now - t0).inMilliseconds & 0xFFFFFFFF,
            qx: dims.quant(x),
            qy: dims.quant(y),
            dir: dir & 0xFFFF,
            flags: active ? InputFlags.active : 0,
            anim: anim & 0xFF,
          ),
        ));
      } catch (_) {
        // the connection is closing; the loop handles it
      }
    });
  }

  Future<void> dispose() async {
    await stop();
    await world.dispose();
    await _plans.close();
    await _events.close();
  }
}

enum _Op { moveRoom, travel, switchInstance }

/// The MOVE_ROOM, TRAVEL or SWITCH_INSTANCE in the air (one at a time).
class _Move {
  _Move(this.req, this.op, this.targetInstance);
  final int req;
  final _Op op;
  final int targetInstance;
  final Completer<CityMoveResult> done = Completer<CityMoveResult>();
  Timer? timer;
}

class _Outcome {
  const _Outcome.retry(this.wait, this.cause)
      : end = null,
        kick = null,
        joinError = null,
        travel = false;
  const _Outcome.end(CityEndReason this.end, {this.kick, this.joinError})
      : wait = null,
        cause = '',
        travel = false;

  /// The session ends because a TRAVEL_OK moved the client to another shard: the next session opens it at once.
  const _Outcome.travel()
      : wait = null,
        cause = '',
        end = null,
        kick = null,
        joinError = null,
        travel = true;
  final Duration? wait;
  final String cause;
  final CityEndReason? end;
  final int? kick;
  final CityJoinException? joinError;
  final bool travel;
}

/// Test helper for the app and the tests: a copy of the bytes.
Uint8List copyBytes(List<int> b) => Uint8List.fromList(b);

/// The UTD Spaces name of [UTDCityClient], the same class: `UTDSpacesClient(...)` and `UTDCityClient(...)` are one thing. (The engine, its API and its webhooks call a space
/// a `city`, and so do the other names of this library: they stay as they are so that what you read in the engine documentation is what you type.)
typedef UTDSpacesClient = UTDCityClient;
