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

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' show AndroidAudioConfiguration, AndroidAudioMode, AndroidAudioStreamType;

import 'package:utd_media_client/src/support/native.dart';
import 'package:utd_media_client/src/track/audio_management.dart';
import 'package:utd_media_client/src/track/options.dart';

/// Flattens the `optional` list-of-single-entry-maps constraint format into
/// one map for assertions.
Map<String, dynamic> optionalConstraints(AudioCaptureOptions options) {
  final constraints = options.toMediaConstraintsMap();
  final optional = (constraints['optional'] as List).cast<Map<String, dynamic>>();
  return {for (final entry in optional) ...entry};
}

void main() {
  tearDown(() {
    Native.bypassVoiceProcessing = false;
    Native.useMediaAudioProfile = false;
    Native.mediaProfileWhilePublishing = false;
  });

  group('AudioCaptureOptions.toMediaConstraintsMap', () {
    test('default mode keeps software audio processing enabled', () {
      const options = AudioCaptureOptions();
      final flat = optionalConstraints(options);

      expect(flat['echoCancellation'], true);
      expect(flat['noiseSuppression'], true);
      expect(flat['autoGainControl'], true);
      expect(flat['googEchoCancellation'], true);
      expect(flat['googNoiseSuppression'], true);
      expect(flat['googAutoGainControl'], true);
    });

    test('mediaAudioProfile keeps software audio processing enabled', () {
      // The media profile must only affect session routing (Android
      // MODE_NORMAL / music stream), never the software APM constraints.
      Native.useMediaAudioProfile = true;

      const options = AudioCaptureOptions();
      final flat = optionalConstraints(options);

      expect(flat['echoCancellation'], true);
      expect(flat['noiseSuppression'], true);
      expect(flat['autoGainControl'], true);
      expect(flat['voiceIsolation'], true);
      expect(flat['googEchoCancellation'], true);
      expect(flat['googEchoCancellation2'], true);
      expect(flat['googNoiseSuppression'], true);
      expect(flat['googNoiseSuppression2'], true);
      expect(flat['googAutoGainControl'], true);
      expect(flat['googDAEchoCancellation'], true);
    });

    test('mediaAudioProfile still honors per-track opt-outs', () {
      Native.useMediaAudioProfile = true;

      const options = AudioCaptureOptions(
        echoCancellation: false,
        noiseSuppression: false,
        autoGainControl: false,
      );
      final flat = optionalConstraints(options);

      expect(flat['echoCancellation'], false);
      expect(flat['noiseSuppression'], false);
      expect(flat['autoGainControl'], false);
    });

    test('bypassVoiceProcessing keeps its historical semantics: all off', () {
      // Published behavior (pub.dev) — must not change: every processing
      // constraint is forced off regardless of AudioCaptureOptions.
      Native.bypassVoiceProcessing = true;

      const options = AudioCaptureOptions(); // all processing requested on
      final flat = optionalConstraints(options);

      expect(flat['echoCancellation'], false);
      expect(flat['noiseSuppression'], false);
      expect(flat['autoGainControl'], false);
      expect(flat['voiceIsolation'], false);
      expect(flat['googEchoCancellation'], false);
      expect(flat['googEchoCancellation2'], false);
      expect(flat['googNoiseSuppression'], false);
      expect(flat['googNoiseSuppression2'], false);
      expect(flat['googAutoGainControl'], false);
      expect(flat['googHighpassFilter'], false);
      expect(flat['googTypingNoiseDetection'], false);
      expect(flat['googDAEchoCancellation'], false);
    });

    test('voiceIsolation constraint follows the voiceIsolation field', () {
      // Regression: it used to be populated from noiseSuppression.
      const options = AudioCaptureOptions(
        noiseSuppression: true,
        voiceIsolation: false,
      );
      expect(optionalConstraints(options)['voiceIsolation'], false);

      const inverse = AudioCaptureOptions(
        noiseSuppression: false,
        voiceIsolation: true,
      );
      expect(optionalConstraints(inverse)['voiceIsolation'], true);
    });
  });

  group('Android audio configuration selection', () {
    test('default is the communication profile', () {
      expect(useMediaAndroidAudioConfiguration, false);
    });

    test('mediaAudioProfile selects the media profile (MODE_NORMAL/music)', () {
      Native.useMediaAudioProfile = true;
      expect(useMediaAndroidAudioConfiguration, true);
    });

    test('bypassVoiceProcessing still selects the media profile', () {
      Native.bypassVoiceProcessing = true;
      expect(useMediaAndroidAudioConfiguration, true);
    });
  });

  // The profile follows the MICROPHONE, not the session.
  //
  // Under the media profile playout takes the music path: buffered, high
  // latency, and latency that differs per device. The software echo canceller
  // aligns the microphone against what it played and can only do that inside a
  // bounded delay window; past it, it subtracts nothing. Measured on
  // 2026-09-20 across one live battle, two handsets, the same build: one
  // converged (ERLE 6-9 dB), the other sat at ERLE 0.18 dB — nothing — for its
  // whole session, and muting it made the other side clean.
  //
  // A listener still gets the media profile, and must: they have no microphone
  // open, so there is nothing to cancel, and the media profile is what keeps
  // the room from behaving like a phone call.
  group('the Android profile follows the microphone', () {
    setUp(() {
      Native.bypassVoiceProcessing = false;
      Native.useMediaAudioProfile = true;
    });

    test('a publisher gets the communication profile', () {
      expect(androidAudioConfigurationFor(AudioTrackState.localOnly),
          AndroidAudioConfiguration.communication);
      expect(androidAudioConfigurationFor(AudioTrackState.localAndRemote),
          AndroidAudioConfiguration.communication,
          reason: 'a host listening to guests is still holding a microphone');
    });

    test('the media profile routes devices: the stock preset left routing off, and every change of the track count (a speaker leaving the seat) reset the room to the earpiece', () {
      final media = androidAudioConfigurationFor(AudioTrackState.remoteOnly);
      expect(media.forceHandleAudioRouting, isTrue);
      expect(media.androidAudioMode, AndroidAudioMode.normal);
      expect(media.androidAudioStreamType, AndroidAudioStreamType.music);
      expect(AndroidAudioConfiguration.media.forceHandleAudioRouting, isNot(true), reason: 'the stock preset is what used to be applied');
      expect(androidAudioConfigurationFor(AudioTrackState.localOnly), AndroidAudioConfiguration.communication, reason: 'the communication preset (publisher, call) is unchanged');
    });

    test('a listener keeps the media profile', () {
      expect(androidAudioConfigurationFor(AudioTrackState.remoteOnly),
          mediaAndroidAudioConfigurationRouted);
      expect(androidAudioConfigurationFor(AudioTrackState.none),
          mediaAndroidAudioConfigurationRouted);
    });

    test('opt-in: the publisher STAYS on the media profile (rooms are never a call)',
        () {
      Native.mediaProfileWhilePublishing = true;
      for (final state in AudioTrackState.values) {
        expect(androidAudioConfigurationFor(state),
            mediaAndroidAudioConfigurationRouted,
            reason: '$state must be MODE_NORMAL + music, with or without a mic');
      }
      final media = androidAudioConfigurationFor(AudioTrackState.localOnly);
      expect(media.androidAudioMode, AndroidAudioMode.normal);
      expect(media.androidAudioStreamType, AndroidAudioStreamType.music);
    });

    test('the opt-in changes nothing without the media profile', () {
      Native.useMediaAudioProfile = false;
      Native.mediaProfileWhilePublishing = true;
      for (final state in AudioTrackState.values) {
        expect(androidAudioConfigurationFor(state),
            AndroidAudioConfiguration.communication);
      }
    });

    test('the opt-in is off by default (published behavior is unchanged)', () {
      expect(Native.mediaProfileWhilePublishing, false);
    });

    test('without the media profile everything is communication, as before',
        () {
      Native.useMediaAudioProfile = false;
      for (final state in AudioTrackState.values) {
        expect(androidAudioConfigurationFor(state),
            AndroidAudioConfiguration.communication);
      }
    });
  });
}
