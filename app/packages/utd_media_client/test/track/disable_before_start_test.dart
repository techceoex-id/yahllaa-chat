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
import 'package:utd_media_client/src/track/options.dart';
import 'package:utd_media_client/src/types/other.dart';

/// Publishing a track MUTED: it is disabled before it is published, so not one frame of real audio reaches the sender. `disable()` used to
/// do nothing on a track that had not been started (and a track is started by its publish), so the track was published enabled and sent
/// the microphone until the mute that followed.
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
  test('a track disabled before it is started is disabled on the native track, and stays disabled when it starts', () async {
    final first = _FakeTrack('first');
    final local = LocalAudioTrack(TrackSource.microphone, _FakeStream(first), first, const AudioCaptureOptions());
    await local.disable();
    expect(first.calls, ['enabled=false'], reason: 'the native track is disabled before anything can send it');
    expect(first.enabled, isFalse);
    await local.start();
    expect(first.enabled, isFalse, reason: 'starting does not enable it');
    expect(first.calls, ['enabled=false']);
  });

  test('the sender never sees the track enabled: disabled first, then attached', () async {
    final first = _FakeTrack('first');
    final local = LocalAudioTrack(TrackSource.microphone, _FakeStream(first), first, const AudioCaptureOptions());
    final sender = _FakeSender();
    local.transceiver = _FakeTransceiver(sender);
    await local.disable();
    await local.start();
    await local.sender?.replaceTrack(local.mediaStreamTrack);
    expect(sender.replaced, ['first enabled=false']);
  });

  test('enable() still waits for the track to be started (a stopped or not yet started track is not turned on by it)', () async {
    final first = _FakeTrack('first');
    final local = LocalAudioTrack(TrackSource.microphone, _FakeStream(first), first, const AudioCaptureOptions());
    await local.disable();
    await local.enable();
    expect(first.enabled, isFalse);
  });
}
