// Copyright 2026 UTD Software Solutions.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0


import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;

import 'package:utd_media_client/src/extensions.dart';
import 'package:utd_media_client/src/internal/events.dart';
import 'package:utd_media_client/src/proto/utd_models.pb.dart' as lk_models;
import 'package:utd_media_client/src/support/native.dart';
import 'package:utd_media_client/utd_media_client.dart';

/// The server kill switch (`Native.muteKeepsMicDisabled`, the field trial `UTD-MuteKeepsMic/Disabled/`) is the ONLY way back to the old mute. It
/// must reach both mute paths of a microphone: the app's own (`LocalParticipant.setMicrophoneEnabled`) and the server's (a remote mute signal).
/// Off: a mute only disables the track (the sender keeps it, nothing is stopped). On: the sender lets go of the track (`replaceTrack(null)`)
/// and the capture is stopped, and an unmute opens a new capture.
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
  late Room room;
  late LocalParticipant lp;
  late _FakeTrack first;
  late _FakeSender sender;
  late LocalAudioTrack local;
  final created = <_FakeTrack>[];

  setUp(() async {
    Native.muteKeepsMicDisabled = false;
    created.clear();
    LocalTrack.debugCreateStream = (options) async {
      final t = _FakeTrack('new${created.length + 1}');
      created.add(t);
      return _FakeStream(t);
    };
    room = Room();
    lp = await LocalParticipant.createFromInfo(room: room, info: lk_models.ParticipantInfo(sid: 'PA_1', identity: 'me', name: 'me'));
    room.debugLocalParticipant = lp;
    first = _FakeTrack('first');
    sender = _FakeSender();
    local = LocalAudioTrack(TrackSource.microphone, _FakeStream(first), first, const AudioCaptureOptions());
    local.transceiver = _FakeTransceiver(sender);
    await local.start();
    lp.trackPublications['TR_mic'] = LocalTrackPublication(
      participant: lp,
      info: lk_models.TrackInfo(sid: 'TR_mic', name: 'mic', source: TrackSource.microphone.toPBType(), type: TrackType.AUDIO.toPBType()),
      track: local,
    );
  });

  tearDown(() async {
    Native.muteKeepsMicDisabled = false;
    LocalTrack.debugCreateStream = null;
    await room.dispose();
  });

  Future<void> remoteMute(bool muted) async {
    room.engine.signalClient.events.emit(SignalRemoteMuteTrackEvent(sid: 'TR_mic', muted: muted));
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  group('LocalParticipant.setMicrophoneEnabled', () {
    test('kill switch OFF: the mute only disables the track (the sender keeps it, nothing is stopped); the unmute enables it', () async {
      await lp.setMicrophoneEnabled(false);
      expect(local.muted, isTrue);
      expect(sender.replaced, isEmpty);
      expect(first.calls, ['enabled=false']);

      await lp.setMicrophoneEnabled(true);
      expect(local.muted, isFalse);
      expect(created, isEmpty, reason: 'no new capture: it was never closed');
      expect(first.calls, ['enabled=false', 'enabled=true']);
    });

    test('kill switch ON: the mute lets the sender go of the track and stops the capture; the unmute opens a new one', () async {
      Native.muteKeepsMicDisabled = true;
      await lp.setMicrophoneEnabled(false);
      expect(local.muted, isTrue);
      expect(sender.replaced, ['null enabled=null']);
      expect(first.calls, containsAllInOrder(['enabled=false', 'stop']));

      await lp.setMicrophoneEnabled(true);
      expect(local.muted, isFalse);
      expect(created, hasLength(1));
      expect(sender.replaced.last, startsWith('new1'));
    });
  });

  group('the server mute (SignalRemoteMuteTrackEvent)', () {
    test('kill switch OFF: the server mute only disables the track', () async {
      await remoteMute(true);
      expect(local.muted, isTrue);
      expect(sender.replaced, isEmpty);
      expect(first.calls, ['enabled=false']);

      await remoteMute(false);
      expect(local.muted, isFalse);
      expect(created, isEmpty);
    });

    test('kill switch ON: the server mute lets the sender go of the track and stops the capture; the unmute opens a new one', () async {
      Native.muteKeepsMicDisabled = true;
      await remoteMute(true);
      expect(local.muted, isTrue);
      expect(sender.replaced, ['null enabled=null']);
      expect(first.calls, containsAllInOrder(['enabled=false', 'stop']));

      await remoteMute(false);
      expect(local.muted, isFalse);
      expect(created, hasLength(1));
    });
  });
}
