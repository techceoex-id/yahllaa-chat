// Copyright 2026 UTD Software Solutions.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:meta/meta.dart';
import 'package:uuid/uuid.dart';

import '../events.dart';
import '../extensions.dart';
import '../internal/events.dart';
import '../logger.dart';
import '../managers/event.dart';
import '../stats/stats.dart';
import '../support/disposable.dart';
import '../types/other.dart';

/// Whether [error] is the native side saying that the track it was asked about is already gone (`MediaStreamTrack has been disposed`).
@internal
bool isDisposedTrackError(Object error) => error.toString().toLowerCase().contains('has been disposed');

/// Sets `enabled` of a native track.
///
/// The setter of `MediaStreamTrack.enabled` is a fire-and-forget platform call: a `try/catch` around it catches only a synchronous throw, and a track that the native side has already disposed (a
/// remote participant's track stopped on a participant update after its native track was gone, a track closed while the room is closing) answers with an ASYNC error that reached the app's zone
/// as an unhandled error. A track that is gone needs no mute, so that answer is ignored. Any other async error is handed to the zone of the caller, as before.
///
/// A SYNCHRONOUS throw of the setter is the caller's, as it always was: it is caught inside the guarded zone (where it would become an unhandled error) and thrown again outside it.
@internal
void setNativeEnabled(rtc.MediaStreamTrack native, bool value) {
  final caller = Zone.current;
  Object? syncError;
  StackTrace? syncStack;
  runZonedGuarded(() {
    try {
      native.enabled = value;
    } catch (e, s) {
      syncError = e;
      syncStack = s;
    }
  }, (Object error, StackTrace stack) {
    if (isDisposedTrackError(error)) {
      logger.fine('mediaStreamTrack.enabled=$value: the native track is already disposed (ignored)');
      return;
    }
    caller.handleUncaughtError(error, stack);
  });
  final error = syncError;
  if (error != null) Error.throwWithStackTrace(error, syncStack!);
}

/// Wrapper around a MediaStreamTrack with additional metadata.
/// Base for [AudioTrack] and [VideoTrack],
/// can not be instantiated directly.
abstract class Track extends DisposableChangeNotifier with EventsEmittable<TrackEvent> {
  static const uuid = Uuid();
  final TrackType kind;
  final TrackSource source;

  // read only
  rtc.MediaStream get mediaStream => _mediaStream;
  rtc.MediaStream _mediaStream;

  // read only
  rtc.MediaStreamTrack get mediaStreamTrack => _mediaStreamTrack;
  rtc.MediaStreamTrack _mediaStreamTrack;

  rtc.MediaStreamTrack? _originalTrack;

  String? sid;
  rtc.RTCRtpTransceiver? transceiver;
  String? _cid;

  // started / stopped
  bool _active = false;
  bool get isActive => _active;

  // When true, this Track object shares its underlying native MediaStreamTrack /
  // MediaStream with ANOTHER Track (e.g. a cross-room dual-publish wrapper that
  // republishes the home camera into the opponent's room). Stopping/disposing this
  // wrapper must NOT stop the shared native handles — the original owner is still
  // using them. stop()/onStopped skip the native teardown while this is set.
  bool _detached = false;
  bool get isDetached => _detached;

  /// Mark this Track as sharing its native MediaStreamTrack/MediaStream with
  /// another Track. A detached Track never stops or disposes the native handles
  /// on stop()/dispose(); the owning Track remains responsible for them.
  @internal
  void markDetached() {
    _detached = true;
  }

  bool _muted = false;
  bool get muted => _muted;

  rtc.RTCRtpSender? get sender => transceiver?.sender;

  rtc.RTCRtpReceiver? receiver;

  Track(this.kind, this.source, this._mediaStream, this._mediaStreamTrack, {this.receiver}) {
    // Any event emitted will trigger ChangeNotifier
    events.listen((event) {
      logger.finer('[TrackEvent] $event, will notifyListeners()');
      notifyListeners();
    });

    onDispose(() async {
      logger.fine('${objectId} onDispose()');
      await stop();
      // dispose events
      await events.dispose();
    });
  }

  rtc.RTCRtpMediaType get mediaType {
    switch (kind) {
      case TrackType.AUDIO:
        return rtc.RTCRtpMediaType.RTCRtpMediaTypeAudio;
      case TrackType.VIDEO:
        return rtc.RTCRtpMediaType.RTCRtpMediaTypeVideo;
      // this should never happen
      default:
        return rtc.RTCRtpMediaType.RTCRtpMediaTypeAudio;
    }
  }

  String getCid() {
    var cid = _cid ?? mediaStreamTrack.id;

    if (cid == null) {
      cid = uuid.v4();
      _cid = cid;
    }
    return cid;
  }

  /// Start this [Track] if not started.
  /// Returns true if started, false if already started
  @mustCallSuper
  Future<bool> start() async {
    if (_active) {
      // already started
      return false;
    }

    logger.fine('$objectId.start()');

    startMonitor();

    await onStarted();

    _active = true;
    return true;
  }

  /// Stop this [Track] if not stopped.
  /// Returns true if stopped, false if already stopped
  @mustCallSuper
  Future<bool> stop() async {
    if (!_active) {
      // already stopped
      return false;
    }

    stopMonitor();

    await onStopped();

    logger.fine('$objectId.stop()');

    // Detached wrappers share the native track with the owning Track — never stop it here.
    if (!kIsWeb && !_detached) {
      await mediaStreamTrack.stop();
    }

    if (_originalTrack != null && !_detached) {
      await _originalTrack?.stop();
      _originalTrack = null;
    }

    _active = false;
    return true;
  }

  Future<void> enable() async {
    logger.fine('$objectId.enable() enabling ${mediaStreamTrack.objectId}...');
    try {
      if (_active) {
        setNativeEnabled(mediaStreamTrack, true);
      }
    } catch (e) {
      logger.warning('[$objectId] set rtc.mediaStreamTrack.enabled did throw $e');
    }
  }

  /// Disables the native track: it sends silence. It applies to a track that has not been started yet too (the way to publish a track
  /// muted: disable it, then publish it, so not one frame of real audio is sent); the track keeps it when it starts.
  Future<void> disable() async {
    logger.fine('$objectId.disable() disabling ${mediaStreamTrack.objectId}...');
    try {
      setNativeEnabled(mediaStreamTrack, false);
    } catch (e) {
      logger.warning('[$objectId] set rtc.mediaStreamTrack.enabled did throw $e');
    }
  }

  Timer? _monitorTimer;

  @internal
  Future<bool> monitorStats();

  @internal
  Future<void> onStarted() async {}

  @internal
  Future<void> onStopped() async {}

  @internal
  void startMonitor() {
    _monitorTimer ??= Timer.periodic(const Duration(milliseconds: monitorFrequency), (_) async {
      if (!await monitorStats()) {
        stopMonitor();
      }
    });
  }

  @internal
  void stopMonitor() {
    _monitorTimer?.cancel();
    _monitorTimer = null;
  }

  @internal
  void updateMuted(
    bool muted, {
    bool shouldNotify = true,
    bool shouldSendSignal = false,
  }) {
    if (_muted == muted) return;
    _muted = muted;
    if (shouldNotify) {
      events.emit(InternalTrackMuteUpdatedEvent(
        track: this,
        muted: muted,
        shouldSendSignal: shouldSendSignal,
      ));
    }
  }

  @internal
  void updateMediaStreamAndTrack(rtc.MediaStream stream, rtc.MediaStreamTrack track) {
    _mediaStream = stream;
    _mediaStreamTrack = track;
    events.emit(TrackStreamUpdatedEvent(
      track: this,
      stream: stream,
    ));
  }

  @internal
  void setProcessedTrack(rtc.MediaStreamTrack track) {
    _originalTrack = _mediaStreamTrack;
    _mediaStreamTrack = track;
  }
}
