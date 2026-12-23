// Copyright 2026 UTD Software Solutions.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0

import 'dart:async';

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

  Completer<void>? stopGate;
  @override
  Future<void> stop() async { calls.add('stop'); if (stopGate != null) await stopGate!.future; }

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
  late _FakeSender sender;
  late LocalAudioTrack local;
  final created = <_FakeTrack>[];
  final createdStreams = <_FakeStream>[];
  Completer<void>? createGate;

  setUp(() async {
    created.clear();
    createdStreams.clear();
    createGate = null;
    LocalTrack.debugCreateStream = (options) async {
      final t = _FakeTrack('new${created.length + 1}');
      created.add(t);
      final st = _FakeStream(t);
      createdStreams.add(st);
      if (createGate != null) await createGate!.future;
      return st;
    };
    first = _FakeTrack('first');
    sender = _FakeSender();
    local = LocalAudioTrack(TrackSource.microphone, _FakeStream(first), first, const AudioCaptureOptions());
    local.transceiver = _FakeTransceiver(sender);
    await local.start();
  });
  tearDown(() => LocalTrack.debugCreateStream = null);

  test('unmute that arrives while releaseCapture is still stopping the track waits for it, then opens a live capture', () async {
    await local.mute(stopOnMute: false);
    first.stopGate = Completer<void>();
    final release = local.releaseCapture();
    await Future<void>.delayed(Duration.zero);
    final unmute = local.unmute(stopOnMute: false); // the user (or a host) unmutes now
    // The fake stop() hangs until the gate opens; a real stop() returns, so the gate opens a moment later.
    Timer(const Duration(milliseconds: 20), first.stopGate!.complete);
    await release;
    await unmute;
    expect(local.muted, isFalse);
    expect(local.captureReleased, isFalse, reason: 'an unmuted user must not be left with a released (dead) capture');
    expect(created, hasLength(1), reason: 'one new capture, opened by the unmute');
    expect(sender.replaced, ['null enabled=null', 'new1 enabled=false']);
    expect(created.single.calls, ['enabled=false', 'enabled=true'], reason: 'disabled before the sender got it, enabled by the unmute');
  });

  test('unmute that arrives while reacquireCapture is still opening the capture opens no second capture', () async {
    await local.mute(stopOnMute: false);
    await local.releaseCapture();
    createGate = Completer<void>();
    final re = local.reacquireCapture(); // the guard: the app came back
    await Future<void>.delayed(Duration.zero);
    final un = local.unmute(stopOnMute: false); // the user unmutes in the same moment
    await Future<void>.delayed(Duration.zero);
    createGate!.complete();
    await re;
    await un;
    final live = createdStreams.where((s) => !s.calls.contains('dispose') && !s.track.calls.contains('stop')).length;
    expect(createdStreams.length, 1, reason: 'two captures opened for one reacquire');
    expect(live, 1);
    expect(local.muted, isFalse);
    expect(local.captureReleased, isFalse);
  });

  test('mute, release and unmute in a row end consistent, whatever order the calls were made in', () async {
    final a = local.mute(stopOnMute: false);
    final b = local.releaseCapture();
    final c = local.unmute(stopOnMute: false);
    final d = local.mute(stopOnMute: false);
    final e = local.reacquireCapture();
    await Future.wait([a, b, c, d, e]);
    expect(local.muted, isTrue);
    expect(local.captureReleased, isFalse);
    expect(createdStreams.where((s) => !s.calls.contains('dispose') && !s.track.calls.contains('stop')).length, lessThanOrEqualTo(1));
  });
}
