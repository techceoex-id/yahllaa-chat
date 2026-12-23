// Copyright 2026 UTD Software Solutions.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;

import 'package:utd_media_client/src/track/local/audio.dart';
import 'package:utd_media_client/src/track/local/local.dart';
import 'package:utd_media_client/src/track/options.dart';
import 'package:utd_media_client/src/types/other.dart';

/// The ZEGO-like mute (owner 11-22): mute keeps the capture open (silence is sent and
/// the echo canceller keeps learning), and only "muted + app in the background" closes the microphone, through
/// [LocalTrack.releaseCapture]. Re-opening it ([LocalTrack.reacquireCapture], or [LocalTrack.unmute]) must never put
/// an ENABLED native track on the sender while the track is still muted.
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

void main() {
  late _FakeTrack first;
  late _FakeStream firstStream;
  late _FakeSender sender;
  late LocalAudioTrack local;
  final created = <_FakeTrack>[];

  setUp(() async {
    created.clear();
    LocalTrack.debugCreateStream = (options) async {
      final t = _FakeTrack('new${created.length + 1}');
      created.add(t);
      return _FakeStream(t);
    };
    first = _FakeTrack('first');
    firstStream = _FakeStream(first);
    sender = _FakeSender();
    local = LocalAudioTrack(TrackSource.microphone, firstStream, first,
        const AudioCaptureOptions());
    local.transceiver = _FakeTransceiver(sender);
    await local.start();
  });

  tearDown(() async {
    LocalTrack.debugCreateStream = null;
    await local.stop();
  });

  group('AudioCaptureOptions.copyWith', () {
    test('keeps every field it is not given (voiceIsolation, highPassFilter too)', () {
      const base = AudioCaptureOptions(voiceIsolation: false, highPassFilter: true);
      final copy = base.copyWith(deviceId: 'mic2');
      expect(copy.deviceId, 'mic2');
      expect(copy.voiceIsolation, isFalse);
      expect(copy.highPassFilter, isTrue);
      expect(copy.processor, isNull);
    });

    test('overrides the fields it is given', () {
      final copy = const AudioCaptureOptions().copyWith(voiceIsolation: false);
      expect(copy.voiceIsolation, isFalse);
    });
  });

  group('releaseCapture / reacquireCapture', () {
    test('does nothing on a track that is not muted', () async {
      expect(await local.releaseCapture(), isFalse);
      expect(first.calls, isNot(contains('stop')));
      expect(local.captureReleased, isFalse);
    });

    test('on a track muted with the capture open: stops the native capture, stays muted and published', () async {
      await local.mute(stopOnMute: false);
      expect(first.calls, ['enabled=false'], reason: 'the keep-open mute only disables');

      expect(await local.releaseCapture(), isTrue);
      expect(first.calls, containsAllInOrder(['enabled=false', 'stop']));
      expect(firstStream.calls, contains('dispose'));
      expect(local.muted, isTrue);
      expect(local.captureReleased, isTrue);
      expect(await local.releaseCapture(), isFalse, reason: 'already released');
    });

    test('releaseCapture lets the sender go of the track FIRST (replaceTrack(null)), so the native library sees no source and closes the microphone', () async {
      await local.mute(stopOnMute: false);
      await local.releaseCapture();
      expect(sender.replaced, ['null enabled=null']);
      expect(local.muted, isTrue, reason: 'still published and muted');
    });

    test('the legacy mute (stopOnMute: true) lets the sender go of the track first, and unmute puts a new, live one back', () async {
      await local.mute(stopOnMute: true);
      expect(sender.replaced, ['null enabled=null'], reason: 'the native library must see no source');
      expect(first.calls, containsAllInOrder(['enabled=false', 'stop']));
      expect(local.muted, isTrue);

      await local.unmute(stopOnMute: true);
      expect(created, hasLength(1));
      expect(sender.replaced.last, startsWith('new1'));
      expect(local.muted, isFalse);
      expect(created.single.calls.last, 'enabled=true');
    });

    test('the keep-open mute never touches the sender', () async {
      await local.mute(stopOnMute: false);
      expect(sender.replaced, isEmpty);
    });

    test('after the default mute (capture already stopped) there is nothing to release', () async {
      await local.mute(); // stopOnMute: true
      expect(await local.releaseCapture(), isFalse);
      expect(local.captureReleased, isFalse);
    });

    test('reacquireCapture opens a new capture that is DISABLED before the sender gets it, and stays muted', () async {
      await local.mute(stopOnMute: false);
      await local.releaseCapture();

      expect(await local.reacquireCapture(), isTrue);
      expect(created, hasLength(1));
      expect(sender.replaced, ['null enabled=null', 'new1 enabled=false'], reason: 'no enabled window while muted');
      expect(created.single.calls, ['enabled=false']);
      expect(local.mediaStreamTrack.id, 'new1');
      expect(local.muted, isTrue);
      expect(local.captureReleased, isFalse);
      expect(await local.reacquireCapture(), isFalse, reason: 'nothing to reacquire any more');
    });

    test('unmute after releaseCapture opens a new capture (disabled on the sender) and then enables it', () async {
      await local.mute(stopOnMute: false);
      await local.releaseCapture();

      expect(await local.unmute(stopOnMute: false), isTrue);
      expect(sender.replaced, ['null enabled=null', 'new1 enabled=false']);
      expect(created.single.calls, ['enabled=false', 'enabled=true']);
      expect(local.muted, isFalse);
      expect(local.captureReleased, isFalse);
    });

    test('the keep-open mute / unmute never touches the capture', () async {
      await local.mute(stopOnMute: false);
      await local.unmute(stopOnMute: false);
      expect(created, isEmpty);
      expect(sender.replaced, isEmpty);
      expect(first.calls, ['enabled=false', 'enabled=true']);
    });
  });
}
