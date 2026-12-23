// Copyright 2026 UTD Software Solutions.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../logger.dart';
import '../music_player.dart';
import 'local/local.dart';

/// Whether the app is in the background, from the Flutter lifecycle. `inactive` (a permission dialog, the app switcher) is not the
/// background. Without a Flutter binding (a plain Dart test) the answer is "no": nothing is released.
class AppBackgroundWatcher with WidgetsBindingObserver {
  AppBackgroundWatcher() {
    try {
      final binding = WidgetsBinding.instance;
      binding.addObserver(this);
      _attached = true;
      final state = binding.lifecycleState;
      backgrounded.value = state == AppLifecycleState.paused || state == AppLifecycleState.hidden;
    } catch (_) {
      backgrounded.value = false;
    }
  }

  final ValueNotifier<bool> backgrounded = ValueNotifier(false);
  bool _attached = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      backgrounded.value = true;
    } else if (state == AppLifecycleState.resumed) {
      backgrounded.value = false;
    }
  }

  void dispose() {
    if (_attached) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {
        // no binding any more
      }
    }
    backgrounded.dispose();
  }
}

/// The ZEGO-like mute needs the microphone capture to stay open while the user is muted (silence is sent, the echo canceller keeps
/// learning, an unmute is instant: the only mute of the microphone, unless the server kill switch is on). The capture must still be closed
/// when nobody can hear a reason to keep the microphone: **the track is muted and the app is in the background** ([LocalTrack.releaseCapture],
/// the OS microphone indicator goes off), and opened again, still muted, when the app is back ([LocalTrack.reacquireCapture]). An unmute of a
/// released track opens the capture by itself ([LocalTrack.unmute]).
///
/// The state is the track's own ([LocalTrack.captureReleased]), so the guard keeps none. Calls are serialized: a release and a reacquire
/// never overlap, and each one looks at the state when its turn comes.
class MicCaptureGuard {
  MicCaptureGuard({required ValueListenable<bool> backgrounded, required Iterable<LocalTrack> Function() tracks})
      : _backgrounded = backgrounded,
        _tracks = tracks {
    _backgrounded.addListener(_changed);
    UtdmMusicPlayer.instance.publishing.addListener(_changed);
  }

  final ValueListenable<bool> _backgrounded;
  final Iterable<LocalTrack> Function() _tracks;
  bool _disposed = false;
  Future<void> _tail = Future<void>.value();

  void _changed() => unawaited(evaluate());

  /// Call when the app moves to or from the background, or when a microphone track is published, muted or unmuted.
  Future<void> evaluate() {
    final run = _tail.then((_) async {
      if (_disposed) return;
      // A song that is sent to the room runs on the pulse of the microphone capture: while it is sent the capture stays open in the
      // background too (the system microphone indicator stays on; the microphone itself is silenced in the audio library while muted).
      final background = _backgrounded.value && !UtdmMusicPlayer.instance.publishing.value;
      for (final t in _tracks().toList()) {
        try {
          if (background) {
            if (t.muted && !t.captureReleased) await t.releaseCapture();
          } else if (t.captureReleased) {
            await t.reacquireCapture();
          }
        } catch (e) {
          // stays as it was; the next change tries again, and an unmute of a released track opens the capture itself (and fails loudly)
          logger.warning('MicCaptureGuard: ${background ? 'release' : 'reacquire'} failed: $e');
        }
      }
    });
    _tail = run.then((_) {}, onError: (_) {});
    return run;
  }

  void dispose() {
    _disposed = true;
    _backgrounded.removeListener(_changed);
    UtdmMusicPlayer.instance.publishing.removeListener(_changed);
  }
}
