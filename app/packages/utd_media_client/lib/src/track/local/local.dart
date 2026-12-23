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
import 'package:flutter/material.dart';

import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:meta/meta.dart';

import '../../audio/audio_frame_capture.dart';
import '../../camera_frame_rate.dart';
import '../../music_player.dart';
import '../../events.dart';
import '../../exceptions.dart';
import '../../extensions.dart';
import '../../internal/events.dart';
import '../../logger.dart';
import '../../participant/remote.dart';
import '../../support/platform.dart';
import '../../types/other.dart';
import '../options.dart';
import '../processor.dart';
import '../processor_native.dart' if (dart.library.js_interop) '../processor_web.dart';
import '../remote/audio.dart';
import '../remote/video.dart';
import '../track.dart';
import 'audio.dart';
import 'video.dart';

/// Used to group [LocalVideoTrack] and [RemoteVideoTrack].
mixin VideoTrack on Track {
  @internal
  final List<GlobalKey> viewKeys = [];

  @internal
  Function(Key)? onVideoViewBuild;

  @internal
  GlobalKey addViewKey() {
    final key = GlobalKey();
    viewKeys.add(key);
    return key;
  }

  @internal
  void removeViewKey(GlobalKey key) {
    viewKeys.remove(key);
  }
}

/// Used to group [LocalAudioTrack] and [RemoteAudioTrack].
mixin AudioTrack on Track {
  final Map<AudioRendererOptions, _AudioCaptureGroup> _captureGroups = {};

  /// Register a callback to receive raw PCM audio frames from this track.
  ///
  /// Multiple renderers with different [options] each get their own capture
  /// pipeline. Renderers sharing the same options share a single capture.
  ///
  /// Returns a function that, when called, removes this renderer.
  /// When the last renderer for a given options config is removed, that
  /// capture stops automatically.
  CancelListenFunc addAudioRenderer({
    required AudioFrameCallback onFrame,
    AudioRendererOptions options = const AudioRendererOptions(),
  }) {
    final group = _captureGroups.putIfAbsent(
      options,
      () => _AudioCaptureGroup(track: mediaStreamTrack, options: options),
    );
    group.renderers.add(onFrame);

    return () async {
      group.renderers.remove(onFrame);
      if (group.renderers.isEmpty) {
        _captureGroups.remove(options);
        await group.stop();
      }
    };
  }

  @override
  Future<void> onStarted() async {
    logger.fine('AudioTrack.onStarted()');
  }

  @override
  Future<void> onStopped() async {
    logger.fine('AudioTrack.onStopped()');
    for (final group in _captureGroups.values) {
      await group.stop();
    }
    _captureGroups.clear();
  }
}

class _AudioCaptureGroup {
  final List<AudioFrameCallback> renderers = [];
  late final Future<void> _startFuture;
  AudioFrameCapture? _capture;
  StreamSubscription? _subscription;

  _AudioCaptureGroup({
    required rtc.MediaStreamTrack track,
    required AudioRendererOptions options,
  }) {
    _startFuture = _start(track, options);
  }

  Future<void> _start(rtc.MediaStreamTrack track, AudioRendererOptions options) async {
    final capture = createAudioFrameCapture();
    _capture = capture;

    final result = await capture.start(
      track: track,
      rendererId: Track.uuid.v4(),
      sampleRate: options.sampleRate,
      channels: options.channels,
      format: options.format,
    );

    if (!result) {
      logger.warning('Failed to start audio capture for renderer');
      return;
    }

    _subscription = capture.frameStream.listen((frame) {
      for (final renderer in List.of(renderers)) {
        renderer(frame);
      }
    });
  }

  Future<void> stop() async {
    await _startFuture;
    await _subscription?.cancel();
    _subscription = null;
    await _capture?.stop();
    _capture = null;
  }
}

/// Base class for [LocalAudioTrack] and [LocalVideoTrack].
abstract class LocalTrack extends Track {
  /// Options used for this track
  abstract LocalTrackOptions currentOptions;

  bool _published = false;
  bool get isPublished => _published;

  String? codec;

  bool _stopped = false;

  // releaseCapture() / reacquireCapture(): the microphone of a muted track was released while the track stays
  // published and muted.
  bool _captureReleased = false;

  /// True while [releaseCapture] has closed the device capture of this muted track.
  bool get captureReleased => _captureReleased;

  /// Test seam: replaces [LocalTrack.createStream] (getUserMedia) for [restartTrack] / [reacquireCapture].
  @visibleForTesting
  static Future<rtc.MediaStream> Function(LocalTrackOptions options)? debugCreateStream;

  /// Test seam: replaces the getUserMedia call of [LocalTrack.createStream] (camera and microphone constraints).
  @visibleForTesting
  static Future<rtc.MediaStream> Function(Map<String, dynamic> constraints)? debugGetUserMedia;

  TrackProcessor? _processor;

  TrackProcessor? get processor => _processor;

  LocalTrack(TrackType kind, TrackSource source, rtc.MediaStream mediaStream, rtc.MediaStreamTrack mediaStreamTrack)
      : super(
          kind,
          source,
          mediaStream,
          mediaStreamTrack,
        ) {
    mediaStreamTrack.onEnded = () {
      logger.fine('MediaStreamTrack.onEnded()');
      events.emit(TrackEndedEvent(track: this));
    };
  }

  /// Mutes this [LocalTrack]. This will stop the sending of track data
  /// and notify the [RemoteParticipant] with [TrackMutedEvent].
  /// Returns true if muted, false if unchanged.
  ///
  /// While a song is sent to the room through the microphone track, the mute is NOT told to the media server (it would stop the audio of the
  /// track, and the song with it): the track is disabled natively, `muted` is true here, and [muteHeldFromServer] says so. [allowHold] false
  /// (a mute that comes FROM the server or an admin) is a full mute: the server is told, and the song stops being sent.
  Future<bool> mute({bool stopOnMute = true, bool allowHold = true}) => _serial(() async {
        logger.fine('LocalTrack.mute() muted: $muted');
        if (muted) {
          // Already muted. A mute that comes from the server or an admin still turns a HELD mute (the server was not told) into a full one: the
          // server is told now, and no song that starts later opens the track for it again.
          if (!allowHold && _isMicrophone) {
            _noHold = true;
            if (!_serverMuted) {
              _serverMuted = true;
              _setHeld(false, signalMuted: true);
            }
          }
          return false;
        }
        await disable();
        final keepsOpen = skipStopForTrackMute() || !stopOnMute;
        if (!skipStopForTrackMute() && stopOnMute) {
          // The legacy mute (the server kill switch is on, or an explicit stopOnMute: true): a microphone track lets go of its sender first, so the native library sees no
          // source and closes the recording (the keep-open mute does not close it on a mute); unmute opens a new capture and puts it back.
          if (this is LocalAudioTrack) {
            try {
              await sender?.replaceTrack(null);
            } catch (e) {
              logger.warning('mute: replaceTrack(null) failed: $e');
            }
          }
          await stop();
        }
        // While a song is sent to the room through the microphone track, the server is NOT told the mute: it would stop the audio of the
        // track, and the song with it. The microphone is silenced natively (the track is disabled); the others learn it from the app.
        _noHold = !allowHold;
        final hold = allowHold && _isMicrophone && keepsOpen && UtdmMusicPlayer.instance.publishing.value;
        updateMuted(true, shouldSendSignal: !hold);
        if (_isMicrophone) _beginMuteWatch(serverMuted: !hold);
        return true;
      });

  bool get _isMicrophone => this is LocalAudioTrack && source == TrackSource.microphone;

  // What the media server was told about this (muted) microphone, and whether the mute is held back from it.
  bool _serverMuted = false;
  bool _muteHeld = false;
  bool _noHold = false; // muted from the server or an admin: a full mute, whatever song is sent
  bool _watchingMusic = false;

  /// The microphone is muted here but the server was not told (a song is being sent through it).
  bool get muteHeldFromServer => _muteHeld;

  void _beginMuteWatch({required bool serverMuted}) {
    _serverMuted = serverMuted;
    _setHeld(!serverMuted, signalMuted: null);
    if (!_watchingMusic) {
      _watchingMusic = true;
      UtdmMusicPlayer.instance.publishing.addListener(_onMusicPublishing);
      onDispose(() async => _endMuteWatch());
    }
  }

  void _endMuteWatch() {
    if (!_watchingMusic) return;
    _watchingMusic = false;
    UtdmMusicPlayer.instance.publishing.removeListener(_onMusicPublishing);
  }

  void _setHeld(bool held, {required bool? signalMuted}) {
    if (held == _muteHeld && signalMuted == null) return;
    _muteHeld = held;
    events.emit(InternalTrackMuteHoldEvent(track: this, signalMuted: signalMuted, held: held));
  }

  // The song started or stopped being sent while the microphone is muted: the server hears the mute only while there is no song.
  void _onMusicPublishing() {
    if (!muted || _noHold) return;
    final wantMuted = !UtdmMusicPlayer.instance.publishing.value;
    if (wantMuted == _serverMuted) return;
    _serverMuted = wantMuted;
    _setHeld(!wantMuted, signalMuted: wantMuted);
  }

  // One capture change at a time per track: mute, unmute, releaseCapture, reacquireCapture and restartTrack are serialized. Without it an
  // unmute that arrives while a release is still stopping the track sees "not released" and enables a dead capture, and an unmute that
  // arrives while a reacquire is opening the capture opens a second one that is never closed (two AudioRecord for one microphone).
  // An operation that finds nothing in flight starts at once, in the caller's own zone (so an app's widget test, which runs on a fake async
  // clock, can still await a mute).
  Future<void>? _serialInFlight;
  Future<T> _serial<T>(Future<T> Function() op) {
    final prev = _serialInFlight;
    final run = prev == null ? op() : prev.then((_) => op());
    final tail = run.then((_) {}, onError: (_) {});
    _serialInFlight = tail;
    unawaited(tail.whenComplete(() {
      if (identical(_serialInFlight, tail)) _serialInFlight = null;
    }));
    return run;
  }

  /// Un-mutes this [LocalTrack]. This will re-start the sending of track data
  /// and notify the [RemoteParticipant] with [TrackUnmutedEvent].
  /// Returns true if un-muted, false if unchanged.
  Future<bool> unmute({bool stopOnMute = true}) => _serial(() async {
        logger.fine('LocalTrack.unmute() muted: $muted');
        if (!muted) return false; // already un-muted
        if (_captureReleased) {
          // releaseCapture() closed the device capture: open a new one, whatever stopOnMute says.
          await _reacquireLocked();
        } else if (!skipStopForTrackMute() && stopOnMute) {
          await _restart();
        }
        await enable();
        final told = _serverMuted;
        _endMuteWatch();
        _serverMuted = false;
        _noHold = false;
        // the server is told the unmute only when it was told the mute
        updateMuted(false, shouldSendSignal: told || !_isMicrophone);
        _setHeld(false, signalMuted: null);
        return true;
      });

  @override
  Future<bool> stop() async {
    // Detached wrappers share the native track/stream with the owning LocalTrack —
    // tear down only this wrapper's bookkeeping, never the shared native handles.
    if (isDetached) {
      await super.stop();
      _stopped = true;
      return true;
    }
    final didStop = await super.stop() || !_stopped;
    if (didStop) {
      logger.fine('Stopping mediaStreamTrack...');
      try {
        await mediaStreamTrack.stop();
      } catch (error) {
        logger.severe('MediaStreamTrack.stop() did throw $error');
      }
      try {
        await mediaStream.dispose();
      } catch (error) {
        logger.severe('MediaStreamTrack.dispose() did throw $error');
      }
      _stopped = true;
      try {
        if (_processor != null) {
          await stopProcessor();
        }
      } catch (error) {
        logger.severe('LocalTrack.stopProcessor did throw: $error');
      }
    }
    return didStop;
  }

  /// Creates a [rtc.MediaStream] from [LocalTrackOptions].
  @internal
  static Future<rtc.MediaStream> createStream(
    LocalTrackOptions options,
  ) async {
    final constraints = <String, dynamic>{
      'audio': options is AudioCaptureOptions
          ? options.toMediaConstraintsMap()
          : options is ScreenShareCaptureOptions
              ? (options).captureScreenAudio
              : false,
      'video': options is VideoCaptureOptions ? options.toMediaConstraintsMap() : false,
    };

    final rtc.MediaStream stream;
    if (options is ScreenShareCaptureOptions) {
      if (kIsWeb) {
        if (options.preferCurrentTab) {
          constraints['preferCurrentTab'] = true;
        }
        if (options.selfBrowserSurface != null) {
          constraints['selfBrowserSurface'] = options.selfBrowserSurface!;
        }

        // Remove resolution settings to fix low-resolution screen share on Safari 17.
        // related bug: https://bugs.webkit.org/show_bug.cgi?id=263015
        if (lkBrowser() == BrowserType.safari && lkBrowserVersion().major == 17) {
          constraints['video'] = true;
        }
      }
      stream = await rtc.navigator.mediaDevices.getDisplayMedia(constraints);
    } else {
      // options is CameraVideoTrackOptions
      if (options is CameraCaptureOptions) {
        // Before the camera opens: the native library reads the minimum when the camera session is created. Never throws.
        await UtdmCameraFrameRate.apply(options.frameRateMode);
      }
      stream = await (debugGetUserMedia ?? rtc.navigator.mediaDevices.getUserMedia)(constraints);
    }

    // Check if the stream looks good
    if ((options is VideoCaptureOptions && stream.getVideoTracks().isEmpty) ||
        (options is AudioCaptureOptions && stream.getAudioTracks().isEmpty)) {
      throw TrackCreateException('Failed to create stream, at least 1 video or audio track should exist');
    }
    return stream;
  }

  /// Closes the device capture (Android: the AudioRecord; the OS microphone indicator goes off) of a MUTED track that
  /// was muted with the capture kept open (the keep-open mute), while the track stays published and
  /// muted for the room. For "muted and the app went to the background". Returns false (and does nothing) when the
  /// track is not muted, or its capture is already closed. [unmute] or [reacquireCapture] open a new capture.
  Future<bool> releaseCapture() => _serial(() async {
        if (!muted || _captureReleased || _stopped) return false;
        logger.fine('LocalTrack.releaseCapture()');
        // The sender lets go of the track FIRST: the native audio library closes the microphone when no sender has a source any more (the
        // keep-open mute does not close it on a mute). The track stays published and muted; reacquireCapture puts a new, disabled one back.
        try {
          await sender?.replaceTrack(null);
        } catch (e) {
          logger.warning('releaseCapture: replaceTrack(null) failed: $e');
        }
        await stop();
        _captureReleased = true;
        return true;
      });

  /// Opens a new device capture for a track closed by [releaseCapture], and keeps it MUTED: the new native track is
  /// disabled before it is attached to the sender, so nothing is sent between the two (no enabled window). The
  /// track stays muted; [unmute] enables it. Returns false when [releaseCapture] was not called.
  Future<bool> reacquireCapture() => _serial(_reacquireLocked);

  Future<bool> _reacquireLocked() async {
    if (!_captureReleased) return false;
    logger.fine('LocalTrack.reacquireCapture()');
    await _restart(keepDisabled: true);
    _captureReleased = false;
    return true;
  }

  /// Restarts the track with new options. This is useful when switching between
  /// front and back cameras.
  Future<void> restartTrack([
    LocalTrackOptions? options,
  ]) =>
      _serial(() => _restart(options: options));

  Future<void> _restart({LocalTrackOptions? options, bool keepDisabled = false}) async {
    if (sender == null) throw TrackCreateException('could not restart track');
    if (options != null && currentOptions.runtimeType != options.runtimeType) {
      throw Exception('options must be a ${currentOptions.runtimeType}');
    }

    currentOptions = options ?? currentOptions;

    // stop if not already stopped...
    await stop();

    // create new track with options
    final createStream = debugCreateStream ?? LocalTrack.createStream;
    final newStream = await createStream(currentOptions);
    final newTrack = newStream.getTracks().first;
    if (keepDisabled || (muted && this is LocalAudioTrack)) {
      // reacquireCapture(), or any restart of a muted microphone (a device change): disabled before the sender sees it (the stream sends
      // nothing from its first frame). An unmute enables it.
      setNativeEnabled(newTrack, false);
    }

    final processor = _processor;

    await stopProcessor();

    // replace track on sender
    try {
      await sender?.replaceTrack(newTrack);
      if (this is LocalVideoTrack) {
        final videoTrack = this as LocalVideoTrack;
        await videoTrack.replaceTrackForMultiCodecSimulcast(newTrack);
      }
    } catch (error) {
      logger.severe('RTCRtpSender.replaceTrack() did throw $error');
    }

    // set new stream & track to this object
    updateMediaStreamAndTrack(newStream, newTrack);
    // the new native track is live (stop() above flagged the old one)
    _stopped = false;

    if (processor != null) {
      await setProcessor(processor);
    }

    // mark as started
    await start();

    // notify so VideoView can re-compute mirror mode if necessary
    events.emit(LocalTrackOptionsUpdatedEvent(
      track: this,
      options: currentOptions,
    ));
  }

  Future<void> setProcessor(TrackProcessor? processor) async {
    if (processor == null) {
      return;
    }

    if (_processor != null) {
      await stopProcessor();
    }

    _processor = processor;

    final processorOptions = kind == TrackType.VIDEO
        ? VideoProcessorOptions(track: mediaStreamTrack)
        : AudioProcessorOptions(track: mediaStreamTrack);

    await _processor!.init(processorOptions);

    if (_processor?.processedTrack != null) {
      setProcessedTrack(processor.processedTrack!);
    }

    logger.fine('processor initialized');

    events.emit(TrackProcessorUpdateEvent(track: this, processor: _processor));
  }

  @internal
  Future<void> stopProcessor({bool keepElement = false}) async {
    if (_processor == null) return;

    logger.fine('stopping processor');
    await _processor?.destroy();
    _processor = null;

    if (!keepElement) {
      // processorElement?.remove();
      // processorElement = null;
    }

    // apply original track constraints in case the processor changed them
    //await this._mediaStreamTrack.applyConstraints(this._constraints);
    // force re-setting of the mediaStreamTrack on the sender
    //await this.setMediaStreamTrack(this._mediaStreamTrack, true);

    events.emit(TrackProcessorUpdateEvent(track: this));
  }

  @internal
  @mustCallSuper
  Future<bool> onPublish() async {
    if (_published) {
      // already published
      return false;
    }

    logger.fine('$objectId.publish()');
    _published = true;
    return true;
  }

  @internal
  @mustCallSuper
  Future<bool> onUnpublish() async {
    if (!_published) {
      // already unpublished
      return false;
    }

    logger.fine('$objectId.unpublish()');
    _published = false;
    return true;
  }
}
