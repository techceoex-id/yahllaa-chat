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

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb, visibleForTesting;
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;

import 'core/transport.dart' show Transport;
import 'audio_processing.dart';
import 'logger.dart';
import 'support/native.dart';
import 'support/platform.dart' show PlatformType, lkPlatformIs, lkPlatformIsMobile;

/// Main entry point to connect to a room.
/// {@category Room}
class UtdmClient {
  static const version = '2.9.6';

  /// How many publisher offers went unanswered in this process (each one started a full reconnect, or was left to one already
  /// running). Read it to learn how often the media server fails to answer a renegotiation in the field.
  static int get negotiationTimeouts => Transport.negotiationTimeouts;

  /// Initialize the WebRTC plugin. If this is not manually called, will be
  /// initialized with default settings.
  /// This method must be called before calling any UTD Media SDK API.
  ///
  /// [bypassVoiceProcessing] keeps its historical semantics: media audio
  /// profile AND all audio processing off — the native audio device module
  /// drops its hardware/OS voice-processing path (Android hardware AEC/NS,
  /// the Apple voice-processing audio unit) and capture constraints disable
  /// the software APM (AEC/NS/AGC) too. Raw microphone.
  ///
  /// [mediaAudioProfile] keeps ONLY the first layer. The OS session and routing
  /// are the media profile — Android `MODE_NORMAL` + the `music` stream, no
  /// Apple voice-processing unit — so the app is never "in a call": other apps
  /// keep the microphone (a listener can record a WhatsApp voice note with the
  /// room open), playout routes like music instead of to the earpiece, and the
  /// volume buttons move media volume. Audio PROCESSING is left alone: the
  /// native audio device module keeps its hardware AEC/NS and its
  /// VOICE_COMMUNICATION capture source, and the software APM keeps following
  /// [AudioCaptureOptions] — echoCancellation / noiseSuppression /
  /// autoGainControl are honored and run inside WebRTC. This is the right mode
  /// for live/audio rooms that need media-quality routing WITH echo
  /// cancellation for on-seat speakers.
  ///
  /// That known limit on Android was real, and it is what this mode now works
  /// around. A device advertising a built-in AEC makes libwebrtc's APM stand
  /// down in its favour, and the built-in one does not engage under
  /// `MODE_NORMAL` — so on Android 10+, where the plugin builds the module
  /// with `setUseHardwareAcousticEchoCanceler(true)`, NEITHER canceller ran.
  /// Measured on a live battle on 2026-09-20: 112 samples, media profile on all of
  /// them, microphone live, ERL/ERLE reported on zero, echo audible to both
  /// sides.
  ///
  /// The module builder has no separate "hardware AEC off" switch, so on
  /// ANDROID this mode now sends the plugin's `bypassVoiceProcessing` option
  /// to the ENGINE — which stops the module claiming a built-in AEC — while
  /// leaving [Native.bypassVoiceProcessing] false, so the capture constraints
  /// keep software AEC/NS/AGC on and AEC3 actually runs. The cost is the rest
  /// of that option's bundle: raw MIC capture source, stereo input/output, and
  /// no hardware NS. On iOS nothing changes: the option there bypasses the
  /// voice-processing unit, which is the canceller and does engage.
  ///
  /// The proof that it works is the telemetry, not a listening test: ERL/ERLE
  /// arriving at all means a canceller is running.
  ///
  /// If both are true, [bypassVoiceProcessing] wins (processing stays off).
  ///
  /// [mediaProfileWhilePublishing] (Android, default false): a participant who
  /// holds a local microphone track stays on the media profile (`MODE_NORMAL`)
  /// instead of being moved to the communication profile. Only effective with
  /// [mediaAudioProfile] (or [bypassVoiceProcessing]). It is a Dart-side switch
  /// only; it changes no native option. Not set = the behavior of 2.9.x.
  static Future<void> initialize({
    bool bypassVoiceProcessing = false,
    bool mediaAudioProfile = false,
    bool preferPlatformVoiceProcessing = false,
    bool mediaProfileWhilePublishing = false,
    String? fieldTrials,
  }) async {
    if (debugIsAndroid == true || lkPlatformIsMobile()) {
      // Set the Dart-side flags before the first await so synchronous callers
      // (e.g. a connect that starts right after this call) already observe them.
      Native.bypassVoiceProcessing = bypassVoiceProcessing;
      Native.useMediaAudioProfile = mediaAudioProfile && !bypassVoiceProcessing;
      Native.mediaProfileWhilePublishing = mediaProfileWhilePublishing;
      Native.muteKeepsMicDisabled = sanitizeFieldTrials(fieldTrials).contains(muteKeepsMicDisabledTrial);

      final wantsMedia = bypassVoiceProcessing || mediaAudioProfile;
      // The native engine is built ONCE per process, and the options below
      // only apply to that one build. flutter_webrtc initializes it
      // implicitly (with no options) on the FIRST native call of any kind —
      // enumerating devices, creating a renderer, a speakerphone toggle — so
      // if anything touched the engine before this call, the media profile
      // requested here is silently dropped for the rest of the process:
      // Android playout keeps USAGE_VOICE_COMMUNICATION and hardware voice
      // processing, iOS keeps the voice-processing unit — the room sounds
      // like a phone call and no later configuration can undo it. Detect it
      // and say so loudly instead of letting it pass as "works on my phone".
      if (profileCannotBeApplied(
        engineInitialized: rtc.WebRTC.initialized,
        engineProfileIsMedia: _engineAudioProfileIsMedia,
        wantsMedia: wantsMedia,
      )) {
        const msg = '[UtdmClient] the media engine was already initialized '
            'before UtdmClient.initialize() — the requested audio profile '
            'CANNOT be applied for the rest of this process (the engine is '
            'built once). Anything that touches WebRTC (device enumeration, a '
            'video renderer, a speakerphone toggle, another room/call kit) '
            'must run AFTER the kit that owns the audio profile initializes.';
        logger.severe(msg);
        debugPrint(msg);
        return;
      }
      if (!rtc.WebRTC.initialized) _engineAudioProfileIsMedia = wantsMedia;

      final options = initializeOptions(
        bypassVoiceProcessing: bypassVoiceProcessing,
        mediaAudioProfile: mediaAudioProfile,
        preferPlatformVoiceProcessing: preferPlatformVoiceProcessing,
        fieldTrials: fieldTrials,
        isAndroid: debugIsAndroid,
      );
      // The audio library takes the same two settings itself (the official flutter_webrtc ignores them), before the engine is built.
      // The options map below still carries them, so a fork of the plugin that reads them keeps working.
      if (debugNativeInitialize != null || !rtc.WebRTC.initialized) {
        final engine = await UtdmAudioProcessing.configureEngine(
          softwareVoiceProcessing: options['softwareVoiceProcessing'] == true ? true : null,
          fieldTrials: options['fieldTrials'] as String?,
        );
        if (engine.isNotEmpty) logger.info('[UtdmClient] engine settings taken by the audio library: $engine');
      }
      final nativeInitialize = debugNativeInitialize;
      if (nativeInitialize != null) {
        await nativeInitialize(options);
      } else {
        await rtc.WebRTC.initialize(options: options);
      }
    }
  }

  /// Test seam: pretend to be on Android (the platform checks of [initialize] and the options it builds).
  @visibleForTesting
  /// The field trial that turns the keep-open mute off for the whole process (native and Dart).
  static const String muteKeepsMicDisabledTrial = 'UTD-MuteKeepsMic/Disabled/';

  static bool? debugIsAndroid;

  /// Test seam: replaces the plugin's `WebRTC.initialize`, which builds the native engine. Receives the options map.
  @visibleForTesting
  static Future<void> Function(Map<String, dynamic> options)? debugNativeInitialize;

  /// Decides whether a requested profile can still reach the native engine.
  /// An engine initialized by an implicit native call ([engineProfileIsMedia]
  /// null) is a CALL-profile engine — nobody passed media options to it.
  @visibleForTesting
  static bool profileCannotBeApplied({
    required bool engineInitialized,
    required bool? engineProfileIsMedia,
    required bool wantsMedia,
  }) {
    if (!engineInitialized) return false;
    return (engineProfileIsMedia ?? false) != wantsMedia;
  }

  /// The audio profile the native engine was actually built with in this
  /// process — `true` = media (no OS voice processing), `false` = the call
  /// profile, `null` = built implicitly by a native call that bypassed
  /// [initialize] (which means the CALL profile, with no way to know who).
  static bool? _engineAudioProfileIsMedia;

  /// Whether this process's media engine is running the media audio profile.
  /// Kits assert this after [initialize] to catch an app that touched the
  /// engine first — the one ordering mistake no later call can repair.
  static bool get engineHasMediaAudioProfile =>
      _engineAudioProfileIsMedia == true;

  /// The native engine options [initialize] hands to the platform. Pure — no
  /// platform calls — so the contract is testable without a device.
  @visibleForTesting
  static Map<String, dynamic> initializeOptions({
    bool bypassVoiceProcessing = false,
    bool mediaAudioProfile = false,
    /// Hand echo cancellation to the DEVICE instead of asking for ours.
    ///
    /// For handsets where the software canceller measurably does not run.
    /// Measured on a Xiaomi M2004J7AC (Android 12) with our fork active and the
    /// media profile confirmed applied: ERL frozen at -29.1 dB and ERLE frozen
    /// at 0.18 across 24 consecutive samples — one distinct value, which is an
    /// instantiated canceller that never processed anything. On the same build
    /// a Samsung SM-A175F reported nine distinct ERLE values and removed up to
    /// 12 dB.
    ///
    /// There is nothing left to configure on such a device: hardware
    /// cancellation off, call capture path kept, software cancellation
    /// requested and confirmed delivered. It simply does not run. So that
    /// handset gets the platform's canceller — which is what cleaned its audio
    /// in the field — and the kit decides per model.
    ///
    /// **Ignored on Android since 2.12.0** (owner decision, 2026-11-23: echo
    /// cancellation and noise suppression are ours on every phone, with no
    /// per-model exception). The audio library now runs its own canceller on
    /// that path, so the media profile always asks for it. Kept so existing
    /// callers still compile.
    bool preferPlatformVoiceProcessing = false,

    /// WebRTC field trials for the engine, applied ONCE when the native engine is built (like every option here). The
    /// string is `Key/Value/Key2/Value2/`; the native side passes only keys that start with `UTD-`, and so does
    /// [sanitizeFieldTrials], which drops everything else before it is sent. Null or empty: nothing is sent.
    String? fieldTrials,

    /// Overrides the platform check, for tests.
    bool? isAndroid,
  }) {
    final media = bypassVoiceProcessing || mediaAudioProfile;
    final android = isAndroid ?? lkPlatformIs(PlatformType.android);
    final trials = withDefaultAiNs(sanitizeFieldTrials(fieldTrials), android: android);
    return <String, dynamic>{
      // ONLY the explicit raw-microphone mode drops the native voice-processing
      // path. On Android that one option bundles five ADM build settings —
      // hardware AEC off, hardware NS off, stereo input, stereo output, and
      // MediaRecorder.AudioSource.MIC instead of VOICE_COMMUNICATION — and on
      // Apple it bypasses the voice-processing IO unit.
      //
      // [mediaAudioProfile] does NOT set it. That is a decision we made, then
      // reversed within a day, and the reason is worth keeping.
      //
      // The original defect: the plugin builds the Android module with
      // `setUseHardwareAcousticEchoCanceler(SDK_INT >= Q)`, so on Android 10+
      // the module ANNOUNCES a built-in canceller and libwebrtc's software AEC3
      // stands down for it — while the built-in one, which lives in the
      // telephony audio mode, never engaged because the media profile is
      // MODE_NORMAL. Each canceller stepped aside for the other and nothing
      // cancelled anything. Measured: 112 samples, microphone live, ERL/ERLE on
      // zero of them.
      //
      // 2.9.1 broke the deadlock from the software side, by sending this option
      // so the module stopped claiming a built-in canceller and AEC3 could run.
      // It worked — on some handsets. Measured across one live room on three
      // phones: a Samsung SM-A175F cancelled 8-12 dB, while a Redmi M2004J7AC
      // sat at 0.77 dB with the figure frozen — AEC3 present and never
      // converging — and a third handset reported no audio-source stats at all.
      // Software echo cancellation depends on aligning the microphone to what
      // was played inside a bounded delay window, and that window is a property
      // of the device's audio path, not of our code. Some fit. Some never will.
      //
      // So the deadlock is broken from the OTHER side, in 2.9.3: a publisher now
      // runs in MODE_IN_COMMUNICATION (see `audio_management.dart`), which is
      // the built-in canceller's home. Leave the module's hardware AEC and NS in
      // place and the platform cancels, on the path Android itself tunes for —
      // the arrangement every voice product ships. The hardware noise
      // suppressor comes back with it, which the software path had also been
      // turning off.
      //
      // The cost is honest and worth naming: where the hardware canceller takes
      // over, the software one stands down and stops reporting, so ERL/ERLE
      // arrive null on those devices. Null now means "the platform is doing it",
      // and the device model that ships with every report is what tells us which
      // handsets those are.
      //
      // ONLY the explicit raw-microphone mode still drops the native path. On
      // Android that one option bundles five module settings — hardware AEC off,
      // hardware NS off, stereo input, stereo output, and
      // MediaRecorder.AudioSource.MIC instead of VOICE_COMMUNICATION — and on
      // Apple it bypasses the voice-processing IO unit.
      if (bypassVoiceProcessing) 'bypassVoiceProcessing': true,
      // Hardware AEC and NS off, and NOTHING ELSE changed — the combination
      // upstream cannot express, and the one the commercial SDKs ship.
      //
      // `bypassVoiceProcessing` above turns the hardware pair off, but it also
      // swaps the capture source to a raw MIC, forces stereo in and out, and
      // drops the low-latency path. The capture source is what breaks software
      // cancellation: AEC3 aligns the microphone against what was played inside
      // a bounded delay window, and VOICE_COMMUNICATION is the low-latency path
      // Android tunes for exactly that. Handed the raw mic, it cannot track the
      // delay — measured on 2026-09-21 across one live room on three handsets
      // on one build: 8-12 dB cancelled on a Samsung, 0.18-1.3 dB (nothing) on
      // a Redmi Note 9, no stats at all on a third. The two failing devices
      // also never went quiet on the wire while their user was silent, because
      // the noise suppressor lives in the same module and was not running
      // either.
      //
      // Handing the job to the platform instead is not the safe answer: the
      // hardware canceller is broken on a long tail of devices that advertise
      // it — Signal ships a device blacklist for this — and ZEGO's own
      // documentation says the system canceller is weaker on some Android
      // handsets, which is why their default mode uses their own.
      //
      // So we ask for the one combination that works. Since 2.12.0 the audio
      // library (io.utdstream:rtc) takes it itself: initialize() hands it over
      // through UtdmAudioProcessing.configureEngine before the engine is built,
      // whatever flutter_webrtc the app uses (the official one ignores this
      // option key). The key stays in this map only so an app that still
      // overrides flutter_webrtc with our old fork (webrtc-utd) keeps working;
      // the fork is no longer required.
      // 2.12.0: preferPlatformVoiceProcessing no longer opts a handset out (ours
      // on every phone, owner 2026-11-23).
      if (mediaAudioProfile && !bypassVoiceProcessing && android)
        'softwareVoiceProcessing': true,
      // Android: the audio device module is built ONCE, here, and its playout
      // AudioTrack keeps the attributes it was built with — by default
      // WebRTC's USAGE_VOICE_COMMUNICATION. Android routes that usage with
      // the phone strategy: under MODE_NORMAL, with nobody having forced the
      // speaker, playout goes to the EARPIECE on a large share of devices.
      // Nothing at runtime repairs it: setAndroidAudioConfiguration only
      // configures the audio switch (focus/mode/stream), never the module,
      // and the switch's own device routing activates only once a LOCAL
      // audio track exists — so a pure listener on the media profile heard
      // their first join through the earpiece. Media attributes make playout
      // route like music (speaker / A2DP / wired) by platform policy, with
      // no activation step. The native side applies them only when BOTH
      // fields are present.
      if (trials.isNotEmpty) 'fieldTrials': trials,
      if (media)
        'androidAudioConfiguration': rtc.AndroidAudioConfiguration(
          androidAudioAttributesUsageType:
              rtc.AndroidAudioAttributesUsageType.media,
          androidAudioAttributesContentType:
              rtc.AndroidAudioAttributesContentType.speech,
        ).toMap(),
    };
  }

  /// The AI noise suppression the audio library runs by default on Android (owner, 2026-11-23: one setting for every app,
  /// the one measured against ZEGO: RNNoise, floor 30 dB). Sent unless the trials already carry a `UTD-AiNs` key: the server
  /// turns it off with `UTD-AiNs/Disabled/` (the kill switch) or picks other settings with its own `UTD-AiNs/Enabled,...`.
  static const String defaultAiNsTrial = 'UTD-AiNs/Enabled,model:rnnoise,floor:30/';

  /// The AI residual-echo suppressor inside the echo canceller (`UTD-AiRes`, A-15), on by default on 64-bit ARM Android
  /// only (coordinator, 2026-11-23: on a Samsung A17 it removed the short echo of the first microphone opening, 0 of 10
  /// runs against 6 of 10 without it; ~130 us per 10 ms at the measured clock). The audio library's CPU guard turns it
  /// off for the rest of the process on a phone too slow for it. Sent only together with the AI noise suppression it was
  /// measured with (Amr: `UTD-AiNs/Disabled/` turns both off) and unless the trials already carry a `UTD-AiRes` key: the
  /// server turns it alone off with `UTD-AiRes/Disabled/` (the kill switch). Never on 32-bit ARM: the check is the ABI this
  /// process runs (the Dart VM's, e.g. a 32-bit build on a 64-bit phone is not 64-bit), not what the phone supports.
  static const String defaultAiResTrial = 'UTD-AiRes/Enabled,t:300,s:500,gate:1/';

  /// Test seam: whether this process runs on 64-bit ARM (null = ask the platform).
  @visibleForTesting
  static bool? debugIsArm64;

  static bool get _isArm64 => debugIsArm64 ?? (!kIsWeb && Platform.version.contains('android_arm64'));

  static bool _hasKey(String trials, String key) => trials.startsWith('$key/') || trials.contains('/$key/');

  @visibleForTesting
  static String withDefaultAiNs(String trials, {required bool android}) {
    if (!android) return trials;
    var out = trials;
    if (!_hasKey(out, 'UTD-AiNs')) out = '$out$defaultAiNsTrial';
    final aiNsOn = out.startsWith('UTD-AiNs/Enabled') || out.contains('/UTD-AiNs/Enabled');
    if (_isArm64 && aiNsOn && !_hasKey(out, 'UTD-AiRes')) out = '$out$defaultAiResTrial';
    return out;
  }

  /// Keeps only the `UTD-` pairs of a field-trials string (`Key/Value/Key2/Value2/`), each as `Key/Value/`; a malformed
  /// tail (a key without a value) is dropped. Returns '' when nothing is left.
  @visibleForTesting
  static String sanitizeFieldTrials(String? raw) {
    if (raw == null || raw.isEmpty) return '';
    final parts = raw.split('/').where((p) => p.isNotEmpty).toList();
    final out = StringBuffer();
    for (var i = 0; i + 1 < parts.length; i += 2) {
      if (parts[i].startsWith('UTD-')) out.write('${parts[i]}/${parts[i + 1]}/');
    }
    return out.toString();
  }
}
