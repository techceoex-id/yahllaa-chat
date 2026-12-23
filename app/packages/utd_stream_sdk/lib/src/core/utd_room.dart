import 'dart:async';
import 'dart:async' as dart_async show TimeoutException;
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:utd_media_client/utd_media_client.dart';

import '../models.dart';
import '../video/video_options.dart';
import 'connection_state.dart';
import 'data_frame.dart';
import 'mic_state.dart';
import '../audio/audio_mode.dart';
import '../commands/command_transport.dart';
import '../commands/room_command.dart';
import '../commands/legacy_command_wire.dart' show utdIsLegacyCommandType;
import '../commands/room_commands.dart';
import '../foreground/foreground_service.dart';
import 'device_id.dart';
import 'connect_budget.dart';
import '../quality/path_facts.dart';
import '../quality/rtt_probe.dart';
import 'reconnect_schedule.dart';
import 'redial_pacer.dart';
import 'reserved_frames.dart';
import 'reconnection_handler.dart';
import 'rejoin_coordinator.dart';
import 'server_owned_attributes.dart';

/// Headless wrapper around a media engine [Room]. Owns the connection lifecycle
/// (with leak-proof teardown + bounded retry + tiered reconnection) and surfaces
/// state as [ValueListenable]s, a decoded data plane, and a raw event stream so
/// a host app can render any UI it likes.
///
/// Server-authoritative by construction: the SDK NEVER elevates its own
/// permissions — publish capability is granted server-side and only mirrored
/// here from [ParticipantPermissionsUpdatedEvent]; capture is gated on that.
class UTDRoom {
  /// [schedule] is the published reconnection table (see [UTDReconnectSchedule]):
  /// when the media engine gives up resuming on its own, the SDK redials on it
  /// and ends the session with [UTDForceExitReason.reconnectTimeout] only after
  /// [UTDReconnectSchedule.giveUpAfter] (default 20 minutes).
  /// [videoOptions] (opt-in, see [UTDVideoOptions]) builds the media options of a live stream; give it OR [roomOptions], not both (in debug it is an assert; in release [roomOptions] wins and
  /// [videoOptions] is ignored). Neither: the options this room always had.
  /// [now] and [wait] exist so tests can drive the schedule without sleeping.
  UTDRoom({
    bool adaptiveStream = true,
    bool dynacast = true,
    UTDReconnectSchedule schedule = const UTDReconnectSchedule(),
    DateTime Function()? now,
    Future<void> Function(Duration)? wait,
    RoomOptions? roomOptions,
    UTDVideoOptions? videoOptions,
    UTDRedialPacer? pacer,
    this.audioProfile = UTDAudioProfile.media,
    UTDForegroundServiceConfig foregroundService = UTDForegroundServiceConfig.disabled,
    UTDForegroundBridge foregroundBridge = const UTDMediaForegroundBridge(),
  }) : _videoOptions = videoOptions,
       _processorEntitled = videoOptions?.videoEffectsEntitled,
       assert(roomOptions == null || videoOptions == null, 'give roomOptions or videoOptions, not both: roomOptions wins and videoOptions would be ignored'),
       _schedule = schedule,
       _roomOptions = roomOptions ?? videoOptions?.roomOptions() ?? RoomOptions(adaptiveStream: adaptiveStream, dynacast: dynacast),
       _pacer = pacer ?? UTDRedialPacer(),
       _now = now ?? DateTime.now,
       _wait = wait {
    _reconnect = UTDReconnectionHandler(
      onLightSync: () => onLightSync?.call() ?? Future<void>.value(),
      onFullSync: () => onFullSync?.call() ?? Future<void>.value(),
      onForceExit: () => triggerForceExit(UTDForceExitReason.reconnectTimeout),
      now: () => _now(),
      giveUpAfter: schedule.giveUpAfter,
    );
    foreground = UTDForegroundService(
      micEnabled: micEnabled,
      connection: connectionState,
      config: foregroundService,
      bridge: foregroundBridge,
    );
    foreground.stepDownMicrophone = () => setMicrophone(false);
  }

  /// Commands for the whole room (or a list of people in it). Reliable and ordered per sender; a repeated delivery of an engine message
  /// is dropped, a client-sent one has no id and is delivered as it arrives. See `doc/contract-room-commands.md`, section 3.
  /// Sends a command to the whole room, or to the identities in [to]. [commandId] is the app's own id, [count] how many (a x10 combo
  /// is ONE command with count 10), [extra] a JSON object the SDK never reads. Answers whether the room accepted the message; it
  /// never throws. A command carries no money: send it from your server when value moves.
  Future<bool> sendCommand({required String commandId, int count = 1, List<String>? to, Map<String, dynamic> extra = const {}}) =>
      commands.send(commandId: commandId, count: count, receiverIds: to, extra: extra);

  /// The commands of this room, in the order the room delivered them to this device (not the same on every device). Your own are
  /// included once, at the moment the room accepted the send; a command a server sent in your name is delivered too.
  Stream<UTDRoomCommand> get onCommand => commands.events;

  UTDRoomCommands? _commands;
  UTDRoomCommands get commands => _commands ??= UTDRoomCommands()
    ..attach(
      UTDCommandTransport.from(
        send: (data, {to}) => sendJson(data, to: to),
        incoming: dataStream,
        localIdentity: () => localParticipant?.identity,
        localName: () => localParticipant?.name,
      ),
    );

  /// The Android foreground service that keeps the microphone alive while the user speaks (see [UTDForegroundServiceConfig]).
  /// Off unless the room was built with it enabled (audio rooms are); change the notification or turn it off with
  /// `foreground.config`.
  late final UTDForegroundService foreground;

  /// The reconnection table this room follows.
  UTDReconnectSchedule _schedule;

  /// The reconnection table this room follows. Replaceable: a change applies to the NEXT recovery (one already running
  /// keeps the table it started with) and to the 20-minute give-up of the next outage.
  UTDReconnectSchedule get schedule => _schedule;
  set schedule(UTDReconnectSchedule v) {
    _schedule = v;
    _reconnect.giveUpAfter = v.giveUpAfter;
  }
  DateTime Function() _now;
  Future<void> Function(Duration)? _wait;

  /// Test seam: a virtual clock and sleep for the pacing and the recovery loop.
  @visibleForTesting
  void debugClock(DateTime Function() now, Future<void> Function(Duration) wait) {
    _now = now;
    _wait = wait;
  }

  final RoomOptions _roomOptions;

  final UTDVideoOptions? _videoOptions;

  /// The entitlement the processor of the camera track was built with.
  bool? _processorEntitled;

  /// Test seam: the media client options this room connects with.
  @visibleForTesting
  RoomOptions get debugRoomOptions => _roomOptions;

  // ── Tunables ──
  static const Duration _connectTimeout = UTDConnectBudget.connectTimeout;
  static const int _maxConnectRetries = UTDConnectBudget.maxRetries;
  final UTDRedialPacer _pacer;

  /// The audio profile of this room: [UTDAudioProfile.media] (the default, and the only one audio rooms and live streams use:
  /// the OS never enters phone-call mode) or [UTDAudioProfile.call] (1:1 calls only).
  final UTDAudioProfile audioProfile;
  Object? _audioLease;

  void _releaseAudio() {
    final lease = _audioLease;
    _audioLease = null;
    if (lease != null) UTDAudioMode.release(lease);
  }
  int _dialEpoch = 0;
  static const Duration _mediaOpTimeout = Duration(seconds: 10);
  static const Duration _publishDataTimeout = Duration(seconds: 5);
  static const Duration _defaultPublishGrantTimeout = Duration(seconds: 8);

  /// How long a publish waits for the server's grant. Test seam: tests shorten it.
  @visibleForTesting
  Duration publishGrantTimeout = _defaultPublishGrantTimeout;

  Room? _room;
  EventsListener<RoomEvent>? _listener;
  late final UTDReconnectionHandler _reconnect;
  bool _disposed = false;
  bool _forceExitFired = false;

  // ── Recovery state ──
  String? _lastUrl;
  String? _lastToken;
  bool _autoSubscribe = true;
  bool _leftOnPurpose = false;
  UTDRejoinCoordinator? _rejoin;
  bool _micWantedBeforeDrop = false;
  final List<DateTime> _duplicateDrops = [];

  /// Mints a FRESH join token for every redial. Set by the owning client for
  /// rooms it joined itself; for a room joined with an externally minted token
  /// set it to your backend call. Without it the SDK redials with the last token
  /// it was given, which works only while that token is still valid.
  Future<UTDTokenResponse> Function()? rejoinTokenProvider;

  /// How many `DUPLICATE_IDENTITY` evictions inside [duplicateWindow] end the
  /// recovery with [UTDForceExitReason.signedInElsewhere] (two devices of the
  /// same account evicting each other forever helps nobody). The first one is
  /// answered by a redial after [UTDReconnectSchedule.duplicateWait]; the second
  /// within ten minutes is the answer: this account is in use elsewhere. A
  /// `session_cooldown` refusal of the mint counts as one too.
  static const int duplicateLimit = 2;
  static const Duration duplicateWindow = Duration(minutes: 10);

  String? _supersededByDevice;

  /// The device id the session was minted with, when the app passed one (`deviceId:` of a join). The `_kicked` rule
  /// compares the message with THIS id; without it, with the persisted install id the SDK mints with by default.
  String? mintedDeviceId;

  /// Resolves THIS device's id. Replaced in tests.
  @visibleForTesting
  Future<String?> Function()? debugLocalDeviceId;

  /// Tell the room which device took the session over, when the engine says so
  /// (for example in the close reason of the old session). With it, a takeover
  /// by ANOTHER device ends the session at once (`signedInElsewhere`, no
  /// redial): the user moved to another phone on purpose. A takeover by this same
  /// device (a drop and a quick return) keeps the 30-second / limit-of-two rule.
  /// Without it the SDK cannot tell and the same-device rule applies.
  void noteSupersededBy(String? deviceId) => _supersededByDevice = deviceId;

  /// A `_kicked` data message: this session was removed by the engine.
  ///
  /// With `reason: signed_in_elsewhere` the user signed in on another device. If the message names the device
  /// ([byDeviceId], an opaque id: compare it, never show it): the SAME device as this one means the message reached
  /// the legitimate session itself, so it is ignored; a DIFFERENT device ends the session at once with
  /// [UTDForceExitReason.signedInElsewhere]. Without an id (an engine or a client that does not send one) the old
  /// rule applies: `signed_in_elsewhere` ends the session, any other reason is [UTDForceExitReason.kicked].
  Future<void> handleKicked({String? reason, String? byDeviceId}) async {
    final elsewhere = reason == 'signed_in_elsewhere';
    if (elsewhere && byDeviceId != null && byDeviceId.isNotEmpty) {
      final local = await _localDeviceId();
      if (_disposed || _forceExitFired) return;
      if (local != null && local == byDeviceId) return;
    }
    triggerForceExit(elsewhere ? UTDForceExitReason.signedInElsewhere : UTDForceExitReason.kicked);
  }

  bool _attrsRefusalReported = false;

  /// Test seam: replaces the write to the media server.
  @visibleForTesting
  Future<void> Function(Map<String, String> attributes)? debugWriteAttributes;

  /// Writes this device's own participant attributes (avatar, frame, ...).
  ///
  /// A project with `participant_attrs_server_owned=true` (the default for new projects) does not let a device do this:
  /// the media server refuses, and the failure used to be a log line nobody read. Now the refusal throws a
  /// [UTDStreamException] (`forbidden`, engine code `participant_attrs_server_owned`) and, ONCE per session, raises an
  /// integration error (level SEVERE, also in release builds) that tells the developer to send `attributes` from the
  /// backend when it mints the token. Any other failure is rethrown as it came.
  Future<void> setLocalAttributes(Map<String, String> attributes) async {
    try {
      final write = debugWriteAttributes;
      if (write != null) return await write(attributes);
      final local = localParticipant;
      if (local == null) {
        throw const UTDStreamException('Not connected to the room', code: UTDErrorCode.notConnected);
      }
      await local.setAttributes(attributes);
    } on UTDStreamException {
      rethrow;
    } catch (e) {
      if (!utdIsServerOwnedAttributesRefusal(e)) rethrow;
      if (!_attrsRefusalReported) {
        _attrsRefusalReported = true;
        utdIntegrationError(utdServerOwnedAttributesMessage);
      }
      throw const UTDStreamException(
        'Attributes are server-owned for this project: send them from your backend at mint time',
        statusCode: 403,
        code: UTDErrorCode.forbidden,
        engineCode: 'participant_attrs_server_owned',
      );
    }
  }

  Future<String?> _localDeviceId() async {
    final f = debugLocalDeviceId;
    if (f != null) return f();
    final minted = mintedDeviceId;
    if (minted != null && minted.isNotEmpty) return minted;
    try {
      return await UTDDeviceId.resolve();
    } catch (_) {
      return null;
    }
  }

  Future<void> _onDuplicate() async {
    final by = _supersededByDevice;
    _supersededByDevice = null;
    if (by != null && by.isNotEmpty) {
      final local = await _localDeviceId();
      if (_disposed || _forceExitFired) return;
      if (local != null && local != by) {
        triggerForceExit(UTDForceExitReason.signedInElsewhere);
        return;
      }
    }
    if (_noteDuplicate()) {
      triggerForceExit(UTDForceExitReason.signedInElsewhere);
      return;
    }
    _startRejoin(firstWait: schedule.duplicateWait);
  }

  bool _noteDuplicate() {
    final at = _now();
    _duplicateDrops.removeWhere((t) => at.difference(t) > duplicateWindow);
    _duplicateDrops.add(at);
    return _duplicateDrops.length >= duplicateLimit;
  }

  /// Makes the next redial happen now instead of after the current wait (the
  /// app returned to the foreground). No effect when nothing is being redialed.
  void retryNow() => _rejoin?.kick();

  /// Ends any recovery in progress and keeps the room from starting another: the user left, was banned, or the engine gave
  /// a final answer. The next [connect] (an app-initiated join) arms recovery again.
  void stopRecovery() {
    _leftOnPurpose = true;
    _rejoin?.cancel();
  }

  final List<Completer<bool>> _rejoinWaiters = [];

  /// Gets back into the room now and answers whether it did: true at once when already connected, otherwise it joins the
  /// recovery in progress (kicking it, so it does not sit out its wait) or starts one, and completes when that recovery
  /// ends: true if the user is back, false if it gave up, was stopped or there is no way to mint a token.
  Future<bool> rejoinNow() {
    if (_disposed || _forceExitFired) return Future.value(false);
    if (_isConnected) return Future.value(true);
    // The engine's final answer stops this too (a suspended project asked again by an app loop is the 5,489-request
    // incident), and so does a leave or a ban: only an app-initiated [connect] arms recovery again.
    if (_pacer.haltedBy != null || _leftOnPurpose) return Future.value(false);
    final waiter = Completer<bool>();
    _rejoinWaiters.add(waiter);
    if (_rejoin != null) {
      retryNow();
    } else if (_mediaResuming) {
      // The media engine is already resuming this very session (signal lost, peer connections still up): a second dial now would
      // tear down the session it is saving. The waiter completes when the resume succeeds, or, if the engine gives up, when the
      // recovery that follows ends.
    } else {
      _startRejoin();
      if (_rejoin == null) {
        _rejoinWaiters.remove(waiter);
        return Future.value(false);
      }
    }
    return waiter.future;
  }

  void _completeRejoinWaiters(bool back) {
    final waiters = List<Completer<bool>>.of(_rejoinWaiters);
    _rejoinWaiters.clear();
    for (final w in waiters) {
      if (!w.isCompleted) w.complete(back);
    }
  }

  /// The error behind the last recovery that ended without a session.
  Object? lastRejoinError;

  final _rejoinProgress = StreamController<UTDRejoinProgress>.broadcast();

  /// One event per redial the SDK is about to make (attempt number, the wait
  /// before it, time since the drop). For a "reconnecting..." UI.
  Stream<UTDRejoinProgress> get rejoinProgress => _rejoinProgress.stream;

  /// Whether the SDK is currently redialing after a drop.
  bool get isRejoining => _rejoin != null;

  /// Test seam: replaces the real dial.
  @visibleForTesting
  Future<void> Function(UTDTokenResponse token)? debugDialer;

  /// The richer connection lifecycle state.
  final ValueNotifier<UTDConnectionState> connectionState = ValueNotifier(UTDConnectionState.disconnected);

  /// Whether the room is currently connected (mirror of [connectionState] for
  /// callers that only need the boolean).
  final ValueNotifier<bool> connected = ValueNotifier(false);

  /// Whether the server has granted this participant publish capability. Set
  /// only from [ParticipantPermissionsUpdatedEvent] — never self-elevated.
  final ValueNotifier<bool> canPublish = ValueNotifier(false);

  /// Whether the engine lets this participant send data (chat, effects, `sendJson`). Mirrors the media server's
  /// `canPublishData`: a writing ban ("chat-bans") takes it away and the media server then drops every data packet of
  /// this device WITHOUT telling it. This is the only honest signal, so [sendData] reads it before sending.
  /// True until the permissions of the local participant are known.
  final ValueNotifier<bool> canPublishData = ValueNotifier(true);

  /// Whether the local microphone is currently publishing.
  final ValueNotifier<bool> micEnabled = ValueNotifier(false);

  /// The identities that said (message `utd.mic_state`, see [UTDMicState]) that their microphone is muted although the track is open for the
  /// media server: a host who plays a song into the room and muted the microphone. An app that draws who is muted reads it together with the
  /// track state: a participant is muted when the track is muted OR the identity is in this set. Only the participant itself can put its own
  /// identity in it; a participant that leaves is removed.
  final ValueNotifier<Set<String>> mutedByMessage = ValueNotifier(const <String>{});

  /// Whether the local camera is currently publishing.
  final ValueNotifier<bool> cameraEnabled = ValueNotifier(false);

  /// Whether audio is routed to the loudspeaker (vs earpiece/Bluetooth).
  final ValueNotifier<bool> speakerOn = ValueNotifier(true);

  /// Whether all remote audio playback is muted locally.
  final ValueNotifier<bool> allRemoteAudioMuted = ValueNotifier(false);

  /// The current remote participants.
  final ValueNotifier<List<RemoteParticipant>> remoteParticipants = ValueNotifier(const []);

  /// The participants currently speaking (from the media engine active-speaker detection).
  final ValueNotifier<List<Participant>> activeSpeakers = ValueNotifier(const []);

  /// Whether the local screen-share track is publishing.
  final ValueNotifier<bool> screenShareEnabled = ValueNotifier(false);

  final _events = StreamController<RoomEvent>.broadcast();
  final _data = StreamController<Map<String, dynamic>>.broadcast();
  final _metadata = StreamController<String>.broadcast();
  final _forceExit = StreamController<UTDForceExitReason>.broadcast();

  /// Raw the media engine room events for apps that want the full firehose.
  Stream<RoomEvent> get events => _events.stream;

  /// Decoded (`utf8`+`json`) data-channel messages — the engine's `_*` system
  /// messages and any app data. Feed these to a [UTDDataRouter].
  Stream<Map<String, dynamic>> get dataStream => _data.stream;

  final _frames = StreamController<UTDDataFrame>.broadcast();

  /// The same data messages as [dataStream], each with WHO the room proved sent it: the participant the media server
  /// authenticated (null when the message did not come from a participant, as one injected by your own backend through
  /// the REST send-data). The sender cannot choose it. Decide a ban, a rate limit or an attribution on THIS, never on a
  /// field inside the message, which the sender writes.
  Stream<UTDDataFrame> get dataFrames => _frames.stream;

  /// Room metadata JSON strings, emitted whenever the engine rewrites them
  /// (e.g. `_seats` / `_stage` / `chat_locked`).
  Stream<String> get roomMetadataStream => _metadata.stream;

  /// Fires once when the session is forcibly ended (ban / takeover / kick /
  /// reconnect timeout). Deduped — only the first reason is delivered.
  Stream<UTDForceExitReason> get forceExit => _forceExit.stream;

  /// Re-read just the cheap, high-churn state after a short reconnect. Set by
  /// the owning session.
  Future<void> Function()? onLightSync;

  /// Re-read the full room state after a longer reconnect. Set by the owning
  /// session.
  Future<void> Function()? onFullSync;

  /// The most recent disconnect reason from the media engine, if any.
  DisconnectReason? lastDisconnectReason;

  /// The underlying the media engine room, or null before connecting. Prefer the
  /// listenables; use this only for advanced needs (e.g. rendering a track).
  Room? get room => _room;

  /// The local participant, or null before connecting.
  LocalParticipant? get localParticipant => debugLocalParticipant ?? _room?.localParticipant;

  /// Test seam: the local participant the media operations (publish, unpublish, mute) act on, without a connected room.
  @visibleForTesting
  LocalParticipant? debugLocalParticipant;

  /// Trusted Video Effects entitlement for THIS platform, read from the local
  /// participant's signed token metadata (`videoEffects`, resolved server-side by
  /// the engine against the requesting `os`). Pass this into a video-effects
  /// processor factory (`VideoEffectsProcessor.create(entitled: ...)`) so effects
  /// run only when the customer has activated + paid. Backward-compatible: returns
  /// `true` unless the claim is explicitly `false` (older tokens carry no claim).
  bool get videoEffectsEntitled {
    final m = _room?.localParticipant?.metadata;
    if (m == null || m.isEmpty) return true;
    try {
      final v = (jsonDecode(m) as Map<String, dynamic>)['videoEffects'];
      return v is bool ? v : true;
    } catch (_) {
      return true;
    }
  }

  bool get _isConnected => connectionState.value == UTDConnectionState.connected;

  // ── Connection lifecycle ──

  /// Connect to the media engine room with [url] + [token].
  ///
  /// [roomName] identifies the dial for pacing: consecutive dials of the SAME room wait 1 s, 2 s, 4 s ... up to 30 s
  /// (an app that calls connect again the moment it failed cannot drain the user's TURN allocations); a different room
  /// starts from zero, and a dial that connects clears the schedule. Without it the URL is the key.
  ///
  /// Dialing is refused outright (the refusal is rethrown, no network) once the engine gave a FINAL answer, see
  /// [stopDialing]. The first attempt gives up its signal phase at 4 s, the retries keep 7 s ([connectOptionsFor]); each
  /// attempt is bounded by 25 s; the wait between attempts is the pacer's schedule.
  ///
  /// Tears down any prior room first (so a reconnect/switch can never orphan a live audio session), and disposes the
  /// event listener on a terminal failure before rethrowing. A [disconnect] during the dial cancels it quietly.
  Future<void> connect(String url, String token, {bool autoSubscribe = true, String? roomName}) async {
    if (_disposed) return;
    final stopped = _pacer.haltedBy;
    if (stopped != null) {
      _setState(UTDConnectionState.disconnected);
      throw stopped;
    }
    // An app-initiated join replaces any recovery in progress: two loops on one identity would dial twice (the engine would
    // evict one of them). Callers waiting on that recovery get the outcome of this connect.
    final handedOver = List<Completer<bool>>.of(_rejoinWaiters);
    _rejoinWaiters.clear();
    _rejoin?.cancel();
    _rejoin = null;
    try {
      await _connect(url, token, autoSubscribe: autoSubscribe, roomName: roomName);
    } finally {
      for (final w in handedOver) {
        if (!w.isCompleted) w.complete(_isConnected);
      }
    }
  }

  Future<void> _connect(String url, String token, {required bool autoSubscribe, String? roomName}) async {
    // This room's audio profile (the OS audio mode and the iOS recipe) for as long as it is connected: a room is media, a 1:1
    // call is the call profile. It must run before the engine connects (the native options apply only on the engine's one-time
    // initialization). One lease per room, given back on [disconnect] and [dispose].
    final startedAt = _dialEpoch;
    _audioLease ??= UTDAudioMode.activate(audioProfile);
    // The engine is built after a device lookup and must exist, with its profile and field trials, before anything dials: a dial
    // that gets there first makes the plugin build it implicitly with no options. Bounded: a lookup that hangs must not hang the join.
    await UTDAudioMode.engineReady.timeout(const Duration(seconds: 5), onTimeout: () {});
    if (_disposed || startedAt != _dialEpoch) return; // left (or cancelled) while the engine was being built
    _leftOnPurpose = false;
    _autoSubscribe = autoSubscribe;
    final epoch = _dialEpoch;
    bool cancelled() => _disposed || epoch != _dialEpoch;
    _setState(UTDConnectionState.connecting);

    // Wait out the backoff BEFORE building anything: the cost it protects (a TURN allocation) is paid at session creation.
    final pacing = _pacer.nextDelay(roomName ?? url, now: _now());
    if (pacing > Duration.zero) {
      await (_wait ?? Future<void>.delayed)(pacing);
      if (cancelled()) return;
    }
    await _releaseCurrentRoom();
    if (cancelled()) return;

    for (var attempt = 0; attempt <= _maxConnectRetries; attempt++) {
      if (cancelled()) return;
      Room? dialing;
      try {
        dialTrace?.call('dial${attempt + 1}');
        final room = Room(roomOptions: _roomOptions);
        dialing = room;
        _room = room;
        _listener = room.createListener();
        _wire(_listener!);
        final dial = debugConnect;
        await (dial != null
                ? dial(url, token, connectOptionsFor(attempt, autoSubscribe: autoSubscribe))
                : room.connect(url, token, connectOptions: connectOptionsFor(attempt, autoSubscribe: autoSubscribe)))
            .timeout(_connectTimeout);
        if (cancelled()) {
          // disconnect()/dispose() ran while the connect was in flight: tear the fresh session down, but only if it is
          // still ours (a newer join may already own the room).
          if (identical(_room, dialing)) await _releaseCurrentRoom();
          return;
        }
        _lastUrl = url;
        _lastToken = token;
        _setState(UTDConnectionState.connected);
        _pacer.reset();
        _refreshPermissions();
        _refreshRemotes();
        return;
      } catch (e) {
        dialTrace?.call('dial${attempt + 1}Failed');
        if (cancelled()) return; // the failure is the cancellation, not the network
        // A timed-out attempt may still finish its handshake in the background; tear it down before the next one so it
        // cannot leak a live session. BOUNDED: on a half-dead link disconnect can block ~10 s waiting for a leave ack.
        await _releaseCurrentRoom().timeout(const Duration(seconds: 2), onTimeout: () {});
        if (cancelled()) return;
        if (attempt < _maxConnectRetries) {
          await (_wait ?? Future<void>.delayed)(_pacer.policy.delayFor(attempt));
          if (cancelled()) return;
        } else {
          _setState(UTDConnectionState.disconnected);
          if (e is UTDStreamException) rethrow;
          throw UTDStreamException('Failed to connect to the room: $e', code: UTDErrorCode.network);
        }
      }
    }
  }

  /// Connect options of attempt [attempt] (0-based): only the signal budget differs, the first attempt gives up sooner.
  static ConnectOptions connectOptionsFor(int attempt, {bool autoSubscribe = true}) => ConnectOptions(
        autoSubscribe: autoSubscribe,
        timeouts: Timeouts(
          connection: UTDConnectBudget.signalTimeoutFor(attempt),
          debounce: const Duration(milliseconds: 100),
          publish: const Duration(seconds: 10),
          subscribe: const Duration(seconds: 10),
          peerConnection: const Duration(seconds: 10),
          iceRestart: const Duration(seconds: 10),
        ),
      );

  /// Reports each stage of a dial (`dial1`, `dial1Failed`, `dial2`, ...) to a host that times its joins.
  void Function(String stage)? dialTrace;

  /// Cancels a dial that is in flight without tearing anything down (a leave about to follow): [connect] returns quietly
  /// and never reports connected.
  void cancelDial() => _dialEpoch++;

  /// Test seam: replaces the media-engine connect call and receives the exact options chosen for that attempt.
  @visibleForTesting
  Future<void> Function(String url, String token, ConnectOptions options)? debugConnect;

  /// Refuses every further dial: the engine gave a FINAL answer (a suspended project, a ban, a product type the project
  /// never enabled), and re-asking changes nothing: one suspended project was measured producing 5,489 token requests.
  /// [refusal] is rethrown by [connect] so the caller can show the reason. Not a longer backoff, a stop.
  void stopDialing(Object refusal) => _pacer.halt(refusal);

  /// Allows dialing again after [stopDialing] (the app decided to try again, e.g. the invoice was paid).
  void resumeDialing() => _pacer.clearHalt();

  /// The refusal that stopped dialing, or null while dialing is allowed.
  Object? get dialingStoppedBy => _pacer.haltedBy;

  /// Test seam: runs the real event wiring on a listener the test owns, so an event goes through exactly the handlers a
  /// live room's does.
  @visibleForTesting
  void debugWire(EventsListener<RoomEvent> l) => _wire(l);

  void _wire(EventsListener<RoomEvent> l) {
    _registerLifecycle();
    l
      ..on<RoomDisconnectedEvent>((e) {
        _onEngineDisconnected(e.reason);
        _events.add(e);
      })
      ..on<RoomReconnectingEvent>((e) {
        // A FULL restart (the engine reset the peer connections and the room state): not a resume, whatever came before it.
        _mediaResuming = false;
        _setState(UTDConnectionState.reconnecting);
        _reconnect.onDisconnected();
        _events.add(e);
      })
      // The media engine started to save the session (the signal was lost, or a peer connection went down) a long time before it
      // gives up (about 45 to 50 s of resume attempts): say so now, and time the outage from here, so the app shows "reconnecting"
      // at once and the tiered sync (seats re-read after 15 s) runs when the session is back.
      ..on<RoomResumingEvent>((e) {
        _onMediaResuming();
        _events.add(e);
      })
      ..on<RoomAttemptReconnectEvent>((e) {
        _onMediaResuming();
        _events.add(e);
      })
      ..on<RoomReconnectedEvent>((e) {
        final blip = _mediaResuming && _outageShorterThan(minOutageForSync);
        _mediaResuming = false;
        _setState(UTDConnectionState.connected);
        _refreshPermissions();
        _refreshRemotes();
        // A resume that took less than [minOutageForSync] lost nothing worth reading again (on a flapping network the sync would be a
        // request every few seconds per client): the outage is closed without one.
        if (blip) {
          _reconnect.clearOutage();
        } else {
          _reconnect.onReconnected();
        }
        _completeRejoinWaiters(true);
        _events.add(e);
        unawaited(_verifyMicAfterReconnect());
      })
      ..on<ParticipantConnectedEvent>((e) {
        _refreshRemotes();
        _events.add(e);
        _tellMicStateTo(e.participant.identity);
      })
      ..on<ParticipantDisconnectedEvent>((e) {
        _refreshRemotes();
        _events.add(e);
        _setMutedByMessage(e.participant.identity, false);
      })
      ..on<TrackMuteHoldChangedEvent>(_onMuteHold)
      ..on<TrackSubscribedEvent>((e) {
        _enforceRemoteMuteOnNewTrack(e);
        if (_remoteVideoPaused && e.publication.kind == TrackType.VIDEO) _disableQuietly(e.publication);
        _refreshRemotes();
        _events.add(e);
      })
      ..on<TrackUnsubscribedEvent>((e) {
        _refreshRemotes();
        _events.add(e);
      })
      ..on<ParticipantPermissionsUpdatedEvent>((e) {
        // Server granted/revoked publish (seat/stage promote-demote). Mirror it;
        // on revoke the SFU already stopped our tracks, so reflect that locally.
        if (e.participant.identity == _room?.localParticipant?.identity) {
          _refreshPermissions();
          if (!canPublish.value) {
            micEnabled.value = false;
            cameraEnabled.value = false;
          }
        }
        _events.add(e);
      })
      ..on<TrackMutedEvent>((e) {
        _syncLocalMic(e.participant, e.publication, micOn: false);
        _events.add(e);
      })
      ..on<TrackUnmutedEvent>((e) {
        _syncLocalMic(e.participant, e.publication, micOn: true);
        if (e.publication.source == TrackSource.camera && e.participant.identity == _room?.localParticipant?.identity) unawaited(ensureVideoProcessorAttached());
        _events.add(e);
      })
      ..on<DataReceivedEvent>(_onDataEvent)
      ..on<RoomMetadataChangedEvent>((e) {
        final m = e.metadata;
        if (m != null && m.isNotEmpty && !_metadata.isClosed) _metadata.add(m);
        _events.add(e);
      })
      ..on<TrackPublishedEvent>(_events.add)
      ..on<ParticipantAttributesChanged>(_events.add)
      ..on<ParticipantMetadataUpdatedEvent>(_events.add)
      ..on<ActiveSpeakersChangedEvent>((e) {
        activeSpeakers.value = List<Participant>.from(e.speakers);
        _events.add(e);
      });
  }

  /// The media engine has stopped trying on its own. Decides between: a
  /// server-side removal (final), an intentional leave (final), and a drop that
  /// the SDK recovers from on the published schedule.
  void _onEngineDisconnected(DisconnectReason? reason) {
    lastDisconnectReason = reason;
    _mediaResuming = false;
    if (_disposed || _forceExitFired) return;
    if (reason == DisconnectReason.participantRemoved) {
      // The server removed us. Its reason travels in a data message (`_kicked`, `_banned`) on another path than the removal, so
      // it can land a moment AFTER this event: wait a short grace for it, and only then fall back to "banned" (the reason is
      // unknown). Deduped: the first reason that reaches the funnel wins.
      _removalFallback?.cancel();
      _removalFallback = Timer(removalReasonGrace, () {
        _removalFallback = null;
        if (!_disposed && !_leftOnPurpose) triggerForceExit(UTDForceExitReason.banned);
      });
      return;
    }
    if (_leftOnPurpose || reason == DisconnectReason.clientInitiated || reason == DisconnectReason.roomDeleted) {
      _setState(UTDConnectionState.disconnected);
      return;
    }
    if (!schedule.enabled) {
      // Recovery switched off (UTDReconnectSchedule.disabled): the 0.3.x behavior.
      _setState(UTDConnectionState.disconnected);
      return;
    }
    if (reason == DisconnectReason.duplicateIdentity) {
      // Another session of this identity took over. The first one is answered
      // by a resume, but only after a pause: if the other session is a real,
      // active device, evicting it at once starts a fight. The second one
      // within ten minutes means that device is evicting us right back: stop,
      // the user is signed in elsewhere.
      unawaited(_onDuplicate());
      return;
    }
    _startRejoin();
  }

  /// True while the media engine's own resume of this session is in flight (see [_onMediaResuming]).
  bool _mediaResuming = false;

  /// A media-engine resume shorter than this closes without the tiered sync (see the `RoomReconnectedEvent` handler).
  static const Duration minOutageForSync = Duration(seconds: 2);

  bool _outageShorterThan(Duration d) {
    final at = _reconnect.disconnectedAt;
    return at != null && _now().difference(at) < d;
  }

  void _onMediaResuming() {
    if (_disposed || _leftOnPurpose || _forceExitFired || !schedule.enabled) return;
    // Only a live session can start resuming; a connect in progress or a recovery already running owns the state itself.
    if (connectionState.value != UTDConnectionState.connected) return;
    _mediaResuming = true;
    _reconnect.onDisconnected();
    _setState(UTDConnectionState.reconnecting);
  }

  void _startRejoin({Duration firstWait = Duration.zero, bool networkBack = false}) {
    _mediaResuming = false;
    if (_rejoin != null) return;
    if (_pacer.haltedBy != null) {
      _setState(UTDConnectionState.disconnected);
      return;
    }
    if (rejoinTokenProvider == null && (_lastUrl == null || _lastToken == null) && debugDialer == null) {
      _setState(UTDConnectionState.disconnected);
      return;
    }
    if (!_reconnect.isOutageOpen) _reconnect.onDisconnected();
    final droppedAt = _reconnect.disconnectedAt ?? _now();
    _micWantedBeforeDrop = micEnabled.value;
    micEnabled.value = false;
    _setState(UTDConnectionState.reconnecting);

    final coordinator = UTDRejoinCoordinator(
      mint: _mintForRejoin,
      dial: _dialForRejoin,
      schedule: schedule,
      minFirstWait: firstWait,
      networkBack: networkBack,
      // Without a way to mint a fresh token the old one is replayed: that can
      // only work while it is still valid, so do not keep knocking for 20 minutes.
      maxAttempts: rejoinTokenProvider == null ? 3 : null,
      onSessionCooldown: () {
        if (_noteDuplicate()) {
          triggerForceExit(UTDForceExitReason.signedInElsewhere);
          return true;
        }
        return false;
      },
      shouldStop: () => _disposed || _leftOnPurpose || _forceExitFired,
      onProgress: (p) {
        if (!_rejoinProgress.isClosed) _rejoinProgress.add(p);
      },
      now: () => _now(),
      wait: _wait,
    );
    _rejoin = coordinator;
    unawaited(coordinator.run(droppedAt: droppedAt).then((outcome) => _onRejoinDone(coordinator, outcome)));
  }

  Future<UTDTokenResponse> _mintForRejoin() async {
    final provider = rejoinTokenProvider;
    if (provider != null) return provider();
    return UTDTokenResponse(token: _lastToken ?? '', url: _lastUrl ?? '', roomName: '', userToken: '');
  }

  Future<void> _dialForRejoin(UTDTokenResponse res) async {
    final dialer = debugDialer;
    if (dialer != null) return dialer(res);
    await _releaseCurrentRoom();
    final room = Room(roomOptions: _roomOptions);
    _room = room;
    _listener = room.createListener();
    _wire(_listener!);
    try {
      await room
          .connect(res.url, res.token, connectOptions: ConnectOptions(autoSubscribe: _autoSubscribe))
          .timeout(_connectTimeout);
    } catch (_) {
      await _releaseCurrentRoom();
      rethrow;
    }
    _lastUrl = res.url;
    _lastToken = res.token;
  }

  void _onRejoinDone(UTDRejoinCoordinator coordinator, UTDRejoinOutcome outcome) {
    if (!identical(_rejoin, coordinator)) return;
    _rejoin = null;
    lastRejoinError = coordinator.lastError;
    _completeRejoinWaiters(outcome == UTDRejoinOutcome.rejoined);
    if (_disposed) return;
    switch (outcome) {
      case UTDRejoinOutcome.rejoined:
        _setState(UTDConnectionState.connected);
        _refreshPermissions();
        _refreshRemotes();
        unawaited(_reconnect.onReconnected());
        unawaited(_afterRejoinAudio());
      case UTDRejoinOutcome.stopped:
        break;
      case UTDRejoinOutcome.refused:
        final err = coordinator.lastError;
        // The engine's final answer: no later connect() of the app asks again either (see stopDialing).
        if (err != null && !_pacer.isHalted) stopDialing(err);
        triggerForceExit(
          err is UTDBannedException
              ? UTDForceExitReason.banned
              : (err is UTDStreamException && err.code == UTDErrorCode.roomNotActive)
              ? UTDForceExitReason.roomClosed
              : UTDForceExitReason.refused,
        );
      case UTDRejoinOutcome.gaveUp:
        triggerForceExit(UTDForceExitReason.reconnectTimeout);
    }
  }

  /// The new media room is a new audio session: the microphone goes back first, THEN the routing is re-applied (the Bluetooth
  /// configuration is lost with the old session and the engine's own defaults come back: the media configuration without
  /// forced device routing). Skipped when the user had turned the speaker off.
  Future<void> _afterRejoinAudio() async {
    if (_micWantedBeforeDrop) await _restoreMic();
    if (_disposed || _leftOnPurpose || !speakerOn.value) return;
    await applyBluetoothAudioRouting();
  }

  /// After the engine's own recovery (a resume or a full restart) the microphone the user had on must still be published. A full
  /// restart re-publishes the local tracks; one that failed (the engine logs it and says it is back all the same, media_client 2.10.2)
  /// leaves a room that says `connected` and a microphone that is on in the UI and silent on the wire. Publish it again, once; if that
  /// fails too, the microphone state says off, so the UI does not lie.
  Future<void> _verifyMicAfterReconnect() async {
    if (_disposed || _leftOnPurpose || !micEnabled.value) return;
    final published = debugMicPublished?.call() ??
        (_room?.localParticipant?.audioTrackPublications.any((p) => p.track != null && !p.muted) ?? true);
    if (published) return;
    try {
      await (debugRepublishMic ?? () => setMicrophone(true))();
    } catch (_) {
      if (!_disposed) micEnabled.value = false;
    }
  }

  Future<void> _restoreMic() async {
    try {
      await setMicrophone(true);
    } catch (_) {
      /* the seat may not be ours any more: the user can raise the mic again */
    }
  }

  /// Test seam: feeds an engine disconnect reason through the same path the
  /// media engine event uses.
  @visibleForTesting
  void debugEngineDisconnected(DisconnectReason? reason) => _onEngineDisconnected(reason);

  /// Test seam: delivers a data message as the media client would, from [sender] (null: not from a participant).
  @visibleForTesting
  void debugReceiveData(List<int> bytes, {String? sender, String? id}) => _deliverData(bytes, sender, id);

  void _onData(DataReceivedEvent e) {
    if (e.topic == UTDMicState.topic) {
      _onMicState(e);
      return;
    }
    // A repeated DELIVERY of the same message is dropped before it is decoded. The SFU de-duplicates only what
    // participants send; a message injected through the server API has no sequence, and one was measured delivered 3x in
    // 76 ms (the same animation three times, a seat update three times). The engine puts a unique id in each message's
    // topic, so a repeat is identified exactly: two separate sends carry two ids and are both delivered. A message with
    // no id is always delivered.
    final id = e.topic == null || e.topic!.isEmpty ? null : e.topic;
    if (_isDuplicateDelivery(id)) return;
    // The identity the SERVER stamped on the packet; the participant looked up by it is null whenever the room has no entry
    // for the sender at that moment (not registered yet, already gone), which must not read as "no sender at all".
    _deliverData(e.data, e.senderIdentity ?? e.participant?.identity, id);
  }

  // ── The mic state of a host who plays a song (topic `utd.mic_state`) ──

  bool _micHeld = false;
  DateTime? _micStateSentAt;
  Timer? _micStateTimer;

  /// Test seam: the clock of the mic-state rate limit.
  @visibleForTesting
  DateTime Function() debugMicStateNow = DateTime.now;

  void _onDataEvent(DataReceivedEvent e) {
    _onData(e);
    // the reserved topic of the mic state is the SDK's own: the app never sees it
    if (e.topic != UTDMicState.topic) _events.add(e);
  }

  void _onMuteHold(TrackMuteHoldChangedEvent e) {
    if (e.participant.identity != localParticipant?.identity) return;
    _micHeld = e.held;
    _scheduleMicStateBroadcast();
    _events.add(e);
  }

  /// Test seam: runs a media-client data event through the same handler as a live one (the app's `events` included).
  @visibleForTesting
  void debugDataEvent(DataReceivedEvent e) => _onDataEvent(e);

  /// Test seam: a mute-hold event of the media client.
  @visibleForTesting
  void debugMuteHold(TrackMuteHoldChangedEvent e) => _onMuteHold(e);

  /// Test seam: a participant left the room.
  @visibleForTesting
  void debugParticipantLeft(String identity) => _setMutedByMessage(identity, false);

  void _onMicState(DataReceivedEvent e) {
    // Only the identity the SERVER stamped on the packet counts, and a message only ever speaks about its own sender.
    final sender = e.senderIdentity;
    if (sender == null || sender.isEmpty) return;
    if (sender == localParticipant?.identity) return;
    final muted = UTDMicState.decode(e.data);
    if (muted == null) return;
    _setMutedByMessage(sender, muted);
  }

  void _setMutedByMessage(String identity, bool muted) {
    if (_disposed) return;
    final now = mutedByMessage.value;
    if (now.contains(identity) == muted) return;
    mutedByMessage.value = muted ? {...now, identity} : ({...now}..remove(identity));
  }

  void _scheduleMicStateBroadcast() {
    if (_disposed) return;
    final last = _micStateSentAt;
    final wait = last == null ? Duration.zero : UTDMicState.minInterval - debugMicStateNow().difference(last);
    _micStateTimer?.cancel();
    if (wait <= Duration.zero) {
      _sendMicState(null);
    } else {
      _micStateTimer = Timer(wait, () => _sendMicState(null));
    }
  }

  /// A participant joined: if this device is a muted host playing a song, it is told the state right away (and only it).
  void _tellMicStateTo(String identity) {
    if (!_micHeld || identity.isEmpty) return;
    _sendMicState([identity]);
  }

  void _sendMicState(List<String>? to) {
    final lp = localParticipant;
    if (lp == null || _disposed) return;
    if (to == null) _micStateSentAt = debugMicStateNow();
    unawaited(
      lp
          .publishData(UTDMicState.encode(_micHeld), reliable: true, destinationIdentities: to, topic: UTDMicState.topic)
          .timeout(_publishDataTimeout)
          .catchError((Object _) {}),
    );
  }

  /// Test seam: the local microphone is (not) held muted by a song: runs the broadcast of the state.
  @visibleForTesting
  void debugMicStateHeld(bool held) {
    _micHeld = held;
    _scheduleMicStateBroadcast();
  }

  /// Test seam: a participant joined.
  @visibleForTesting
  void debugParticipantJoined(String identity) => _tellMicStateTo(identity);

  static const int _maxRememberedMessageIds = 512;
  final _seenIds = <String>{};
  final _seenOrder = <String>[];

  /// Test seam: the duplicate check, so the rule (drop a repeated DELIVERY, never a distinct send) can be asserted.
  @visibleForTesting
  bool debugIsDuplicateDelivery(String? id) => _isDuplicateDelivery(id);

  bool _isDuplicateDelivery(String? id) {
    if (id == null || id.isEmpty) return false;
    if (!_seenIds.add(id)) return true;
    _seenOrder.add(id);
    if (_seenOrder.length > _maxRememberedMessageIds) _seenIds.remove(_seenOrder.removeAt(0));
    return false;
  }

  /// Test seam: a room metadata update, as the media engine delivers it.
  @visibleForTesting
  void debugEmitMetadata(String metadata) {
    if (!_metadata.isClosed) _metadata.add(metadata);
  }

  /// Test seam: runs a real media-client event through the same path as a live one.
  @visibleForTesting
  void debugReceiveEvent(DataReceivedEvent e) => _onData(e);

  /// The largest `count` a participant's own room command may carry (a server may send more).
  static const int maxParticipantCommandCount = 999;

  static bool _ownCommandOf(String type, String sender, Map<String, dynamic> data) {
    if (type != kUTDRoomCommandType && !utdIsLegacyCommandType(type)) return false;
    if (data['sender_id'] != sender) return false;
    final count = data['count'];
    return count == null || (count is num && count <= maxParticipantCommandCount);
  }

  void _deliverData(List<int> bytes, String? sender, [String? id]) {
    if (_disposed || _data.isClosed) return;
    try {
      final map = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      // The engine's own `_` messages (`_banned`, `_role_change`, `_chat_lock`, ...) are the SERVER's: a participant can publish any frame,
      // and must not be able to say "you are banned" or "this user is the host" in the server's name. Both planes are fed from here.
      // The SDK's own participant-to-participant messages (the room commands, and the form of the predecessor package) are sent by a participant: they
      // stay, in his own name only (`sender_id` is the sender the transport proved) and with a count a person could have sent.
      if (reservedFrameRefusal(map, sender, allow: _ownCommandOf) != null) return;
      if (!_frames.isClosed) _frames.add(UTDDataFrame(payload: map, senderIdentity: sender, id: id));
      _data.add(map);
    } catch (_) {
      // A non-JSON / non-UTF8 app payload: ignore for the typed plane (it is
      // still delivered raw via [events] as the DataReceivedEvent).
    }
  }

  void _setState(UTDConnectionState s) {
    if (_disposed) return;
    if (connectionState.value != s) connectionState.value = s;
    final isUp = s == UTDConnectionState.connected;
    if (connected.value != isUp) connected.value = isUp;
    if (s == UTDConnectionState.reconnecting) {
      _startRecoveryWatch();
    } else {
      _stopRecoveryWatch();
    }
  }

  // ── Recovery watch (0.5.3): the network coming back, and an engine that says it is back but never tells us ──

  /// After the network returns while the room is `reconnecting` and the media engine's own resume has not brought the session
  /// back within this time, the SDK stops waiting for the engine's backoff (up to 7 s between attempts, and an attempt that hangs
  /// for seconds on a dead network) and dials the room itself, at once. A resume that succeeds sooner is left alone.
  Duration networkResumeGrace = const Duration(seconds: 3);

  /// After the network returns while the SDK's own redial is waiting between attempts, the wait is cut short after this
  /// settle time (a network that just came up is not usable in the first moments).
  Duration networkSettle = const Duration(seconds: 1);

  /// The media engine's signal is connected but the room is still `reconnecting` for this long: the engine finished its own
  /// restart without the event that says so (measured: a restart whose republish of the microphone failed left the room
  /// `reconnecting` for more than 100 s on a working network). The SDK dials the room itself. 25 s: the engine's own 10 s wait for
  /// the peer connection, plus the re-publish of the local tracks it does one after the other before it says it is back (each
  /// publish waits up to 10 s: a microphone and a camera can take 20 s), so a healthy recovery is never cut.
  ///
  /// The same rule keeps [networkResumeGrace] from cutting a resume that is making progress: when the grace ends and the engine's
  /// signal is already connected (the resume is past the signal and waiting for ICE), the SDK waits for the engine instead
  /// and this rule is the limit.
  Duration engineStuckAfter = const Duration(seconds: 25);

  /// How often the stuck check runs while `reconnecting`.
  Duration engineStuckPoll = const Duration(seconds: 1);

  /// Test seam: the network as a stream of "online" values, instead of the platform's connectivity events.
  @visibleForTesting
  Stream<bool>? debugNetwork;

  /// Test seam: whether the media engine says its signal is connected (instead of reading the live room).
  @visibleForTesting
  bool Function()? debugEngineConnected;

  /// Test seam: whether a local microphone track is published (instead of reading the live room).
  @visibleForTesting
  bool Function()? debugMicPublished;

  /// Test seam: replaces the publish of the microphone after the engine's recovery.
  @visibleForTesting
  Future<void> Function()? debugRepublishMic;

  final StreamController<UTDRecoveryTakeover> _takeovers = StreamController<UTDRecoveryTakeover>.broadcast();

  /// One event each time the SDK dials the room itself instead of waiting for the media engine (0.5.3): why, and what the engine was
  /// doing. For logs and for measuring how often a takeover cuts a resume that would have worked.
  Stream<UTDRecoveryTakeover> get takeovers => _takeovers.stream;

  bool get _engineSignalConnected => debugEngineConnected?.call() ?? (_room?.connectionState == ConnectionState.connected);
  DateTime? _networkBackAt;

  StreamSubscription<bool>? _netSub;
  Timer? _graceTimer;
  Timer? _stuckTimer;
  DateTime? _engineUpSince;

  bool get _canRedial =>
      _pacer.haltedBy == null &&
      (rejoinTokenProvider != null || (_lastUrl != null && _lastToken != null) || debugDialer != null);

  Stream<bool> _platformNetwork() {
    try {
      WidgetsBinding.instance; // throws without a Flutter binding (a plain Dart test): the platform stream cannot start then
      return Connectivity().onConnectivityChanged.map((r) => r.isNotEmpty && !r.contains(ConnectivityResult.none));
    } catch (_) {
      return const Stream<bool>.empty();
    }
  }

  void _startRecoveryWatch() {
    if (_stuckTimer != null || _disposed || !schedule.enabled) return;
    _engineUpSince = null;
    try {
      _netSub = (debugNetwork ?? _platformNetwork()).listen(_onNetwork, onError: (Object _) {});
    } catch (_) {
      /* no Flutter binding (a plain Dart test): the stuck check below still runs */
    }
    _stuckTimer = Timer.periodic(engineStuckPoll, (_) => _checkEngineStuck());
  }

  void _stopRecoveryWatch() {
    _stuckTimer?.cancel();
    _stuckTimer = null;
    _graceTimer?.cancel();
    _graceTimer = null;
    _engineUpSince = null;
    final sub = _netSub;
    _netSub = null;
    if (sub != null) unawaited(sub.cancel());
  }

  void _onNetwork(bool online) {
    if (!online || _disposed || connectionState.value != UTDConnectionState.reconnecting) return;
    if (_leftOnPurpose || _forceExitFired) return;
    final rejoin = _rejoin;
    _networkBackAt = _now();
    _graceTimer?.cancel();
    if (rejoin != null) {
      _graceTimer = Timer(networkSettle, rejoin.kick);
      return;
    }
    if (!_canRedial) return;
    _graceTimer = Timer(networkResumeGrace, () {
      // The engine is past the signal and waiting for ICE: it is making progress, and the stuck rule is the limit.
      if (_engineSignalConnected) return;
      _takeOverRecovery(UTDTakeoverReason.networkBack);
    });
  }

  void _checkEngineStuck() {
    if (_disposed || connectionState.value != UTDConnectionState.reconnecting || _rejoin != null) {
      _engineUpSince = null;
      return;
    }
    final up = _engineSignalConnected;
    if (!up) {
      _engineUpSince = null;
      return;
    }
    final since = _engineUpSince ??= _now();
    if (_now().difference(since) >= engineStuckAfter) _takeOverRecovery(UTDTakeoverReason.engineStuck);
  }

  /// The media engine's own recovery is not bringing the session back in time: the SDK dials now (fresh token, a new room).
  void _takeOverRecovery(UTDTakeoverReason reason) {
    if (_disposed || _leftOnPurpose || _forceExitFired || _rejoin != null) return;
    if (connectionState.value != UTDConnectionState.reconnecting || !_canRedial) return;
    final since = _reconnect.disconnectedAt;
    final takeover = UTDRecoveryTakeover(
      reason: reason,
      engineWasResuming: _mediaResuming,
      engineSignalConnected: _engineSignalConnected,
      sinceDrop: since == null ? null : _now().difference(since),
      sinceNetworkBack: _networkBackAt == null ? null : _now().difference(_networkBackAt!),
    );
    if (kDebugMode) debugPrint('[UTDRoom] recovery takeover: $takeover');
    if (!_takeovers.isClosed) _takeovers.add(takeover);
    _graceTimer?.cancel();
    _graceTimer = null;
    _engineUpSince = null;
    _startRejoin(networkBack: true);
  }

  /// Test seam: the permissions [_refreshPermissions] reads instead of the local participant's.
  @visibleForTesting
  ParticipantPermissions? debugPermissions;

  @visibleForTesting
  void debugRefreshPermissions() => _refreshPermissions();

  void _refreshPermissions() {
    final p = debugPermissions ?? _room?.localParticipant?.permissions;
    canPublish.value = p?.canPublish ?? false;
    // Unknown (no local participant yet) is "allowed": a cache that has not been filled must never block a send.
    // A ban takes canPublishData away but never canSubscribe: the media client's default (all-false) object, read before the
    // join answer is applied, has both false and must never look like a ban.
    canPublishData.value = p == null ? true : (p.canPublishData || !p.canSubscribe);
  }

  void _refreshRemotes() {
    remoteParticipants.value = _room?.remoteParticipants.values.toList(growable: false) ?? const [];
  }

  void _syncLocalMic(Participant participant, TrackPublication publication, {required bool micOn}) {
    if (_disposed) return;
    if (publication.source != TrackSource.microphone) return;
    if (participant.identity != _room?.localParticipant?.identity) return;
    if (micEnabled.value != micOn) micEnabled.value = micOn;
  }

  Timer? _removalFallback;

  /// How long a removal with no reason waits for the data message that names it before it is reported as
  /// [UTDForceExitReason.banned]. Short on purpose: the message is already on its way, and the user is already out of the room.
  Duration removalReasonGrace = const Duration(milliseconds: 1500);

  /// Funnel for a server-driven removal. Deduped — only the first reason wins —
  /// so the `_banned`/`_kicked` data message and the participant-removed
  /// disconnect that follows can't double-fire.
  void triggerForceExit(UTDForceExitReason reason) {
    if (_forceExitFired || _disposed) return;
    _forceExitFired = true;
    _setState(UTDConnectionState.forceExit);
    if (!_forceExit.isClosed) _forceExit.add(reason);
  }

  // ── Publish gating ──

  int _opEpoch = 0;
  final Set<Future<void>> _pendingPublishOps = {};

  /// Resolve once the server has granted publish ([canPublish] is true), or
  /// throw [UTDStreamException] (`publishDenied`) after a bounded wait. Calls
  /// (whose join token already grants publish) resolve instantly.
  Future<void> _awaitPublishGrant() async {
    if (canPublish.value) return;
    final completer = Completer<void>();
    void onChange() {
      if (canPublish.value && !completer.isCompleted) completer.complete();
    }

    canPublish.addListener(onChange);
    try {
      await completer.future.timeout(
        publishGrantTimeout,
        onTimeout:
            () =>
                throw const UTDStreamException(
                  'Publish was not granted by the server in time',
                  code: UTDErrorCode.publishDenied,
                ),
      );
    } finally {
      canPublish.removeListener(onChange);
    }
  }

  /// Invalidate any queued publish and await ALL in-flight ones (mic, camera,
  /// screen share). MUST run on room leave BEFORE disconnect, so a local track
  /// can't be disposed underneath a publish that already passed the entry guards.
  Future<void> cancelPendingPublish() async {
    _opEpoch++;
    for (final op in _pendingPublishOps.toList()) {
      try {
        await op;
      } catch (_) {
        /* surfaced by the op itself; teardown proceeds */
      }
    }
    _pendingPublishOps.clear();
  }

  /// Shared publish path for mic/camera/screen share. The op-epoch is captured
  /// BEFORE the cancellable grant wait and re-checked after it, so a leave/
  /// dispose during the wait actually cancels the publish (and never flips the
  /// flag or touches a torn-down room). Every in-flight op is tracked so
  /// [cancelPendingPublish] can await it before teardown.
  Future<void> _setPublish({
    required bool enabled,
    required ValueNotifier<bool> flag,
    required String what,
    required Future<void> Function(LocalParticipant lp) apply,
  }) async {
    final lp = localParticipant;
    if (lp == null) {
      if (!enabled) return;
      throw const UTDStreamException('Not connected to a room', code: UTDErrorCode.notConnected);
    }
    final epoch = _opEpoch; // capture before any await (#2)
    if (enabled) {
      if (!_isConnected) {
        throw const UTDStreamException('Room is not connected', code: UTDErrorCode.notConnected);
      }
      await _awaitPublishGrant();
      if (_disposed || epoch != _opEpoch) return; // cancelled during grant wait
    }
    Future<void>? op;
    try {
      op = apply(lp).timeout(_mediaOpTimeout);
      _pendingPublishOps.add(op);
      await op;
      if (_disposed || epoch != _opEpoch) return;
      flag.value = enabled;
    } catch (e) {
      if (_disposed || epoch != _opEpoch) return;
      if (e is UTDStreamException) rethrow;
      throw publishFailure(what, e);
    } finally {
      if (op != null) _pendingPublishOps.remove(op);
    }
  }

  /// The exception a failed publish is reported as. A publish that did not finish in time is a `timeout` (the media engine did not
  /// answer; a refusal would have come back quickly), everything else stays `publish_denied`.
  @visibleForTesting
  static UTDStreamException publishFailure(String what, Object e) => UTDStreamException(
    _isTimeout(e) ? 'Timed out setting $what: $e' : 'Failed to set $what: $e',
    code: _isTimeout(e) ? UTDErrorCode.timeout : UTDErrorCode.publishDenied,
  );

  // `.timeout()` throws the Dart one; the media client has its own TimeoutException of the same name.
  static bool _isTimeout(Object e) => e is dart_async.TimeoutException || e is TimeoutException;

  /// Enable/disable the local microphone.
  ///
  /// Enabling requires a connected room and waits for the server publish grant
  /// first; [micEnabled] flips only after the SFU accepts the track — never
  /// optimistically. Disabling is always allowed. Throws [UTDStreamException]
  /// (`notConnected`) if enabling without a connected room.
  Future<void> setMicrophone(bool enabled) => _serialMic(
    () => _setPublish(
      enabled: enabled,
      flag: micEnabled,
      what: 'microphone',
      apply: (lp) => lp.setMicrophoneEnabled(enabled),
    ),
  );

  // One microphone operation at a time: [setMicrophone], [publishMicrophoneMuted] and [releaseMicrophone] never overlap. Without it an
  // unmute that arrives while the muted capture is still being published either publishes a second microphone track or finds the track
  // not yet muted and leaves the user shown as open while silent.
  // An operation that finds nothing in flight starts at once, in the caller's own zone (a test's fake async clock included).
  Future<void>? _micInFlight;
  Future<T> _serialMic<T>(Future<T> Function() op) {
    final prev = _micInFlight;
    final run = prev == null ? op() : prev.then((_) => op());
    final tail = run.then((_) {}, onError: (_) {});
    _micInFlight = tail;
    unawaited(tail.whenComplete(() {
      if (identical(_micInFlight, tail)) _micInFlight = null;
    }));
    return run;
  }

  final ValueNotifier<bool> _mutedMicPrepared = ValueNotifier(false);

  /// Publishes [track] MUTED: the native track is disabled BEFORE anything can send it (it sends silence from the first frame), then the
  /// track is published and muted for the room. Disabling is done on the native track itself, not through `Track.disable()`, which does
  /// nothing on a track that has not been started (a track is started by its publish) in a media client older than the one that fixed it:
  /// the track was then published enabled and sent the microphone until the mute.
  @visibleForTesting
  static Future<void> publishTrackMuted(LocalAudioTrack track, Future<LocalTrackPublication<LocalAudioTrack>> Function(LocalAudioTrack track) publish) async {
    track.mediaStreamTrack.enabled = false;
    await track.disable();
    final pub = await publish(track);
    await pub.mute(stopOnMute: false);
  }

  /// Test seam: replaces the media operation of [publishMicrophoneMuted] (the grant wait and the epoch checks stay real).
  @visibleForTesting
  Future<void> Function(LocalParticipant lp)? debugPublishMutedMicrophone;

  /// Test seam: replaces the creation of the microphone track of [publishMicrophoneMuted] (the rest of the real path runs).
  @visibleForTesting
  Future<LocalAudioTrack> Function([AudioCaptureOptions? options])? debugCreateMicrophoneTrack;

  /// Publishes the local microphone track **muted** (capture open, no microphone sample is sent until unmute: the track is disabled before it
  /// is published, then muted for the room), so the echo canceller learns BEFORE the user opens the microphone and the first unmute is
  /// clean and instant. Waits for the server's publish grant like [setMicrophone] (a user who may not publish gets nothing published and
  /// the call throws `publishDenied`); nothing happens when a microphone track is already published. [micEnabled] stays false: the user
  /// is muted; [setMicrophone] (true) then unmutes the track already open. Close it with [releaseMicrophone].
  Future<void> publishMicrophoneMuted() => _serialMic(() => _setPublish(
    enabled: true,
    flag: _mutedMicPrepared,
    what: 'microphone',
    apply: (lp) async {
      final seam = debugPublishMutedMicrophone;
      if (seam != null) return seam(lp);
      if (lp.getTrackPublicationBySource(TrackSource.microphone) != null) return;
      final track = await (debugCreateMicrophoneTrack ?? LocalAudioTrack.create)(_roomOptions.defaultAudioCaptureOptions);
      try {
        if (lp.getTrackPublicationBySource(TrackSource.microphone) != null) {
          await track.stop(); // the user opened the microphone while this capture was starting: theirs stays
          return;
        }
        await publishTrackMuted(track, (t) => lp.publishAudioTrack(t, publishOptions: _roomOptions.defaultAudioPublishOptions));
      } catch (_) {
        await track.stop();
        rethrow;
      }
    },
  ));

  /// Closes the microphone for real: the track is unpublished and its capture stopped (the system microphone indicator goes off), whether
  /// the user was muted or not. For a user who left the seat or the room, or was refused it. A later [setMicrophone] publishes a new track.
  Future<void> releaseMicrophone() => _serialMic(() async {
        final lp = localParticipant;
        micEnabled.value = false;
        if (lp == null) return;
        // every microphone publication, not just the first
        final pubs = lp.audioTrackPublications.where((p) => p.source == TrackSource.microphone).toList();
        for (final pub in pubs) {
          try {
            await lp.removePublishedTrack(pub.sid);
          } catch (_) {
            // the room is going away or the track is gone already: nothing is left to close
          }
        }
      });

  /// Enable/disable the local camera (same publish-grant gating as the mic).
  Future<void> setCamera(bool enabled) =>
      _setPublish(
        enabled: enabled,
        flag: cameraEnabled,
        what: 'camera',
        apply: (lp) async {
          await lp.setCameraEnabled(enabled);
          if (enabled) await ensureVideoProcessorAttached();
        },
      );

  /// Enable/disable local screen share. Gated like the mic/camera. On iOS this
  /// requires a configured Broadcast Upload Extension.
  Future<void> setScreenShare(bool enabled) => _setPublish(
    enabled: enabled,
    flag: screenShareEnabled,
    what: 'screen share',
    apply: (lp) => lp.setScreenShareEnabled(enabled),
  );

  /// The video options this room was made with, or null (the options it always had).
  UTDVideoOptions? get videoOptions => _videoOptions;

  /// A listener on the media room of this session (the events of the room itself, including those that [events] does not forward), or null when there is no room. The caller disposes it.
  EventsListener<RoomEvent>? createRoomListener() => _room?.createListener();

  /// Switch between the front and back camera by flipping the capture position
  /// (a no-arg restart would reuse the same camera).
  Future<void> switchCamera() async {
    final lp = _room?.localParticipant;
    if (lp == null) return;
    final track =
        lp.videoTrackPublications
            .where((p) => p.track != null)
            .map((p) => p.track)
            .whereType<LocalVideoTrack>()
            .firstOrNull;
    if (track == null) return;
    final opts = track.currentOptions;
    final current = opts is CameraCaptureOptions ? opts.cameraPosition : CameraPosition.front;
    final next = current == CameraPosition.front ? CameraPosition.back : CameraPosition.front;
    await track.setCameraPosition(next);
    // the restart of the track drops the processor: beauty and filters come back with the flip
    await ensureVideoProcessorAttached();
  }

  /// RTT in milliseconds measured on the session's selected ICE candidate pair, or
  /// null when there is no session or no measurement yet. Read from the TRANSPORT
  /// (through a published track's handle: a local sender when publishing, otherwise
  /// any remote receiver) so a listener, who publishes nothing, still has a latency.
  Future<double?> transportRttMs() async {
    final reports = await _rawStatsReports();
    if (reports.isEmpty) return null;
    return utdRttMsFromStats(reports);
  }

  /// The path of the media (the kinds of the selected candidate pair, the protocol, the audio byte totals), or null when there is no
  /// session or the stats say nothing. Read from the same transport as [transportRttMs].
  Future<UTDPathFacts?> readPathFacts() async {
    final reports = await _rawStatsReports();
    if (reports.isEmpty) return null;
    return utdPathFactsFromStats(reports);
  }

  Future<List<rtc.StatsReport>> _rawStatsReports() async {
    final room = _room;
    if (room == null) return const [];
    try {
      final local = room.localParticipant;
      if (local != null) {
        for (final pub in local.audioTrackPublications) {
          final sender = pub.track?.sender;
          if (sender != null) return await sender.getStats();
        }
      }
      for (final participant in room.remoteParticipants.values) {
        for (final pub in participant.audioTrackPublications) {
          final receiver = pub.track?.receiver;
          if (receiver != null) return await receiver.getStats();
        }
      }
    } catch (_) {
      /* a stats read must never cost anything else */
    }
    return const [];
  }

  /// Send a raw data message to the room (chat, effects or custom signalling). Throws
  /// [UTDStreamException] (`notConnected`) when there is no local participant.
  Future<void> sendData(List<int> data, {bool reliable = true, List<String>? destinationIdentities}) async {
    // [canPublishData] is only ever false after the local permissions were read from the server. The media server drops a banned device's data without an error, so the sender would see nothing. Say it.
    if (!canPublishData.value) {
      throw const UTDStreamException(
        'You may not send data in this room (writing ban)',
        statusCode: 403,
        code: UTDErrorCode.chatBanned,
        engineCode: 'chat_banned',
      );
    }
    final lp = _room?.localParticipant;
    if (lp == null) {
      throw const UTDStreamException('Not connected to a room', code: UTDErrorCode.notConnected);
    }
    await lp
        .publishData(Uint8List.fromList(data), reliable: reliable, destinationIdentities: destinationIdentities)
        .timeout(_publishDataTimeout);
  }

  /// Convenience: JSON-encode [data] and send it as a reliable data message.
  Future<void> sendJson(Map<String, dynamic> data, {bool reliable = true, List<String>? to}) =>
      sendData(utf8.encode(jsonEncode(data)), reliable: reliable, destinationIdentities: to);

  // ── Audio routing ──

  /// Route audio to the loudspeaker ([on] true) or the earpiece ([on] false).
  Future<void> setSpeakerOn(bool on) async {
    if (kIsWeb) return; // the browser manages routing
    if (audioProfile == UTDAudioProfile.media) {
      // OFF must SILENCE the room, not merely reroute: under the media profile neither platform routes a room to the earpiece
      // (iOS runs a playback session, Android USAGE_MEDIA under MODE_NORMAL), so the plain speakerphone toggle would be a
      // no-op with a lying icon. Disable every remote audio track too (current AND future: the new-track rule re-applies the
      // flag). State first, routing last and guarded: a routing hiccup must never leave the mute half-set.
      final muting = muteAllRemoteAudio(!on);
      speakerOn.value = on;
      try {
        await Hardware.instance.setSpeakerphoneOn(on);
      } catch (_) {
        /* routing is best-effort */
      }
      await muting;
      return;
    }
    await Hardware.instance.setSpeakerphoneOn(on);
    speakerOn.value = on;
  }

  /// Prefer a connected Bluetooth headset, falling back to the loudspeaker: the correct default for a public room. Re-call it
  /// on device changes. In the media profile it uses the platform recipe that keeps the room out of call mode.
  Future<void> setSpeakerPreferBluetooth() async {
    if (kIsWeb) return;
    await UTDAudioMode.preferBluetoothRouting(audioProfile);
    speakerOn.value = true;
  }

  /// THE Bluetooth fix: the media engine applies its own audio config during connect and when a local mic track is published,
  /// which makes [setSpeakerPreferBluetooth] a no-op (audio falls back to the earpiece). Re-applying the configuration with
  /// `forceHandleAudioRouting: true` lets WebRTC select devices so Bluetooth takes effect. In the media profile that is done
  /// WITHOUT entering communication mode (`MODE_NORMAL`, media stream and usage). Call it AFTER connect AND after the mic
  /// track is published, and again on a device change or a reconnect.
  Future<void> applyBluetoothAudioRouting() async {
    if (kIsWeb) return;
    if (await UTDAudioMode.applyBluetoothRouting(audioProfile)) speakerOn.value = true;
  }

  /// Mute or unmute all remote audio playback locally (does not affect the SFU).
  Future<void> muteAllRemoteAudio(bool mute) async {
    final ops = <Future<void>>[];
    for (final p in _room?.remoteParticipants.values ?? const <RemoteParticipant>[]) {
      for (final pub in p.audioTrackPublications) {
        ops.add(mute ? pub.disable() : pub.enable());
      }
    }
    allRemoteAudioMuted.value = mute;
    await Future.wait(ops);
  }

  void _enforceRemoteMuteOnNewTrack(TrackSubscribedEvent e) {
    if (_disposed || !allRemoteAudioMuted.value) return;
    if (e.publication.source != TrackSource.microphone) return;
    if (e.participant.identity == _room?.localParticipant?.identity) return;
    e.publication.disable();
  }

  // ── Teardown ──

  /// Leave the room but keep this object reusable.
  Future<void> disconnect() async {
    _releaseAudio();
    _dialEpoch++;
    _leftOnPurpose = true;
    _removalFallback?.cancel(); // a user who has left must never be told he was banned
    _removalFallback = null;
    _rejoin?.cancel();
    await cancelPendingPublish();
    await _releaseCurrentRoom();
    if (!_disposed && !_forceExitFired) _setState(UTDConnectionState.disconnected);
  }

  Future<void> _releaseCurrentRoom() async {
    _unregisterLifecycle();
    _listener?.dispose();
    _listener = null;
    final room = _room;
    _room = null;
    if (room != null) await _teardownRoom(room);
  }

  Future<void> _teardownRoom(Room room) async {
    try {
      await room.disconnect();
    } catch (_) {
      /* non-fatal */
    }
    try {
      await room.dispose();
    } catch (_) {
      /* non-fatal */
    }
  }

  // ---------------------------------------------------------------------------
  // Video: the processor and the background (LV-21)
  // ---------------------------------------------------------------------------

  /// Test seams: the local camera track, and the remote video publications, without a connected room.
  @visibleForTesting
  LocalVideoTrack? debugCameraTrack;
  @visibleForTesting
  Iterable<TrackPublication> Function()? debugRemoteVideoPublications;

  LocalVideoTrack? _cameraTrack() {
    final forced = debugCameraTrack;
    if (forced != null) return forced;
    final lp = _room?.localParticipant;
    if (lp == null) return null;
    for (final pub in lp.videoTrackPublications) {
      final t = pub.track;
      if (t is LocalVideoTrack && pub.source == TrackSource.camera) return t;
    }
    return null;
  }

  /// Puts the video processor (beauty, filters) back on the camera track when it lost it. `utd_media_client` drops the processor when a camera track restarts: a camera flip, a camera
  /// turned on again, a redial that publishes again. The factory of [UTDVideoOptions.processorFactory] is asked with the entitlement of the token ([videoEffectsEntitled]); a factory that
  /// returns its session's own instance gives the track back the current state of the effects.
  ///
  /// Idempotent: nothing happens without a factory, without a camera track, when the track has the processor, or after [dispose].
  Future<void> ensureVideoProcessorAttached() {
    // One at a time: turning the camera on raises the unmute event, and a flip and an unmute can come together; two calls must not build two processors.
    final running = _attaching;
    if (running != null) {
      // The attach in flight belongs to the track it began with. If the camera track is another one now (a flip made a new track), the call waits for it and looks again: the new
      // track must not stay without a processor because it joined an attach for the old one.
      if (identical(_attachingTrack, _cameraTrack())) return running;
      return running.then((_) => ensureVideoProcessorAttached());
    }
    _attachingTrack = _cameraTrack();
    final run = _attachVideoProcessor().whenComplete(() {
      _attaching = null;
      _attachingTrack = null;
    });
    _attaching = run;
    return run;
  }

  LocalVideoTrack? _attachingTrack;
  Future<void>? _attaching;

  Future<void> _attachVideoProcessor() async {
    final factory = _videoOptions?.processorFactory;
    if (factory == null || _disposed) return;
    final track = _cameraTrack();
    if (track == null) return;
    final entitled = videoEffectsEntitled;
    if (track.processor != null && _processorEntitled == entitled) return;
    try {
      final processor = factory(entitled);
      if (processor == null) return;
      await track.setProcessor(processor);
      _processorEntitled = entitled;
    } catch (e) {
      if (kDebugMode) debugPrint('[UTDRoom] video processor attach failed (non-fatal): $e');
    }
  }

  _LifecycleObserver? _lifecycle;

  /// True while the remote video is switched off because the app is in the background.
  bool _remoteVideoPaused = false;

  /// Test seams: the state of the app, and the registration of the observer.
  @visibleForTesting
  AppLifecycleState? Function()? debugLifecycleState;
  @visibleForTesting
  void debugRegisterLifecycle() => _registerLifecycle();

  AppLifecycleState? _appState() {
    final forced = debugLifecycleState;
    if (forced != null) return forced();
    try {
      return WidgetsBinding.instance.lifecycleState;
    } catch (_) {
      return null;
    }
  }

  void _registerLifecycle() {
    final o = _videoOptions;
    if (o == null || !o.pauseVideoInBackground) return;
    if (_lifecycle == null) {
      final observer = _LifecycleObserver(handleAppLifecycleState);
      try {
        WidgetsBinding.instance.addObserver(observer);
        _lifecycle = observer;
      } catch (_) {
        // no widgets binding (a plain Dart test): nothing to observe
      }
    }
    // The room is made again by a redial while the app may have gone to the background or come back: the event of that moment was not seen. Start from the state the app is in now.
    // The publications of this room are not known to have been told anything (a new room's are enabled; the old room's were told by the old state): so the state is applied to all of
    // them, whatever the flag says.
    final state = _appState();
    if (state == AppLifecycleState.paused) {
      _remoteVideoPaused = false;
      handleAppLifecycleState(state!);
    } else if (state == AppLifecycleState.resumed) {
      _remoteVideoPaused = true;
      handleAppLifecycleState(state!);
    }
  }

  void _unregisterLifecycle() {
    final observer = _lifecycle;
    if (observer == null) return;
    _lifecycle = null;
    try {
      WidgetsBinding.instance.removeObserver(observer);
    } catch (_) {}
  }

  /// `paused` switches every remote video publication off (never the audio), except in picture-in-picture; `resumed` switches them on. Only for a room made with [UTDVideoOptions] and
  /// [UTDVideoOptions.pauseVideoInBackground].
  @visibleForTesting
  void handleAppLifecycleState(AppLifecycleState state) {
    final o = _videoOptions;
    if (_disposed || o == null || !o.pauseVideoInBackground) return;
    switch (state) {
      case AppLifecycleState.paused:
        if (!(o.inPictureInPicture?.call() ?? false)) _setRemoteVideoPaused(true);
      case AppLifecycleState.resumed:
        _setRemoteVideoPaused(false);
      default:
        break;
    }
  }

  void _setRemoteVideoPaused(bool paused) {
    if (_remoteVideoPaused == paused) return;
    _remoteVideoPaused = paused;
    final pubs = debugRemoteVideoPublications?.call() ??
        [
          for (final p in _room?.remoteParticipants.values ?? const <RemoteParticipant>[]) ...p.videoTrackPublications,
        ];
    for (final pub in pubs) {
      if (paused) {
        _disableQuietly(pub);
      } else {
        try {
          if (pub is RemoteTrackPublication) unawaited(pub.enable());
        } catch (_) {}
      }
    }
  }

  void _disableQuietly(TrackPublication pub) {
    try {
      if (pub is RemoteTrackPublication) unawaited(pub.disable());
    } catch (_) {
      // a publication torn down on the way must not stop the others
    }
  }

  /// Test seam: a remote video track was subscribed.
  @visibleForTesting
  void debugOnRemoteVideoSubscribed(TrackPublication pub) {
    if (_remoteVideoPaused) _disableQuietly(pub);
  }

  /// Dispose everything. The object must not be used afterwards.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _unregisterLifecycle();
    unawaited(foreground.dispose());
    _commands?.dispose();
    _releaseAudio();
    _opEpoch++;
    _rejoin?.cancel();
    _removalFallback?.cancel();
    _stopRecoveryWatch();
    unawaited(_takeovers.close());
    _reconnect.dispose();
    _micStateTimer?.cancel();
    _listener?.dispose();
    _listener = null;
    final room = _room;
    _room = null;
    if (room != null) await _teardownRoom(room);
    await _events.close();
    await _data.close();
    await _metadata.close();
    await _forceExit.close();
    await _rejoinProgress.close();
    connectionState.dispose();
    connected.dispose();
    canPublish.dispose();
    canPublishData.dispose();
    unawaited(_frames.close());
    micEnabled.dispose();
    cameraEnabled.dispose();
    speakerOn.dispose();
    allRemoteAudioMuted.dispose();
    remoteParticipants.dispose();
    activeSpeakers.dispose();
    screenShareEnabled.dispose();
  }
}

class _LifecycleObserver with WidgetsBindingObserver {
  _LifecycleObserver(this._onState);
  final void Function(AppLifecycleState) _onState;
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _onState(state);
}
