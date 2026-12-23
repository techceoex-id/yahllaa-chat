import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;
import 'package:utd_media_client/utd_media_client.dart';

import '../audio/audio_log.dart';
import '../core/connection_state.dart';

/// Whether and how the SDK keeps the app alive in the background while the user is in a room.
///
/// Android 9+ silences the microphone of an app in the background that has no foreground service, and closes its sockets a few
/// seconds later. Android 14+ requires the service to declare its type. The SDK runs one for you while the user is connected to
/// the room: of type `mediaPlayback` for a listener ("Listening in the room"), and `microphone|mediaPlayback` while they are
/// on the microphone, switching between the two inside the same running service. It stops when they leave. The notification text
/// and icon are yours. Turn it off if your app runs its own foreground service (then also remove the SDK's manifest entries: see
/// the README, "Staying alive in the background").
@immutable
class UTDForegroundServiceConfig {
  const UTDForegroundServiceConfig({
    this.enabled = true,
    this.title = 'Voice room',
    this.text = 'Your microphone is on',
    this.listeningTitle = 'Voice room',
    this.listeningText = 'Listening in the room',
    this.keepListening = true,
    this.iconName,
    this.channelId,
    this.channelName,
    this.notificationId,
    this.maxDuration = defaultMaxDuration,
  });

  /// How long a user may stay in the room with the app in the background before the SDK takes them out (10 hours).
  static const Duration defaultMaxDuration = Duration(hours: 10);

  /// The default for audio rooms: on, with a neutral notification.
  static const UTDForegroundServiceConfig enabledDefault = UTDForegroundServiceConfig();

  /// No foreground service from the SDK.
  static const UTDForegroundServiceConfig disabled = UTDForegroundServiceConfig(enabled: false);

  /// Whether the SDK starts the service at all.
  final bool enabled;

  /// The notification's first and second line while the user is on the microphone.
  final String title;
  final String text;

  /// The notification's first and second line while the user only listens.
  final String listeningTitle;
  final String listeningText;

  /// Whether a listener (not on the microphone) keeps hearing the room in the background. False: the service runs only while the
  /// user is on the microphone, as in the first 0.4.0 builds.
  final bool keepListening;

  /// The name of a drawable / mipmap resource of your app used as the small icon; null: the launcher icon.
  final String? iconName;

  /// The notification channel (low importance: no sound, no pop-up) and its user-visible name.
  final String? channelId;
  final String? channelName;

  /// The notification id, if it must not collide with one of yours.
  final int? notificationId;

  /// The longest the user stays in the room with the app in the background ([defaultMaxDuration], 10 hours). It is counted from
  /// the moment the app moves to the background and starts again each time it does (a user who comes back and leaves again has the
  /// full time). When it runs out the SDK turns the microphone off, takes the user out of the room, removes the notification and
  /// tells the app through `UTDForegroundService.limitReached` / `onBackgroundLimitReached`. Null: no limit.
  final Duration? maxDuration;

  UTDForegroundServiceConfig copyWith({
    bool? enabled,
    String? title,
    String? text,
    String? listeningTitle,
    String? listeningText,
    bool? keepListening,
    String? iconName,
    Duration? maxDuration,
    bool noMaxDuration = false,
  }) => UTDForegroundServiceConfig(
    enabled: enabled ?? this.enabled,
    title: title ?? this.title,
    text: text ?? this.text,
    listeningTitle: listeningTitle ?? this.listeningTitle,
    listeningText: listeningText ?? this.listeningText,
    keepListening: keepListening ?? this.keepListening,
    iconName: iconName ?? this.iconName,
    channelId: channelId,
    channelName: channelName,
    notificationId: notificationId,
    maxDuration: noMaxDuration ? null : (maxDuration ?? this.maxDuration),
  );

  @override
  bool operator ==(Object other) =>
      other is UTDForegroundServiceConfig &&
      enabled == other.enabled &&
      title == other.title &&
      text == other.text &&
      listeningTitle == other.listeningTitle &&
      listeningText == other.listeningText &&
      keepListening == other.keepListening &&
      iconName == other.iconName &&
      channelId == other.channelId &&
      channelName == other.channelName &&
      notificationId == other.notificationId &&
      maxDuration == other.maxDuration;

  @override
  int get hashCode => Object.hash(
    enabled,
    title,
    text,
    listeningTitle,
    listeningText,
    keepListening,
    iconName,
    channelId,
    channelName,
    notificationId,
    maxDuration,
  );
}

/// How the service is really started and stopped; replaced in tests.
abstract class UTDForegroundBridge {
  /// True when the service started (or was updated). [microphone] false: a listener's `mediaPlayback` service with no microphone
  /// type; true: `microphone|mediaPlayback`. Calling it again on a running service switches the type and the notification.
  Future<bool> start(UTDForegroundServiceConfig config, {required bool microphone});
  Future<void> stop();

  /// Fires when the system refused the microphone type of a service; true when the service still runs as `mediaPlayback`.
  Stream<bool> get microphoneRefused;
}

/// The bridge to the media client's Android service (a no-op everywhere else).
class UTDMediaForegroundBridge implements UTDForegroundBridge {
  const UTDMediaForegroundBridge();

  @override
  Future<bool> start(UTDForegroundServiceConfig c, {required bool microphone}) =>
      UtdmForegroundService.start(
        UtdmForegroundServiceConfig(
          title: microphone ? c.title : c.listeningTitle,
          text: microphone ? c.text : c.listeningText,
          iconName: c.iconName,
          channelId: c.channelId,
          channelName: c.channelName,
          notificationId: c.notificationId,
          microphone: microphone,
          // A safety net a little above the app's own limit (the SDK restarts it when a new background stint starts).
          wakeLockTimeout: c.maxDuration == null ? Duration.zero : c.maxDuration! + const Duration(hours: 1),
        ),
      );

  @override
  Future<void> stop() => UtdmForegroundService.stop();

  @override
  Stream<bool> get microphoneRefused => UtdmForegroundService.microphoneRefused;
}

enum _Mode { none, listening, speaking }

/// Runs the foreground service for one room. While the user is CONNECTED it is up: as a `mediaPlayback` service for a listener,
/// switching to `microphone|mediaPlayback` while the microphone is ON and back when it goes off. It stays up through a recovery
/// (a dropped network is not leaving: stopping it would make Android 14 refuse the restart from the background), and is stopped
/// when the user leaves, is removed, or the room ends. It starts while the app is in the foreground (the user just joined):
/// Android 12+ does not allow a service to be started from the background, so the type changes inside the running service.
class UTDForegroundService {
  UTDForegroundService({
    required this.micEnabled,
    required this.connection,
    UTDForegroundServiceConfig config = UTDForegroundServiceConfig.disabled,
    UTDForegroundBridge bridge = const UTDMediaForegroundBridge(),
    this.recoveryGrace = const Duration(seconds: 20),
    ValueListenable<bool>? backgrounded,
    this.leaveRoom,
    this.onBackgroundLimitReached,
    this.stepDownMicrophone,
    this.onMicrophoneRefused,
  }) : _config = config,
       _bridge = bridge {
    if (backgrounded != null) {
      _background = backgrounded;
    } else {
      _watcher = _AppBackgroundWatcher();
      _background = _watcher!.backgrounded;
    }
    micEnabled.addListener(_evaluate);
    connection.addListener(_onConnection);
    _background.addListener(_onBackground);
    _refusedSub = bridge.microphoneRefused.listen(_onRefused);
    _previous = connection.value;
    _evaluate();
  }

  /// After a recovery the session is `connected` again a moment BEFORE the SDK has put the microphone back on (the redial,
  /// then the publish grant, then the publish itself). The service keeps its microphone type for this long so that gap is not
  /// read as "stepped down": switching back and forth from the background is refused on Android 14.
  final Duration recoveryGrace;
  UTDConnectionState _previous = UTDConnectionState.disconnected;
  Timer? _graceTimer;
  bool _inGrace = false;

  late final ValueListenable<bool> _background;
  _AppBackgroundWatcher? _watcher;

  /// Takes the user out of the room when the background limit runs out (turning the microphone off first). The room gives its own.
  Future<void> Function()? leaveRoom;

  /// Turns the microphone off when the system refused the microphone type (no permission, or a switch from the background): the
  /// listener keeps hearing the room and the user is taken off the microphone. The room gives its own.
  Future<void> Function()? stepDownMicrophone;

  /// Called when the system refused the microphone type and the user was taken off the microphone. Also on [microphoneRefused].
  void Function()? onMicrophoneRefused;

  final StreamController<void> _refusedCtl = StreamController<void>.broadcast();

  /// Fires each time the system refused the microphone type of the service and the user was taken off the microphone.
  Stream<void> get microphoneRefused => _refusedCtl.stream;

  StreamSubscription<bool>? _refusedSub;

  /// True from a refusal of the microphone type until the microphone goes off: nothing asks for the microphone type again in between
  /// (the refusal would repeat in a loop).
  bool _micRefused = false;

  void _onRefused(bool stillRunning) {
    if (_disposed) return;
    utdAudioLog(() => '[UTDForegroundService] the system refused the microphone type (service still running: $stillRunning)');
    _micRefused = true;
    _mode = stillRunning ? _Mode.listening : _Mode.none;
    final down = stepDownMicrophone;
    if (down != null) {
      down().catchError((Object e) => utdAudioLog(() => '[UTDForegroundService] stepping off the microphone failed: $e'));
    }
    _evaluate();
    if (!_refusedCtl.isClosed) _refusedCtl.add(null);
    onMicrophoneRefused?.call();
  }

  /// Called once when the user was taken out because the app stayed in the background for [UTDForegroundServiceConfig.maxDuration].
  /// Also on [limitReached].
  void Function()? onBackgroundLimitReached;

  final StreamController<void> _limit = StreamController<void>.broadcast();

  /// Fires once each time the user was taken out because the app stayed in the background for
  /// [UTDForegroundServiceConfig.maxDuration].
  Stream<void> get limitReached => _limit.stream;

  Timer? _limitTimer;
  bool _limitHit = false;

  void _onBackground() {
    if (!_background.value) _limitHit = false; // back in the app: a new stint
    _evaluate();
  }

  void _syncLimitTimer() {
    final max = _config.maxDuration;
    final want = _mode != _Mode.none && !_disposed && !_limitHit && max != null && _background.value;
    if (!want) {
      _limitTimer?.cancel();
      _limitTimer = null;
      return;
    }
    if (_limitTimer == null) {
      _limitTimer = Timer(max, _onLimit);
      // A new background stint: the wake lock timeout starts again (it is a little longer than the limit).
      unawaited(_push());
    }
  }

  void _onLimit() {
    _limitTimer = null;
    if (_disposed || _mode == _Mode.none) return;
    _limitHit = true; // the service goes down even if the room cannot be left
    utdAudioLog(() => '[UTDForegroundService] background limit reached: taking the user out of the room');
    final leave = leaveRoom;
    if (leave != null) {
      leave().catchError((Object e) => utdAudioLog(() => '[UTDForegroundService] leaving the room failed: $e'));
    }
    _evaluate();
    if (!_limit.isClosed) _limit.add(null);
    onBackgroundLimitReached?.call();
  }

  void _onConnection() {
    final now = connection.value;
    if (_previous == UTDConnectionState.reconnecting && now == UTDConnectionState.connected && _mode == _Mode.speaking) {
      _inGrace = true;
      _graceTimer?.cancel();
      _graceTimer = Timer(recoveryGrace, () {
        _inGrace = false;
        _evaluate();
      });
    }
    _previous = now;
    if (now == UTDConnectionState.disconnected) _limitHit = false;
    _evaluate();
  }

  final ValueListenable<bool> micEnabled;
  final ValueListenable<UTDConnectionState> connection;
  final UTDForegroundBridge _bridge;
  UTDForegroundServiceConfig _config;

  _Mode _mode = _Mode.none;
  bool _busy = false;
  bool _disposed = false;

  /// The request the service sends when the app's task is removed (Android): `POST {engine}/api/v1/rooms/{room}/leave` with the
  /// user's bearer. When the user swipes the app away the system destroys the Flutter engine and kills the process about 150 ms
  /// later, so nothing in Dart can leave the room in time; the native service stays alive for at most 3 seconds and sends it, and the
  /// room drops the user at once (seat and picture) instead of after the media server's timeout of about 20 seconds.
  ///
  /// The room (or a kit that owns its token) sets it with the NEWEST bearer on every renewal and redial. It is armed in the native
  /// service whenever the service runs (again after every restart) and disarmed when the room is over. Android only.
  String? _leaveUrl;
  String? _leaveBearer;

  /// Test seams: what arms and disarms the native request.
  @visibleForTesting
  Future<bool> Function({required String url, required String bearer}) armLeaveHook = UtdmForegroundService.armLeave;
  @visibleForTesting
  Future<void> Function() disarmLeaveHook = UtdmForegroundService.disarmLeave;

  /// The request in hand, or null (tests and diagnostics).
  ({String url, String bearer})? get leaveRequest {
    final url = _leaveUrl;
    final bearer = _leaveBearer;
    return url == null || bearer == null ? null : (url: url, bearer: bearer);
  }

  void setLeaveRequest({required String url, required String bearer}) {
    if (_disposed || url.isEmpty || bearer.isEmpty) return;
    _leaveUrl = url;
    _leaveBearer = bearer;
    if (_mode != _Mode.none) _armLeaveNow();
  }

  void clearLeaveRequest() {
    final had = _leaveUrl != null;
    _leaveUrl = null;
    _leaveBearer = null;
    if (had && _mode != _Mode.none) _disarmLeaveNow();
  }

  void _armLeaveNow() {
    final url = _leaveUrl;
    final bearer = _leaveBearer;
    if (url == null || bearer == null) return;
    try {
      unawaited(armLeaveHook(url: url, bearer: bearer).catchError((_) => false));
    } catch (_) {
      // a build of the media client without the native leave: the server's timeout applies, as before
    }
  }

  void _disarmLeaveNow() {
    try {
      unawaited(disarmLeaveHook().catchError((_) {}));
    } catch (_) {}
  }

  /// Whether the service is up (in either type).
  bool get isRunning => _mode != _Mode.none;

  /// Whether the running service has the microphone type (the user is on the microphone).
  bool get isSpeaking => _mode == _Mode.speaking;

  UTDForegroundServiceConfig get config => _config;

  /// Changes the notification or turns the service on/off while the room lives; a running service is updated.
  set config(UTDForegroundServiceConfig value) {
    if (value == _config) return;
    _config = value;
    if (_mode != _Mode.none && value.enabled) {
      unawaited(_push());
    }
    _evaluate();
  }

  _Mode get _wanted {
    if (_disposed || !_config.enabled || _limitHit) return _Mode.none;
    final state = connection.value;
    if (state == UTDConnectionState.connected) {
      if (!micEnabled.value) _micRefused = false;
      if ((micEnabled.value && !_micRefused) || (_mode == _Mode.speaking && _inGrace)) return _Mode.speaking;
      return _config.keepListening ? _Mode.listening : _Mode.none;
    }
    // A recovery keeps what is running (and its type); it never starts one.
    return state == UTDConnectionState.reconnecting ? _mode : _Mode.none;
  }

  void _evaluate() {
    if (!_busy) {
      final wanted = _wanted;
      if (wanted != _mode) unawaited(_transition(wanted));
    }
    _syncLimitTimer();
  }

  Future<void> _transition(_Mode target) async {
    _busy = true;
    var failedStart = false;
    try {
      if (target == _Mode.none) {
        await _bridge.stop();
        _mode = _Mode.none;
      } else {
        final ok = await _bridge.start(_config, microphone: target == _Mode.speaking);
        if (ok) {
          _mode = target;
          _armLeaveNow();
        } else if (_mode == _Mode.none) {
          failedStart = true;
          utdAudioLog(() => '[UTDForegroundService] the system refused to start the service');
        } else {
          // A switch of type was refused: keep what runs, do not ask again on the spot.
          failedStart = true;
          utdAudioLog(() => '[UTDForegroundService] the system refused to switch the service type');
        }
      }
    } catch (e) {
      utdAudioLog(() => '[UTDForegroundService] ${target == _Mode.none ? 'stop' : 'start'} failed: $e');
      if (target == _Mode.none) {
        _mode = _Mode.none;
      } else {
        failedStart = true;
      }
    } finally {
      _busy = false;
    }
    // The room may have changed while the platform call was in flight. A start that failed is NOT retried on the spot (the
    // system said no; asking again in a loop would only repeat it): the next change of the room tries again.
    if (_disposed) {
      if (_mode != _Mode.none) await _stopQuietly();
    } else if (!failedStart) {
      _evaluate();
    } else {
      _syncLimitTimer();
    }
  }

  Future<void> _push() async {
    try {
      await _bridge.start(_config, microphone: _mode == _Mode.speaking);
    } catch (e) {
      utdAudioLog(() => '[UTDForegroundService] update failed: $e');
    }
  }

  Future<void> _stopQuietly() async {
    try {
      await _bridge.stop();
    } catch (_) {
      // gone already
    }
    _mode = _Mode.none;
  }

  /// Stops the service and detaches. The room is over.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    if (_leaveUrl != null) {
      _leaveUrl = null;
      _leaveBearer = null;
      _disarmLeaveNow();
    }
    _graceTimer?.cancel();
    _limitTimer?.cancel();
    micEnabled.removeListener(_evaluate);
    connection.removeListener(_onConnection);
    _background.removeListener(_onBackground);
    _watcher?.dispose();
    await _refusedSub?.cancel();
    if (_mode != _Mode.none && !_busy) await _stopQuietly();
    await _limit.close();
    await _refusedCtl.close();
  }
}

/// Whether the app is in the background, from the Flutter lifecycle. Without a Flutter binding (a plain Dart test) the answer is
/// "yes" from the start, so the limit counts from the moment the service starts.
class _AppBackgroundWatcher with WidgetsBindingObserver {
  _AppBackgroundWatcher() {
    try {
      final binding = WidgetsBinding.instance;
      binding.addObserver(this);
      _attached = true;
      final state = binding.lifecycleState;
      backgrounded.value = state == AppLifecycleState.paused || state == AppLifecycleState.hidden;
    } catch (_) {
      backgrounded.value = true;
    }
  }

  final ValueNotifier<bool> backgrounded = ValueNotifier(false);
  bool _attached = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // `inactive` is a pause in the middle of something (a permission dialog, the app switcher): not the background.
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      backgrounded.value = true;
    } else if (state == AppLifecycleState.resumed) {
      backgrounded.value = false;
    }
  }

  void dispose() {
    if (_attached) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {
        // no binding any more
      }
    }
    backgrounded.dispose();
  }
}
