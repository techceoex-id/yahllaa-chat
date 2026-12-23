import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;
import 'package:utd_media_client/utd_media_client.dart';

import '../api/utd_api.dart';
import '../core/connection_state.dart';
import '../core/device_info.dart';
import '../quality/quality_reporter.dart';
import '../core/token_renewal.dart';
import '../audio/audio_mode.dart';
import '../foreground/foreground_service.dart';
import '../core/utd_room.dart';
import '../core/rejoin_coordinator.dart';
import '../models.dart';
import 'utd_event_handler.dart';

/// Shared base for every session type: owns the [UTDRoom] and re-exposes its
/// headless state two ways — as `ValueListenable`s + a raw event stream
/// (reactive), and via a single assignable [UTDStreamEventHandler] (imperative).
/// Concrete sessions add the per-type control surface (call lifecycle, stage,
/// seats) and feed the handler with typed events.
abstract class UTDSession {
  UTDSession({required this.api, required this.type, UTDRoom? room})
    : room = room ??
          UTDRoom(
            adaptiveStream: true,
            dynacast: true,
            // Only a 1:1 call is a phone call; an audio room and a live stream are media (never communication mode).
            audioProfile: type.isCall ? UTDAudioProfile.call : UTDAudioProfile.media,
            // Only an audio room keeps the microphone alive in the background by default.
            foregroundService: type == UTDStreamType.audioRoom
                ? UTDForegroundServiceConfig.enabledDefault
                : UTDForegroundServiceConfig.disabled,
          ) {
    _wireCommon();
  }

  @protected
  final UTDApi api;

  /// The product type this session serves.
  final UTDStreamType type;

  /// The headless the media engine room wrapper backing this session.
  final UTDRoom room;

  UTDStreamEventHandler? _handler;
  UTDTokenRenewal? _renewal;

  /// Turns on recovery for this session: after a drop the SDK redials on the published schedule with a FRESH token that your server
  /// mints ([tokenProvider], asked with [rejoinRequest]), and the user token (the bearer of every privileged call)
  /// is renewed ahead of its expiry.
  ///
  /// [rejoinRequest] is the request of the first join marked as a redial (`rejoin: true`, and `joinOnly: true` for a guest, so a
  /// closed room is not recreated); the client builds it in the joins. [userTokenExpiresIn] is the lifetime in seconds of the token the
  /// session started with.
  ///
  /// The user token is renewed through a LIGHT session request (it claims no session and touches no room); the room request is used
  /// only to redial. Both go to your server, never anywhere else. Both stop when the session ends (leave, force-exit, dispose). A 401
  /// on a privileged call renews once and repeats the call. When the app returns to the foreground the token is renewed if due and a
  /// pending redial happens now.
  void enableRecovery({
    required String identity,
    required UTDTokenProvider tokenProvider,
    required UTDTokenRequest rejoinRequest,
    int? userTokenExpiresIn,
    String? deviceId,
  }) {
    _stopRecovery();
    final renewal = UTDTokenRenewal(
      mint: () => api.refreshSession(tokenProvider, identity: identity, deviceId: deviceId),
      onToken: (t) {
        if (t.userToken.isNotEmpty) {
          api.adoptBearer(t.userToken);
          _armLeave();
        }
      },
    );
    _renewal = renewal;
    _leaveRoom = rejoinRequest.roomName;
    _armLeave();
    renewal.start(userTokenExpiresIn);
    api.setUnauthorizedRefresh(() async => (await renewal.refreshNow())?.userToken);
    room.rejoinTokenProvider = () async {
      final t = await api.requestToken(tokenProvider, rejoinRequest);
      // the kill switches of the engine travel in every room answer, the redial's included
      UTDAudioMode.applyDeviceProfile(t.audioProfile, explicitlyEmpty: t.audioProfileIsEmpty);
      if (t.userToken.isNotEmpty) {
        api.adoptBearer(t.userToken);
        _armLeave();
      }
      renewal.start(t.userTokenExpiresIn);
      return t;
    };
    try {
      final observer = _ResumeObserver(onAppResumed);
      WidgetsBinding.instance.addObserver(observer);
      _observer = observer;
    } catch (_) {
      /* no Flutter binding (a plain Dart test): call onAppResumed() yourself */
    }
  }

  /// The native leave on task removal (see [UTDForegroundService.setLeaveRequest]): while recovery is on, the room's foreground service
  /// holds `POST {engine}/api/v1/rooms/{room}/leave` with the NEWEST bearer (set again on every renewal and redial), and it is cleared
  /// when the session ends.
  String? _leaveRoom;

  void _armLeave() {
    final room = _leaveRoom;
    final bearer = api.bearer;
    if (room == null || room.isEmpty || bearer == null || bearer.isEmpty) return;
    this.room.foreground.setLeaveRequest(
      url: '${api.engineBaseUrl}/api/v1/rooms/${Uri.encodeComponent(room)}/leave',
      bearer: bearer,
    );
  }

  void _disarmLeave() {
    if (_leaveRoom == null) return;
    _leaveRoom = null;
    room.foreground.clearLeaveRequest();
  }

  _ResumeObserver? _observer;

  /// The app came back to the foreground (called for you when a Flutter binding
  /// exists). Renews the user token if it is due and ends the current redial
  /// wait so the next attempt happens now.
  void onAppResumed() {
    _renewal?.onResumed();
    room.retryNow();
  }

  void _stopRecovery() {
    _disarmLeave();
    _renewal?.dispose();
    _renewal = null;
    api.setUnauthorizedRefresh(null);
    final observer = _observer;
    if (observer != null) {
      try {
        WidgetsBinding.instance.removeObserver(observer);
      } catch (_) {}
      _observer = null;
    }
  }

  /// Renewal events of the user token: renewed, retrying, failed, and
  /// `expiringSoon`. Empty until [enableRecovery] ran.
  Stream<UTDTokenRenewalEvent> get tokenEvents => _renewal?.events ?? const Stream.empty();

  /// One event per redial the SDK is about to make after a drop.
  Stream<UTDRejoinProgress> get rejoinProgress => room.rejoinProgress;

  /// The currently registered handler, or null. Subclasses feed it typed events.
  @protected
  UTDStreamEventHandler? get handler => _handler;

  final List<StreamSubscription<dynamic>> _subs = [];

  void _wireCommon() {
    room.connectionState.addListener(_onConnState);
    room.foreground.leaveRoom = leaveForBackgroundLimit;
    _subs.add(
      room.forceExit.listen((r) {
        // A removed session must never mint again: a mint from a device that was
        // put out can evict the user's live one.
        _stopRecovery();
        _handler?.onForceExit?.call(r);
      }),
    );
    _subs.add(
      room.events.listen((e) {
        if (e is ParticipantConnectedEvent) {
          _handler?.onUserJoined?.call(e.participant);
        } else if (e is ParticipantDisconnectedEvent) {
          _handler?.onUserLeft?.call(e.participant);
        }
      }),
    );
  }

  UTDConnectionState? _lastConnState;

  void _onConnState() {
    final s = room.connectionState.value;
    // A new RTC session has new streams: the reporter's counters start again.
    if (s == UTDConnectionState.connected && _lastConnState == UTDConnectionState.reconnecting) {
      _quality?.rebaseline();
    }
    // Stop the timer while there is no connection (nothing to sample, nothing to post) and arm it
    // again when the session is back. A removed session never comes back.
    if (s == UTDConnectionState.forceExit || s == UTDConnectionState.disconnected) {
      _quality?.stop();
    } else if (s == UTDConnectionState.connected) {
      _quality?.start();
    }
    _lastConnState = s;
    _handler?.onConnectionStateChanged?.call(s);
  }

  /// Register a subscription owned by a subclass; cancelled in [dispose].
  @protected
  void registerSub(StreamSubscription<dynamic> sub) => _subs.add(sub);

  /// Register a single [UTDStreamEventHandler] for everything this session
  /// emits. Replaces any previous handler. The reactive listenables and raw
  /// [events] stream remain available alongside it.
  void setEventHandler(UTDStreamEventHandler handler) => _handler = handler;

  UTDQualityReporter? _quality;

  /// Starts the periodic connection-quality telemetry (`POST /api/v1/quality`): the engine sees
  /// signalling, not media, so packet loss, jitter and latency only exist on the client. The
  /// payload is exactly the one the UIKit has always sent. [config] can switch it off
  /// (`UTDQualityConfig.disabled`). Does nothing without a user token on the API client, and
  /// stops by itself when the session ends. [environment] carries what only the app or the
  /// audio layer knows (echo-canceller path, audio profile) and the place for telemetry v2.
  void startQualityReports({
    required String roomName,
    required String identity,
    UTDQualityConfig config = const UTDQualityConfig(),
    UTDQualityEnvironment environment = const UTDQualityEnvironment(),
  }) {
    _quality?.stop();
    _quality = null;
    if (!config.enabled || !api.hasUserToken) return;
    unawaited(UTDDeviceInfoCollector.collect()); // fills the cache the default environment reads
    final info = _deviceFacts;
    final merged = UTDQualityEnvironment(
      deviceModel: environment.deviceModel ?? () => info()?.deviceModel,
      osName: environment.osName ?? () => info()?.os,
      osVersion: environment.osVersion ?? () => info()?.osVersion,
      aecPath: environment.aecPath,
      audioProfileIsMedia: environment.audioProfileIsMedia,
      audioRoute: environment.audioRoute,
      extraAudio: environment.extraAudio,
      extraTop: environment.extraTop,
    );
    _quality = UTDQualityReporter(
      api: api.quality,
      roomName: roomName,
      identity: identity,
      localParticipant: () => room.localParticipant,
      remoteParticipants: () => room.remoteParticipants.value,
      isConnected: () => room.connectionState.value == UTDConnectionState.connected,
      transportRttMs: room.transportRttMs,
      environment: merged,
      interval: config.interval,
      maxBackoff: config.maxBackoff,
    )..start();
  }

  UTDDeviceInfo? Function() get _deviceFacts => () => UTDDeviceInfoCollector.cached;

  /// The running quality reporter, or null (tests and diagnostics).
  UTDQualityReporter? get qualityReporter => _quality;

  /// Remove the registered event handler, if any.
  void clearEventHandler() => _handler = null;

  // ── Reactive state ──

  /// The connection lifecycle state.
  ValueListenable<UTDConnectionState> get connectionState => room.connectionState;

  /// Whether the room is connected (boolean mirror of [connectionState]).
  ValueListenable<bool> get connected => room.connected;

  /// Whether the server has granted publish.
  ValueListenable<bool> get canPublish => room.canPublish;

  /// Whether the local mic is publishing.
  ValueListenable<bool> get micEnabled => room.micEnabled;

  /// Whether the local camera is publishing.
  ValueListenable<bool> get cameraEnabled => room.cameraEnabled;

  /// Whether audio is routed to the loudspeaker.
  ValueListenable<bool> get speakerOn => room.speakerOn;

  /// The current remote participants.
  ValueListenable<List<RemoteParticipant>> get remoteParticipants => room.remoteParticipants;

  /// The participants currently speaking.
  ValueListenable<List<Participant>> get activeSpeakers => room.activeSpeakers;

  /// Whether the local screen-share track is publishing.
  ValueListenable<bool> get screenShareEnabled => room.screenShareEnabled;

  /// The raw the media engine event firehose.
  Stream<RoomEvent> get events => room.events;

  /// Fires once when the session is forcibly ended (ban / takeover / kick /
  /// reconnect timeout).
  Stream<UTDForceExitReason> get forceExit => room.forceExit;

  /// The local participant, or null before connecting.
  LocalParticipant? get localParticipant => room.localParticipant;

  // ── Control passthrough ──

  /// Toggle the local mic (works once the server has granted publish).
  Future<void> setMicrophone(bool enabled) => room.setMicrophone(enabled);

  /// Send a raw data message to the room.
  Future<void> sendData(List<int> data, {bool reliable = true, List<String>? to}) =>
      room.sendData(data, reliable: reliable, destinationIdentities: to);

  /// Route audio to the loudspeaker ([on]) or earpiece.
  Future<void> setSpeakerOn(bool on) => room.setSpeakerOn(on);

  /// Prefer a connected Bluetooth headset, else the loudspeaker.
  Future<void> setSpeakerPreferBluetooth() => room.setSpeakerPreferBluetooth();

  /// Apply the Android Bluetooth-routing fix (call after connect + publish).
  Future<void> applyBluetoothAudioRouting() => room.applyBluetoothAudioRouting();

  /// Switch between front/back camera.
  Future<void> switchCamera() => room.switchCamera();

  /// Enable/disable local screen share (gated on the publish grant).
  Future<void> setScreenShare(bool enabled) => room.setScreenShare(enabled);

  /// Mute/unmute all remote audio locally.
  Future<void> muteAllRemoteAudio(bool mute) => room.muteAllRemoteAudio(mute);

  /// Takes the user out when the app stayed in the background for `UTDForegroundServiceConfig.maxDuration` (10 hours by default):
  /// the microphone off, then [leave]. Audio rooms also free the seat first.
  @protected
  Future<void> leaveForBackgroundLimit() async {
    try {
      await room.setMicrophone(false);
    } catch (_) {
      // the room is going away anyway
    }
    await leave();
  }

  /// Leave the media room but keep the session object reusable.
  Future<void> leave() {
    _stopRecovery();
    _quality?.stop();
    _quality = null;
    return room.disconnect();
  }

  /// Tear down the session and its the media engine room.
  @mustCallSuper
  Future<void> dispose() async {
    room.connectionState.removeListener(_onConnState);
    _stopRecovery();
    _quality?.stop();
    _quality = null;
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    await room.dispose();
  }
}

class _ResumeObserver with WidgetsBindingObserver {
  _ResumeObserver(this.onResumed);
  final VoidCallback onResumed;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) onResumed();
  }
}
