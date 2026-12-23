// Copyright 2026 UTD Software Solutions.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0


import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;

import 'package:utd_media_client/src/core/signal_client.dart';
import 'package:utd_media_client/src/extensions.dart';
import 'package:utd_media_client/src/internal/events.dart';
import 'package:utd_media_client/src/proto/utd_models.pb.dart' as lk_models;
import 'package:utd_media_client/src/track/mic_capture_guard.dart';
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
  TestWidgetsFlutterBinding.ensureInitialized();
  late Room room;
  late LocalParticipant lp;
  late _FakeTrack first;
  late LocalAudioTrack local;
  final sent = <String>[];
  final holds = <bool>[];
  final musicCalls = <String>[];
  final created = <_FakeTrack>[];
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() async {
    Native.muteKeepsMicDisabled = false;
    sent.clear();
    holds.clear();
    SignalClientRequests.debugOnMuteTrack = (sid, muted) => sent.add('$sid:$muted');
    UtdmMusicPlayer.debugIsAndroid = true;
    musicCalls.clear();
    created.clear();
    LocalTrack.debugCreateStream = (options) async {
      final t = _FakeTrack('new${created.length + 1}');
      created.add(t);
      return _FakeStream(t);
    };
    messenger.setMockMethodCallHandler(UtdmMusicPlayer.channel, (call) async {
      musicCalls.add(call.method);
      return null;
    });
    room = Room();
    lp = await LocalParticipant.createFromInfo(room: room, info: lk_models.ParticipantInfo(sid: 'PA_1', identity: 'me', name: 'me'));
    room.debugLocalParticipant = lp;
    first = _FakeTrack('first');
    local = LocalAudioTrack(TrackSource.microphone, _FakeStream(first), first, const AudioCaptureOptions());
    local.transceiver = _FakeTransceiver(_FakeSender());
    await local.start();
    lp.trackPublications['TR_mic'] = LocalTrackPublication(
      participant: lp,
      info: lk_models.TrackInfo(sid: 'TR_mic', name: 'mic', source: TrackSource.microphone.toPBType(), type: TrackType.AUDIO.toPBType()),
      track: local,
    );
    room.events.on<TrackMuteHoldChangedEvent>((e) => holds.add(e.held));
  });

  tearDown(() async {
    await local.dispose();
    SignalClientRequests.debugOnMuteTrack = null;
    LocalTrack.debugCreateStream = null;
    await UtdmMusicPlayer.instance.debugReset();
    UtdmMusicPlayer.debugIsAndroid = null;
    messenger.setMockMethodCallHandler(UtdmMusicPlayer.channel, null);
    await room.dispose();
  });

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 30));

  Future<void> mic(bool on) async {
    await lp.setMicrophoneEnabled(on);
    await settle();
  }

  Future<void> musicState(UtdmMusicState s) async {
    UtdmMusicPlayer.instance.status.value = UtdmMusicPlayer.instance.status.value.copyWith(state: s);
    await settle();
  }

  Future<void> publishing(bool on) async {
    await UtdmMusicPlayer.instance.setPublishEnabled(on);
    await musicState(on ? UtdmMusicState.playing : UtdmMusicState.stopped);
  }

  test('no song: the mute is told to the server and the unmute too (nothing changed for an ordinary user)', () async {
    await mic(false);
    expect(sent, ['TR_mic:true']);
    await mic(true);
    expect(sent, ['TR_mic:true', 'TR_mic:false']);
    expect(holds, isEmpty, reason: 'no hold event for a user without a song');
  });

  test('muted while a song is sent: the track is disabled natively, the server is NOT told the mute, the hold is announced', () async {
    await publishing(true);
    await mic(false);
    expect(local.muted, isTrue);
    expect(first.calls, contains('enabled=false'), reason: 'the native track stays disabled: no microphone sample');
    expect(sent, isEmpty);
    expect(local.muteHeldFromServer, isTrue);
    expect(holds, [true]);
  });

  test('the song stops while muted: the mute is told to the server now', () async {
    await publishing(true);
    await mic(false);
    await publishing(false);
    expect(sent, ['TR_mic:true']);
    expect(local.muteHeldFromServer, isFalse);
    expect(holds, [true, false]);
  });

  test('sending to the room is switched off while muted: the mute is told', () async {
    await publishing(true);
    await mic(false);
    await UtdmMusicPlayer.instance.setPublishEnabled(false);
    await settle();
    expect(sent, ['TR_mic:true']);
  });

  test('a song starts while already muted for the server: the server is told the track is open again; the native track stays disabled', () async {
    await mic(false);
    expect(sent, ['TR_mic:true']);
    await publishing(true);
    expect(sent, ['TR_mic:true', 'TR_mic:false']);
    expect(local.muted, isTrue, reason: 'still muted here');
    expect(first.enabled, isFalse);
    expect(holds, [true]);
  });

  test('unmute while held: the server was not told the mute, so it is not told the unmute; back to normal after', () async {
    await publishing(true);
    await mic(false);
    await mic(true);
    expect(sent, isEmpty);
    expect(local.muted, isFalse);
    expect(first.enabled, isTrue);
    expect(holds, [true, false]);
    await mic(false);
    await publishing(false);
    await mic(true);
    expect(sent, ['TR_mic:true', 'TR_mic:false'], reason: 'the song is over: a normal mute and unmute');
  });

  test('unmute after the song stopped while muted: the server is told the unmute', () async {
    await publishing(true);
    await mic(false);
    await publishing(false);
    sent.clear();
    await mic(true);
    expect(sent, ['TR_mic:false']);
  });

  test('the reconcile after a participant update does not send the held mute to the server', () async {
    await publishing(true);
    await mic(false);
    await settle();
    await lp.updateFromInfo(lk_models.ParticipantInfo(
      sid: 'PA_1',
      identity: 'me',
      name: 'me',
      tracks: [lk_models.TrackInfo(sid: 'TR_mic', muted: false, source: TrackSource.microphone.toPBType(), type: TrackType.AUDIO.toPBType())],
    ));
    await settle();
    expect(sent, isEmpty);
  });

  test('the legacy mute (the server kill switch is on) never holds: the capture is closed and the server is told', () async {
    Native.muteKeepsMicDisabled = true;
    LocalTrack.debugCreateStream = (options) async => _FakeStream(_FakeTrack('new1'));
    await publishing(true);
    await mic(false);
    expect(sent, ['TR_mic:true']);
    expect(local.muteHeldFromServer, isFalse);
    LocalTrack.debugCreateStream = null;
  });

  group('privacy: no enabled window while muted with a song', () {
    test('the order: the native track is disabled BEFORE the muted state is announced, and enabled BEFORE the unmuted state', () async {
      await publishing(true);
      final seen = <String>[];
      room.events.on<TrackMutedEvent>((e) => seen.add('muted native.enabled=${first.enabled}'));
      room.events.on<TrackUnmutedEvent>((e) => seen.add('unmuted native.enabled=${first.enabled}'));
      await mic(false);
      await mic(true);
      expect(seen, ['muted native.enabled=false', 'unmuted native.enabled=true']);
    });

    test('a restart of the microphone (a device change) while muted with a song opens the new capture DISABLED', () async {
      await publishing(true);
      await mic(false);
      await local.restartTrack();
      expect(created, hasLength(1));
      expect(created.single.enabled, isFalse, reason: 'the new native track is disabled before the sender sees it');
      expect(created.single.calls, isNot(contains('enabled=true')));
      expect(local.muted, isTrue);
    });

    test('a release and a reacquire of the capture while muted with a song: the new capture stays disabled, nothing enables it', () async {
      await publishing(true);
      await mic(false);
      expect(await local.releaseCapture(), isTrue);
      expect(await local.reacquireCapture(), isTrue);
      expect(created.single.enabled, isFalse);
      expect(created.single.calls, isNot(contains('enabled=true')));
    });

    test('rePublishAllTracks while muted with a song: the native track stays disabled and no mute is sent to the server', () async {
      await publishing(true);
      await mic(false);
      lp.debugPublishOne = null;
      unawaited(lp.rePublishAllTracks().catchError((_) {}));
      await settle();
      expect(first.enabled, isFalse);
      expect(first.calls, isNot(contains('enabled=true')));
      expect(sent, isEmpty);
    });

    test('paused keeps the hold (the track is still open for the server); stopped, completed or the room switch off tell the mute', () async {
      await publishing(true);
      await mic(false);
      await musicState(UtdmMusicState.paused);
      expect(sent, isEmpty);
      expect(local.muteHeldFromServer, isTrue);
      await musicState(UtdmMusicState.playing);
      await musicState(UtdmMusicState.stopped);
      expect(sent, ['TR_mic:true']);
      expect(first.enabled, isFalse, reason: 'no enabled window at any step');
      expect(first.calls.where((c) => c == 'enabled=true'), isEmpty);
    });

    test('a song that failed to load (the kill switch UTD-MusicPlayer/Disabled/ ends in the error state) never holds: the mute is the plain one', () async {
      await UtdmMusicPlayer.instance.setPublishEnabled(true);
      await musicState(UtdmMusicState.error);
      await mic(false);
      expect(sent, ['TR_mic:true']);
      expect(local.muteHeldFromServer, isFalse);
    });
  });

  group('a mute from the server or an admin is a full mute', () {
    Future<void> remoteMute(bool muted) async {
      room.engine.signalClient.events.emit(SignalRemoteMuteTrackEvent(sid: 'TR_mic', muted: muted));
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }

    test('the song that is sent stops, the server is told the mute, nothing is held', () async {
      await publishing(true);
      musicCalls.clear();
      await remoteMute(true);
      expect(sent, ['TR_mic:true']);
      expect(local.muteHeldFromServer, isFalse);
      expect(first.enabled, isFalse);
      expect(musicCalls, containsAll(['setPublishEnabled', 'stop']));
    });

    test('a mute asked as a full mute (allowHold: false) is told to the server even while a song is sent', () async {
      await publishing(true);
      await local.mute(stopOnMute: false, allowHold: false);
      await settle();
      expect(sent, ['TR_mic:true']);
      expect(local.muteHeldFromServer, isFalse);
    });

    test('the admin mutes a host who muted himself while a song was sent: the server is told now, and a song that starts again does not open it', () async {
      await publishing(true);
      await mic(false);
      expect(sent, isEmpty);
      await remoteMute(true);
      expect(sent, contains('TR_mic:true'), reason: 'the held mute becomes a full one');
      expect(local.muteHeldFromServer, isFalse);
      sent.clear();
      await publishing(true);
      expect(sent, isEmpty, reason: 'the host plays the song again: no re-open for the server while the admin mute lasts');
      expect(first.enabled, isFalse);
    });

    test('a full mute asked of a track that is already muted (held) tells the server at once, without the room handler', () async {
      await publishing(true);
      await mic(false);
      expect(sent, isEmpty);
      await local.mute(stopOnMute: false, allowHold: false);
      await settle();
      expect(sent, ['TR_mic:true']);
      expect(local.muteHeldFromServer, isFalse);
    });

    test('while it lasts, a song that starts again does not open the track for the server', () async {
      await remoteMute(true);
      sent.clear();
      await publishing(true);
      expect(sent, isEmpty, reason: 'the admin muted this person: the track stays muted for the server');
    });
  });

  test('after a full restart the held microphone is published again NOT muted for the server (the song keeps playing)', () async {
    final reqs = <bool>[];
    SignalClientRequests.debugOnAddTrack = (r) => reqs.add(r.muted);
    addTearDown(() => SignalClientRequests.debugOnAddTrack = null);
    await publishing(true);
    await mic(false);
    unawaited(lp.rePublishAllTracks().catchError((_) {}));
    await settle();
    expect(reqs, [false], reason: 'held: the server must not be told muted');
  });

  test('after a full restart a microphone that is muted and NOT held is published again muted, as always', () async {
    final reqs = <bool>[];
    SignalClientRequests.debugOnAddTrack = (r) => reqs.add(r.muted);
    addTearDown(() => SignalClientRequests.debugOnAddTrack = null);
    await mic(false);
    unawaited(lp.rePublishAllTracks().catchError((_) {}));
    await settle();
    expect(reqs, [true]);
  });

  group('the app in the background', () {
    late ValueNotifier<bool> background;
    late MicCaptureGuard guard;
    setUp(() {
      background = ValueNotifier(false);
      guard = MicCaptureGuard(backgrounded: background, tracks: () => [local]);
    });
    tearDown(() => guard.dispose());

    test('muted with a song sent to the room: the capture is NOT released in the background (the song runs on its pulse)', () async {
      await publishing(true);
      await mic(false);
      background.value = true;
      await guard.evaluate();
      expect(local.captureReleased, isFalse);
      expect(first.calls, isNot(contains('stop')));
    });

    test('the song stops while backgrounded and muted: the guard releases the capture then', () async {
      await publishing(true);
      await mic(false);
      background.value = true;
      await guard.evaluate();
      await publishing(false);
      await guard.evaluate();
      expect(local.captureReleased, isTrue);
    });

    test('muted and backgrounded without a song: released (as before); a song starts: the capture is opened again, still disabled', () async {
      await mic(false);
      background.value = true;
      await guard.evaluate();
      expect(local.captureReleased, isTrue);
      await publishing(true);
      await guard.evaluate();
      expect(local.captureReleased, isFalse);
      expect(created.last.enabled, isFalse);
    });
  });
}
