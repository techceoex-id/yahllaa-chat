// Copyright 2026 UTD Software Solutions.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;

import 'package:utd_media_client/src/track/local/audio.dart';
import 'package:utd_media_client/src/track/local/local.dart';
import 'package:utd_media_client/src/track/options.dart';
import 'package:utd_media_client/src/types/other.dart';

import 'package:utd_media_client/src/core/room.dart';
import 'package:utd_media_client/src/events.dart';
import 'package:utd_media_client/src/support/native.dart';
import 'package:utd_media_client/src/participant/local.dart';
import 'package:utd_media_client/src/publication/local.dart';
import 'package:utd_media_client/src/track/mic_capture_guard.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:utd_media_client/src/track/processor.dart' show TrackProcessor;
import 'package:utd_media_client/src/track/processor_native.dart' show AudioProcessorOptions;

/// The background guard of the ZEGO-like mute (owner 11-22, media_client 2.12.0): a muted microphone keeps its capture open in the
/// foreground; muted AND in the background the capture is released, and opened again (still muted) when the app is back.
class _FakeTrack implements rtc.MediaStreamTrack {
  _FakeTrack(this.name);
  final String name;
  final calls = <String>[];
  bool _enabled = true;

  @override
  String? get id => name;
  @override
  String? get kind => 'audio';
  @override
  bool get enabled => _enabled;
  @override
  set enabled(bool value) {
    _enabled = value;
    calls.add('enabled=$value');
  }

  @override
  Future<void> stop() async => calls.add('stop');

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeStream implements rtc.MediaStream {
  _FakeStream(this.track);
  final _FakeTrack track;
  final calls = <String>[];

  @override
  String get id => 'stream-${track.name}';
  @override
  List<rtc.MediaStreamTrack> getAudioTracks() => [track];
  @override
  List<rtc.MediaStreamTrack> getTracks() => [track];
  @override
  Future<void> dispose() async => calls.add('dispose');

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// Records which native track the sender got, and whether it was enabled at that moment.
class _FakeSender implements rtc.RTCRtpSender {
  final replaced = <String>[];

  @override
  Future<void> replaceTrack(rtc.MediaStreamTrack? track) async {
    replaced.add('${track?.id} enabled=${track?.enabled}');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeTransceiver implements rtc.RTCRtpTransceiver {
  _FakeTransceiver(this.fakeSender);
  final _FakeSender fakeSender;

  @override
  rtc.RTCRtpSender get sender => fakeSender;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}


class _FakeLocalParticipant implements LocalParticipant {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakePublication implements LocalTrackPublication {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  late _FakeTrack first;
  late _FakeSender sender;
  late LocalAudioTrack local;
  late ValueNotifier<bool> background;
  late MicCaptureGuard guard;
  final created = <_FakeTrack>[];

  setUp(() async {
    created.clear();
    LocalTrack.debugCreateStream = (options) async {
      final t = _FakeTrack('new${created.length + 1}');
      created.add(t);
      return _FakeStream(t);
    };
    first = _FakeTrack('first');
    sender = _FakeSender();
    local = LocalAudioTrack(TrackSource.microphone, _FakeStream(first), first, const AudioCaptureOptions());
    local.transceiver = _FakeTransceiver(sender);
    await local.start();
    background = ValueNotifier(false);
    guard = MicCaptureGuard(backgrounded: background, tracks: () => [local]);
  });

  tearDown(() async {
    guard.dispose();
    background.dispose();
    LocalTrack.debugCreateStream = null;
    await local.stop();
  });

  test('muted in the foreground: the capture stays open', () async {
    await local.mute(stopOnMute: false);
    await guard.evaluate();
    expect(local.captureReleased, isFalse);
    expect(first.calls, ['enabled=false']);
  });

  test('not muted in the background: nothing is released (a call or a live mic in the background goes on)', () async {
    background.value = true;
    await guard.evaluate();
    expect(local.captureReleased, isFalse);
    expect(first.calls, isEmpty);
  });

  test('muted, then the app goes to the background: the capture is released; back in the foreground: reacquired, still muted and disabled on the sender', () async {
    await local.mute(stopOnMute: false);
    background.value = true;
    await guard.evaluate();
    expect(local.captureReleased, isTrue);
    expect(first.calls, containsAllInOrder(['enabled=false', 'stop']));
    expect(local.muted, isTrue);

    background.value = false;
    await guard.evaluate();
    expect(local.captureReleased, isFalse);
    expect(sender.replaced, ['null enabled=null', 'new1 enabled=false'], reason: 'no enabled window while muted');
    expect(local.muted, isTrue);
  });

  test('already in the background when the mute happens: the guard releases on evaluate (the room calls it on a mute event)', () async {
    background.value = true;
    await local.mute(stopOnMute: false);
    await guard.evaluate();
    expect(local.captureReleased, isTrue);
  });

  test('unmute while released opens the capture by itself, and a later background change does nothing more', () async {
    await local.mute(stopOnMute: false);
    background.value = true;
    await guard.evaluate();
    await local.unmute(stopOnMute: false);
    expect(local.captureReleased, isFalse);
    expect(created, hasLength(1));
    background.value = false;
    background.value = true;
    await guard.evaluate();
    expect(created, hasLength(1));
    expect(local.captureReleased, isFalse, reason: 'it is not muted any more');
  });

  test('a background flip with no await in between is applied in order and ends consistent (serialized)', () async {
    await local.mute(stopOnMute: false);
    background.value = true;
    background.value = false;
    await guard.evaluate();
    expect(local.captureReleased, isFalse);
    expect(local.muted, isTrue);
  });

  test('a dispose stops it: no release after the guard was disposed', () async {
    await local.mute(stopOnMute: false);
    guard.dispose();
    background.value = true;
    await guard.evaluate();
    expect(local.captureReleased, isFalse);
  });

  group('the room', () {
    test('every room has the guard (the app has no option to turn it off)', () async {
      final room = Room();
      addTearDown(room.dispose);
      expect(room.micCaptureGuard, isNotNull);
    });

    test('the server kill switch makes the guard do nothing (the old mute stops the capture itself)', () async {
      Native.muteKeepsMicDisabled = true;
      addTearDown(() => Native.muteKeepsMicDisabled = false);
      final room = Room();
      addTearDown(room.dispose);
      room.debugMicTracks = [local];
      room.debugBackgrounded!.value = true;
      await local.mute(stopOnMute: false);
      room.events.emit(TrackMutedEvent(participant: _FakeLocalParticipant(), publication: _FakePublication()));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(local.captureReleased, isFalse);
    });

    test('a mute event of the local participant makes the room release the capture of a muted microphone in the background; an unmute event reopens it', () async {
      final room = Room();
      addTearDown(room.dispose);
      room.debugMicTracks = [local];
      room.debugBackgrounded!.value = true;
      await local.mute(stopOnMute: false);
      room.events.emit(TrackMutedEvent(participant: _FakeLocalParticipant(), publication: _FakePublication()));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(local.captureReleased, isTrue);

      await local.unmute(stopOnMute: false);
      room.events.emit(TrackUnmutedEvent(participant: _FakeLocalParticipant(), publication: _FakePublication()));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(local.captureReleased, isFalse);
      expect(local.muted, isFalse);
    });
  });

  group('AudioCaptureOptions.copyWith keeps what it is not given', () {
    test('voiceIsolation false, highPassFilter true and the processor stay', () {
      final p = _FakeProcessor();
      final copy = AudioCaptureOptions(voiceIsolation: false, highPassFilter: true, processor: p).copyWith(noiseSuppression: false);
      expect(copy.voiceIsolation, isFalse);
      expect(copy.highPassFilter, isTrue);
      expect(identical(copy.processor, p), isTrue);
      expect(copy.noiseSuppression, isFalse);
    });
  });

  group('AppBackgroundWatcher', () {
    late AppBackgroundWatcher watcher;
    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      watcher = AppBackgroundWatcher();
    });
    tearDown(() => watcher.dispose());

    test('paused and hidden are the background; resumed is not', () {
      watcher.didChangeAppLifecycleState(AppLifecycleState.paused);
      expect(watcher.backgrounded.value, isTrue);
      watcher.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(watcher.backgrounded.value, isFalse);
      watcher.didChangeAppLifecycleState(AppLifecycleState.hidden);
      expect(watcher.backgrounded.value, isTrue);
    });

    test('inactive (a permission dialog, the app switcher) is NOT the background, from either side', () {
      watcher.didChangeAppLifecycleState(AppLifecycleState.inactive);
      expect(watcher.backgrounded.value, isFalse);
      watcher.didChangeAppLifecycleState(AppLifecycleState.paused);
      watcher.didChangeAppLifecycleState(AppLifecycleState.inactive);
      expect(watcher.backgrounded.value, isTrue, reason: 'inactive does not bring the app back either');
    });
  });
}

class _FakeProcessor implements TrackProcessor<AudioProcessorOptions> {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
