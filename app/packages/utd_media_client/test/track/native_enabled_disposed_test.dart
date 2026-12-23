// Copyright 2026 UTD Software Solutions.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0

import 'dart:async';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;

import 'package:utd_media_client/src/track/remote/audio.dart';
import 'package:utd_media_client/src/track/track.dart' show setNativeEnabled;
import 'package:utd_media_client/src/types/other.dart';

/// M-1: `MediaStreamTrack has been disposed` reached the app as an UNHANDLED async error. Setting `mediaStreamTrack.enabled` is a fire-and-forget platform call: the `try/catch` around it only
/// caught a synchronous throw, so a track the native side had already disposed (a remote participant's track stopped on a participant update after its native track was gone) answered with
/// an async `PlatformException` that nobody could catch. A track that is gone needs no mute: the error is ignored. Any OTHER async error is still told to the zone of the caller, as before.
class _FakeTrack implements rtc.MediaStreamTrack {
  _FakeTrack({this.failWith, this.throwSync});
  final Object? failWith;
  final Object? throwSync;
  bool _enabled = true;
  final sets = <bool>[];

  @override
  String? get id => 'fake';
  @override
  String? get kind => 'audio';
  @override
  bool get enabled => _enabled;
  @override
  set enabled(bool value) {
    if (throwSync != null) throw throwSync!;
    _enabled = value;
    sets.add(value);
    // the platform call is fire-and-forget: its failure comes later, in the zone that made the call
    final err = failWith;
    if (err != null) Future<void>(() => throw err);
  }

  @override
  Future<void> stop() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeStream implements rtc.MediaStream {
  _FakeStream(this.track);
  final _FakeTrack track;
  @override
  String get id => 'stream';
  @override
  List<rtc.MediaStreamTrack> getAudioTracks() => [track];
  @override
  List<rtc.MediaStreamTrack> getTracks() => [track];
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

final _disposed = PlatformException(code: 'error', message: 'MediaStreamTrack has been disposed.');

/// Runs [body] in a guarded zone and returns the errors that reached it (what the app would see as unhandled).
Future<List<Object>> _errorsReaching(Future<void> Function() body) async {
  final errors = <Object>[];
  final done = Completer<void>();
  runZonedGuarded(() async {
    await body();
    await Future<void>.delayed(const Duration(milliseconds: 20)); // let the platform answers come
    done.complete();
  }, (e, s) => errors.add(e));
  await done.future;
  return errors;
}

RemoteAudioTrack _remote(_FakeTrack t) => RemoteAudioTrack(TrackSource.unknown, _FakeStream(t), t);

void main() {
  test('disable() of a track the native side has disposed: nothing reaches the zone of the app', () async {
    final t = _FakeTrack(failWith: _disposed);
    final errors = await _errorsReaching(() => _remote(t).disable());
    expect(errors, isEmpty);
    expect(t.sets, [false], reason: 'the call was made, and its failure was ignored');
  });

  test('enable() of a started track the native side has disposed: nothing reaches the zone of the app', () async {
    final t = _FakeTrack(failWith: _disposed);
    final errors = await _errorsReaching(() async {
      final track = _remote(t);
      await track.start();
      await track.enable();
      await track.stop();
    });
    expect(errors, isEmpty);
  });

  test('RemoteTrack.stop() on a participant update after the native track is gone: nothing reaches the zone of the app', () async {
    final t = _FakeTrack(failWith: _disposed);
    final track = _remote(t);
    final errors = await _errorsReaching(() async {
      await track.start();
      await track.stop();
    });
    expect(errors, isEmpty);
    expect(t.sets, contains(false), reason: 'stop() disables the track');
  });

  test('a track that is alive still ends disabled', () async {
    final t = _FakeTrack();
    final track = _remote(t);
    await track.start();
    expect(t.enabled, isTrue);
    await track.disable();
    expect(t.enabled, isFalse);
    await track.enable();
    expect(t.enabled, isTrue);
    await track.stop();
    expect(t.enabled, isFalse);
  });

  test('an async error that is NOT "disposed" is still told (it is not hidden by this fix)', () async {
    final t = _FakeTrack(failWith: StateError('something else'));
    final errors = await _errorsReaching(() => _remote(t).disable());
    expect(errors.single, isA<StateError>());
  });

  test('a SYNCHRONOUS error of the setter is still a synchronous error of the caller (setNativeEnabled does not turn it into an unhandled one)', () async {
    final t = _FakeTrack(throwSync: StateError('sync'));
    final errors = await _errorsReaching(() async {
      expect(() => setNativeEnabled(t, false), throwsA(isA<StateError>()));
    });
    expect(errors, isEmpty, reason: 'it was thrown to the caller, not to the zone');
  });

  test('disable() with a setter that throws synchronously: the old behaviour (logged by its own catch), nothing reaches the zone', () async {
    final t = _FakeTrack(throwSync: StateError('sync'));
    final errors = await _errorsReaching(() => _remote(t).disable());
    expect(errors, isEmpty);
  });

  test('the same message in another shape (a plain Exception) is also ignored', () async {
    final t = _FakeTrack(failWith: Exception('MediaStreamTrack has been disposed.'));
    final errors = await _errorsReaching(() => _remote(t).disable());
    expect(errors, isEmpty);
  });
}
