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

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:synchronized/synchronized.dart' as sync;

import '../hardware/hardware.dart';
import '../logger.dart';
import '../support/native.dart';
import '../support/native_audio.dart';
import '../support/platform.dart';
import 'local/local.dart';
import 'remote/remote.dart';

enum AudioTrackState {
  none,
  remoteOnly,
  localOnly,
  localAndRemote,
}

typedef ConfigureNativeAudioFunc = Future<NativeAudioConfiguration> Function(AudioTrackState state);

// it's possible to set custom function here to customize audio session configuration
ConfigureNativeAudioFunc onConfigureNativeAudio = defaultNativeAudioConfigurationFunc;

final _trackCounterLock = sync.Lock();
AudioTrackState _audioTrackState = AudioTrackState.none;

AudioTrackState get audioTrackState => _audioTrackState;

int _localTrackCount = 0;
int _remoteTrackCount = 0;

mixin LocalAudioManagementMixin on LocalTrack, AudioTrack {
  @override
  Future<bool> onPublish() async {
    final didUpdate = await super.onPublish();
    if (didUpdate) {
      // update counter
      await _trackCounterLock.synchronized(() async {
        _localTrackCount++;
        await _onAudioTrackCountDidChange();
      });
    }
    return didUpdate;
  }

  @override
  Future<bool> onUnpublish() async {
    final didUpdate = await super.onUnpublish();
    if (didUpdate) {
      // update counter
      await _trackCounterLock.synchronized(() async {
        _localTrackCount--;
        await _onAudioTrackCountDidChange();
      });
    }
    return didUpdate;
  }
}
mixin RemoteAudioManagementMixin on RemoteTrack, AudioTrack {
  /// Start playing audio track. On web platform, create an audio element and
  /// start playback
  @override
  Future<bool> start() async {
    final didStart = await super.start();
    if (didStart) {
      await _trackCounterLock.synchronized(() async {
        _remoteTrackCount++;
        await _onAudioTrackCountDidChange();
      });
    }
    return didStart;
  }

  @override
  Future<bool> stop() async {
    final didStop = await super.stop();
    if (didStop) {
      await _trackCounterLock.synchronized(() async {
        _remoteTrackCount--;
        await _onAudioTrackCountDidChange();
      });
    }
    return didStop;
  }
}

Future<void> _onAudioTrackCountDidChange() async {
  logger.fine('onAudioTrackCountDidChange: '
      'local: $_localTrackCount, remote: $_remoteTrackCount');

  final newState = _computeAudioTrackState();

  if (_audioTrackState != newState) {
    _audioTrackState = newState;
    logger.fine('didUpdateSate: $_audioTrackState');

    // Android: re-apply the profile for the NEW state. This used to run on iOS
    // only, so an Android session kept whatever profile it was given at connect
    // for its whole life — a listener who later took the microphone stayed on
    // the media profile, with no working echo canceller, for as long as they
    // spoke. The switch applies the cached configuration when it activates for
    // the first local track, so setting it here, as the track appears, is what
    // makes a publisher's session a voice session.
    if (lkPlatformIs(PlatformType.android)) {
      try {
        await rtc.Helper.setAndroidAudioConfiguration(
            androidAudioConfigurationFor(_audioTrackState));
        // The communication profile routes to the earpiece by default, and a
        // live broadcaster holding the phone in front of them must stay on the
        // loudspeaker. Re-asserted here because the profile change is what
        // resets it.
        if (_audioTrackState == AudioTrackState.localOnly ||
            _audioTrackState == AudioTrackState.localAndRemote) {
          await Hardware.instance.setSpeakerphoneOn(true);
        }
        await reassertMediaRoute();
      } catch (error) {
        logger.warning('failed to configure android audio ${error}');
      }
    }

    NativeAudioConfiguration? config;
    if (lkPlatformIs(PlatformType.iOS)) {
      // Only iOS for now...
      config = await onConfigureNativeAudio.call(_audioTrackState);

      if (Hardware.instance.forceSpeakerOutput) {
        config = config.copyWith(
          appleAudioCategoryOptions: {
            ...?config.appleAudioCategoryOptions,
            AppleAudioCategoryOption.defaultToSpeaker,
          },
        );
      }
    }

    if (config != null) {
      logger.fine('configuring for ${_audioTrackState} using ${config}...');
      try {
        if (Hardware.instance.isAutomaticConfigurationEnabled) {
          logger.fine('configuring native audio...');
          await Native.configureAudio(config);
        }
      } catch (error) {
        logger.warning('failed to configure ${error}');
      }
    }
  }
}

AudioTrackState _computeAudioTrackState() {
  if (_localTrackCount > 0 && _remoteTrackCount == 0) {
    return AudioTrackState.localOnly;
  } else if (_localTrackCount == 0 && _remoteTrackCount > 0) {
    return AudioTrackState.remoteOnly;
  } else if (_localTrackCount > 0 && _remoteTrackCount > 0) {
    return AudioTrackState.localAndRemote;
  }
  // Default
  return AudioTrackState.none;
}

Future<NativeAudioConfiguration> defaultNativeAudioConfigurationFunc(AudioTrackState state) async {
  if (state == AudioTrackState.none) {
    return NativeAudioConfiguration.soloAmbient;
  } else if (state == AudioTrackState.remoteOnly && Hardware.instance.preferSpeakerOutput) {
    return NativeAudioConfiguration.playback;
  }

  return Hardware.instance.preferSpeakerOutput
      ? NativeAudioConfiguration.playAndRecordSpeaker
      : NativeAudioConfiguration.playAndRecordReceiver;
}

/// Whether the automatic Android audio configuration applied on connect picks
/// the media profile (`MODE_NORMAL` + `music` stream) instead of the
/// communication (telephony) profile. True for both `bypassVoiceProcessing`
/// (raw mic) and `mediaAudioProfile` (software APM kept).
bool get useMediaAndroidAudioConfiguration => Native.bypassVoiceProcessing || Native.useMediaAudioProfile;

/// The Android audio profile for a given track state, under the media profile.
///
/// A LISTENER gets the media profile: `MODE_NORMAL` + the music stream, so the
/// room is not a phone call — other apps keep the microphone, playout routes
/// like music, the volume buttons move media volume. That is the whole reason
/// the media profile exists and it costs a listener nothing, because a listener
/// has no microphone open and therefore no echo to cancel.
///
/// A PUBLISHER gets the communication profile, and must. Under `MODE_NORMAL`
/// the output path is the music path: buffered, high latency, and latency that
/// varies per device. WebRTC's software canceller aligns the microphone against
/// what it played, and it can only do that inside a bounded delay window — past
/// it, it reports an echo it cannot subtract and removes nothing.
///
/// Measured on 2026-09-20 across a live Egypt ↔ Bangladesh battle on the SAME
/// build: one handset converged (ERL ~20 dB, ERLE 6-9 dB — cancelling), the
/// other sat at ERL -28 dB with ERLE 0.18 dB for its entire session — the
/// canceller running, seeing the microphone far louder than the reference it
/// was given, and subtracting nothing. When that second user muted, the first
/// heard "perfect" audio: the loop closed at the microphone of the device whose
/// canceller never converged. Two devices, one build, opposite outcomes — which
/// is what a delay window that some hardware fits and other hardware does not
/// looks like from the outside.
///
/// `MODE_IN_COMMUNICATION` is the path Android tunes for exactly this: the
/// low-latency voice route, with a delay the canceller can align to, plus the
/// platform's own echo control on capture. The profile therefore follows the
/// MICROPHONE, not the session — it flips the moment a local audio track
/// appears and flips back when the last one goes.
///
/// **Exception, opt-in (`UtdmClient.initialize(mediaProfileWhilePublishing: true)`):**
/// the publisher STAYS on the media profile. This is the room decision of
/// 2026-11-16, measured on two shipping apps (Agora and ZEGO, both on a phone
/// in a live room with the microphone open): `MODE_NORMAL`, capture source
/// `MIC`, no system effects, playout `USAGE_MEDIA`, and the echo/noise
/// processing done inside the SDK's own library. A room is never a phone call,
/// not even for the person speaking. The echo canceller then has to cope with
/// the music-path output delay by itself (that is the audio-chain work, not a
/// reason to put the speaker back in call mode). Without the opt-in nothing
/// changes: the paragraph above is the behavior.
rtc.AndroidAudioConfiguration androidAudioConfigurationFor(AudioTrackState state) {
  final publishing = state == AudioTrackState.localOnly ||
      state == AudioTrackState.localAndRemote;
  if (publishing &&
      !(Native.mediaProfileWhilePublishing && useMediaAndroidAudioConfiguration)) {
    return rtc.AndroidAudioConfiguration.communication;
  }
  return useMediaAndroidAudioConfiguration
      ? mediaAndroidAudioConfigurationRouted
      : rtc.AndroidAudioConfiguration.communication;
}

/// The media preset (`MODE_NORMAL`, music stream, media usage) WITH `forceHandleAudioRouting`. The stock `media` preset leaves device
/// routing off, and this configuration is re-applied on every change of the track count (a speaker leaving the seat, a speaker
/// arriving): each time, it switched the room's device handling off, and the output fell back to the earpiece (a listener heard the
/// room low, from the ear piece, and a charger plugged in moved it for a moment). With routing forced the audio library keeps
/// choosing the device (Bluetooth or a wired headset first, then the loudspeaker) outside communication mode too.
final rtc.AndroidAudioConfiguration mediaAndroidAudioConfigurationRouted = rtc.AndroidAudioConfiguration(
  manageAudioFocus: true,
  androidAudioMode: rtc.AndroidAudioMode.normal,
  androidAudioFocusMode: rtc.AndroidAudioFocusMode.gain,
  androidAudioStreamType: rtc.AndroidAudioStreamType.music,
  androidAudioAttributesUsageType: rtc.AndroidAudioAttributesUsageType.media,
  androidAudioAttributesContentType: rtc.AndroidAudioAttributesContentType.unknown,
  forceHandleAudioRouting: true,
);

/// After the audio configuration was re-applied on the media profile: put the output back where a room belongs, the loudspeaker, or
/// a connected Bluetooth / wired headset ahead of it, unless the app chose otherwise (`Hardware.setSpeakerphoneOn(false)`). Never the
/// earpiece by itself.
@visibleForTesting
Future<void> reassertMediaRoute() async {
  if (!useMediaAndroidAudioConfiguration || !Hardware.instance.preferSpeakerOutput) return;
  await rtc.Helper.setSpeakerphoneOnButPreferBluetooth();
}

class NativeAudioManagement {
  static Future<void> start() async {
    // Audio configuration for Android.
    if (lkPlatformIs(PlatformType.android)) {
      // One rule for the profile, here and on every later track-state change:
      // a microphone means the communication path, nothing else means media.
      await rtc.Helper.setAndroidAudioConfiguration(
          androidAudioConfigurationFor(audioTrackState));
    }
  }

  static Future<void> stop() async {
    if (lkPlatformIs(PlatformType.android)) {
      await rtc.Helper.clearAndroidCommunicationDevice();
    }
  }
}
