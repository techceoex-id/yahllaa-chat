import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The states of the music player of the audio library, numbered as the library numbers them.
enum UtdmMusicState {
  /// 0: nothing loaded.
  idle,

  /// 1: a file is being opened and decoded ([UtdmMusicPlayer.load] answers through the events).
  loading,

  /// 2: loaded, not started.
  ready,

  /// 3: playing.
  playing,

  /// 4: paused.
  paused,

  /// 5: stopped (the position is back at the start).
  stopped,

  /// 6: failed; see [UtdmMusicError].
  error;

  /// The state for the library's number; an unknown number is [error].
  static UtdmMusicState fromCode(int code) => code >= 0 && code < values.length ? values[code] : error;
}

/// Why the player is in the [UtdmMusicState.error] state, numbered as the library numbers the errors.
enum UtdmMusicError {
  /// 0: no error.
  none,

  /// 1: the format is not supported (MP3, AAC, M4A and WAV are).
  unsupportedFormat,

  /// 2: the file could not be opened (an I/O or network failure).
  openFailed,

  /// 3: the decoder failed.
  decoderFailed,

  /// 4: the audio engine is not built yet, or the server switched the player off (`UTD-MusicPlayer/Disabled/`).
  engineNotBuilt;

  /// The error for the library's number; an unknown number is [decoderFailed].
  static UtdmMusicError fromCode(int code) => code >= 0 && code < values.length ? values[code] : decoderFailed;
}

/// Something the player reported.
sealed class UtdmMusicEvent {
  const UtdmMusicEvent();
}

/// The state changed (`onStateChanged(state, error)`).
class UtdmMusicStateChanged extends UtdmMusicEvent {
  const UtdmMusicStateChanged(this.state, this.error);
  final UtdmMusicState state;
  final UtdmMusicError error;

  @override
  String toString() => 'UtdmMusicStateChanged($state, $error)';
}

/// The position, every 250 ms while playing (`onPosition(positionMs, durationMs)`).
class UtdmMusicPosition extends UtdmMusicEvent {
  const UtdmMusicPosition(this.positionMs, this.durationMs);
  final int positionMs;
  final int durationMs;

  @override
  String toString() => 'UtdmMusicPosition($positionMs / $durationMs)';
}

/// The file played to its end (`onCompleted()`).
class UtdmMusicCompleted extends UtdmMusicEvent {
  const UtdmMusicCompleted();

  @override
  String toString() => 'UtdmMusicCompleted()';
}

/// What a screen needs to draw the player, kept up to date from the events.
@immutable
class UtdmMusicStatus {
  const UtdmMusicStatus({this.state = UtdmMusicState.idle, this.error = UtdmMusicError.none, this.positionMs = 0, this.durationMs = 0});
  final UtdmMusicState state;
  final UtdmMusicError error;
  final int positionMs;
  final int durationMs;

  /// A file is loaded (playing or paused included): the player has something to show.
  bool get hasMedia => state == UtdmMusicState.ready || state == UtdmMusicState.playing || state == UtdmMusicState.paused || state == UtdmMusicState.stopped;

  UtdmMusicStatus copyWith({UtdmMusicState? state, UtdmMusicError? error, int? positionMs, int? durationMs}) => UtdmMusicStatus(
        state: state ?? this.state,
        error: error ?? this.error,
        positionMs: positionMs ?? this.positionMs,
        durationMs: durationMs ?? this.durationMs,
      );

  @override
  bool operator ==(Object other) =>
      other is UtdmMusicStatus && other.state == state && other.error == error && other.positionMs == positionMs && other.durationMs == durationMs;

  @override
  int get hashCode => Object.hash(state, error, positionMs, durationMs);
}

/// The music player is not available here (not Android, or the platform has no such channel).
class UtdmMusicUnavailableException implements Exception {
  const UtdmMusicUnavailableException();

  @override
  String toString() => 'UtdmMusicUnavailableException: the music player is not available on this platform';
}

/// The music player inside the audio library (Android): the host plays a song into the room.
///
/// The song goes into the reference of the echo canceller, so it does not come back as an echo. [setPublishEnabled] chooses whether it is
/// also mixed into the audio everybody in the room hears (off by default), with a limiter in front of the mix. While a song plays, the AI
/// noise suppression of the microphone moves to its music mode by itself.
///
/// One player for the whole process (the audio engine is built once): use [instance]. Every call answers at once; the result of
/// [load] and of the playback comes through [events] and [status]. On a platform without the player [isAvailable] is false, [load] throws
/// [UtdmMusicUnavailableException] and every other call does nothing. The server can switch the player off (`UTD-MusicPlayer/Disabled/`):
/// [load] then ends in [UtdmMusicState.error] with [UtdmMusicError.engineNotBuilt].
class UtdmMusicPlayer {
  UtdmMusicPlayer._() {
    status.addListener(_refreshPublishing);
  }

  /// The player of this process.
  static final UtdmMusicPlayer instance = UtdmMusicPlayer._();

  /// Test seam.
  @visibleForTesting
  static MethodChannel channel = const MethodChannel('utd_media_client/music');

  /// Test seam.
  @visibleForTesting
  static EventChannel eventChannel = const EventChannel('utd_media_client/music_events');

  /// Test seam: pretend to be on Android (true) or elsewhere (false).
  @visibleForTesting
  static bool? debugIsAndroid;

  /// Whether the player exists on this platform (Android).
  static bool get isAvailable => debugIsAndroid ?? (!kIsWeb && Platform.isAndroid);

  /// What the player is doing now; updated from [events]. Listen to it to draw the player.
  final ValueNotifier<UtdmMusicStatus> status = ValueNotifier(const UtdmMusicStatus());

  bool _publishEnabled = false;

  /// True while a song is being sent to the room: [setPublishEnabled] is on and a song is playing (or paused, still loaded and sent).
  /// A muted microphone track reads it: while it is true the mute is NOT told to the media server as a track mute (the server would stop
  /// the audio of the track, and the song with it); the microphone itself is silenced in the audio library. See `LocalTrack.mute`.
  final ValueNotifier<bool> publishing = ValueNotifier(false);

  void _refreshPublishing() {
    final s = status.value.state;
    publishing.value = _publishEnabled && (s == UtdmMusicState.playing || s == UtdmMusicState.paused);
  }

  Stream<UtdmMusicEvent>? _events;
  StreamSubscription<UtdmMusicEvent>? _statusSub;

  /// The events of the player: state changes, the position every 250 ms while playing, and the end of the file. Empty where the player is
  /// not available.
  Stream<UtdmMusicEvent> get events {
    if (!isAvailable) return const Stream<UtdmMusicEvent>.empty();
    final shared = _events ??= eventChannel.receiveBroadcastStream().map(decodeEvent).where((e) => e != null).cast<UtdmMusicEvent>().asBroadcastStream();
    _statusSub ??= shared.listen(_apply);
    return shared;
  }

  /// Starts following the events so [status] is current even before anybody listens to [events] (call once; harmless to call again).
  void follow() => events;

  /// Test seam: forgets the event stream and the status, so a test can attach a new channel handler.
  @visibleForTesting
  Future<void> debugReset() async {
    await _statusSub?.cancel();
    _statusSub = null;
    _events = null;
    status.value = const UtdmMusicStatus();
    _publishEnabled = false;
    publishing.value = false;
  }

  void _apply(UtdmMusicEvent e) {
    final s = status.value;
    switch (e) {
      case UtdmMusicStateChanged():
        final reset = e.state == UtdmMusicState.idle || e.state == UtdmMusicState.stopped || e.state == UtdmMusicState.error;
        status.value = s.copyWith(state: e.state, error: e.error, positionMs: reset ? 0 : null, durationMs: e.state == UtdmMusicState.idle || e.state == UtdmMusicState.error ? 0 : null);
      case UtdmMusicPosition():
        status.value = s.copyWith(positionMs: e.positionMs, durationMs: e.durationMs);
      case UtdmMusicCompleted():
        status.value = s.copyWith(state: UtdmMusicState.stopped, positionMs: 0);
    }
  }

  /// Decodes one event of the platform channel: `{event: state, state: int, error: int}`, `{event: position, positionMs: int, durationMs: int}`
  /// or `{event: completed}`. Anything else is null (ignored).
  @visibleForTesting
  static UtdmMusicEvent? decodeEvent(dynamic raw) {
    if (raw is! Map) return null;
    int intOf(String k) => (raw[k] as num?)?.toInt() ?? 0;
    switch (raw['event']) {
      case 'state':
        return UtdmMusicStateChanged(UtdmMusicState.fromCode(intOf('state')), UtdmMusicError.fromCode(intOf('error')));
      case 'position':
        return UtdmMusicPosition(intOf('positionMs'), intOf('durationMs'));
      case 'completed':
        return const UtdmMusicCompleted();
    }
    return null;
  }

  Future<void> _call(String method, [Map<String, Object?>? args]) async {
    if (!isAvailable) return;
    try {
      await channel.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // an app on a build without the player: nothing to do
    }
  }

  /// Opens [uri]: a file path, a `content://` URI or an `http(s)://` URL (MP3, AAC, M4A, WAV). The result comes through [events]
  /// (`loading`, then `ready` or `error`).
  Future<void> load(String uri) async {
    if (!isAvailable) throw const UtdmMusicUnavailableException();
    if (uri.trim().isEmpty) throw ArgumentError.value(uri, 'uri', 'must not be empty');
    follow();
    await _call('load', {'uri': uri});
  }

  Future<void> play() => _call('play');
  Future<void> pause() => _call('pause');
  Future<void> resume() => _call('resume');

  /// Stops and puts the position back at the start; the file stays loaded.
  Future<void> stop() => _call('stop');

  /// Moves to [ms] (never below zero).
  Future<void> seekTo(int ms) => _call('seekTo', {'ms': ms < 0 ? 0 : ms});

  /// How many extra times the song plays: 0 once, a positive number that many repeats, -1 for ever.
  Future<void> setLoopCount(int n) => _call('setLoopCount', {'n': n < -1 ? -1 : n});

  /// The volume of the song in this phone's speaker, 0 to 1. Independent of [setPublishVolume].
  Future<void> setLocalVolume(double v) => _call('setLocalVolume', {'v': _unit(v)});

  /// The volume of the song in the audio everybody hears, 0 to 1 (used only while [setPublishEnabled] is on).
  Future<void> setPublishVolume(double v) => _call('setPublishVolume', {'v': _unit(v)});

  /// Mixes the song into the audio that is sent to the room (a limiter keeps it from clipping). Off by default.
  Future<void> setPublishEnabled(bool on) {
    if (isAvailable) {
      _publishEnabled = on;
      if (on) follow();
      _refreshPublishing();
    }
    return _call('setPublishEnabled', {'on': on});
  }

  static double _unit(double v) => v.isNaN ? 0 : v.clamp(0.0, 1.0);

  Future<int> _int(String method) async {
    if (!isAvailable) return 0;
    try {
      return (await channel.invokeMethod<num>(method))?.toInt() ?? 0;
    } on MissingPluginException {
      return 0;
    }
  }

  /// The position in milliseconds now.
  Future<int> getPositionMs() => _int('getPositionMs');

  /// The length of the song in milliseconds, 0 while unknown.
  Future<int> getDurationMs() => _int('getDurationMs');

  /// The state now.
  Future<UtdmMusicState> getState() async => UtdmMusicState.fromCode(await _int('getState'));
}
