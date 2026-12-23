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

/// Mute must STOP capturing, not send silence over an open microphone.
///
/// The two reference apps (ZEGO, Agora) measured on 2026-11-16 both release
/// the Android recorder when the speaker mutes, and open a new one on unmute:
/// the OS microphone indicator goes away and other apps can use the mic. A
/// track that is only `enabled = false` keeps the recorder open and sends
/// silence. This pins the Dart half of that contract: the default mute path
/// stops and disposes the native track and stream. Whether the native recorder
/// is then released is the engine's behavior and is checked on a device
/// (`adb shell dumpsys audio`, recording sessions), not here.
class _FakeTrack implements rtc.MediaStreamTrack {
  final calls = <String>[];
  bool _enabled = true;

  @override
  String? get id => 'fake-track';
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
  String get id => 'fake-stream';
  @override
  List<rtc.MediaStreamTrack> getAudioTracks() => [track];
  @override
  List<rtc.MediaStreamTrack> getTracks() => [track];
  @override
  Future<void> dispose() async => calls.add('dispose');

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  test('the default mute disables, then STOPS the native track and disposes the stream', () async {
    final track = _FakeTrack();
    final stream = _FakeStream(track);
    final local = LocalAudioTrack(
        TrackSource.microphone, stream, track, const AudioCaptureOptions());
    await local.start();

    final muted = await local.mute();

    expect(muted, isTrue);
    expect(local.muted, isTrue);
    expect(track.calls, containsAllInOrder(['enabled=false', 'stop']),
        reason: 'capture has to stop, not just go silent');
    expect(stream.calls, contains('dispose'));
  });

  test('mute(stopOnMute: false) is the only way to keep the capture open (silence only)', () async {
    final track = _FakeTrack();
    final stream = _FakeStream(track);
    final local = LocalAudioTrack(
        TrackSource.microphone, stream, track, const AudioCaptureOptions());
    await local.start();
    addTearDown(local.stop);

    await local.mute(stopOnMute: false);

    expect(track.calls, ['enabled=false']);
    expect(stream.calls, isEmpty);
  });
}
