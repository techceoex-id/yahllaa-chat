import 'package:flutter_test/flutter_test.dart';
import 'package:utd_media_client/src/utdm_client.dart';

/// The native engine is initialized ONCE per process, and on Android the audio
/// device module keeps the audio attributes it was built with for the life of
/// the app. Those attributes decide where playout goes: WebRTC's default is
/// USAGE_VOICE_COMMUNICATION, which Android routes with the phone strategy —
/// under the media profile (MODE_NORMAL) that means the EARPIECE on a large
/// share of devices, for a listener who never touched the mic. Nothing done
/// later at runtime can change the module's attributes, so the media profile
/// must be declared here, at initialize, or the "phone call" character the
/// profile exists to remove comes straight back through the earpiece.
///
/// The same one-shot module also decides which echo canceller runs, and on
/// Android the two available ones cancelled each other out. The plugin builds
/// the module with `setUseHardwareAcousticEchoCanceler(SDK_INT >= Q)`, so on
/// Android 10+ it ANNOUNCES a built-in AEC and libwebrtc's software AEC3 stands
/// down — while the built-in one, which lives in the telephony audio mode,
/// never engages under the media profile's MODE_NORMAL. Measured on a live PK
/// (2026-09-20, 112 samples): media profile applied on all of them, microphone
/// live, ERL/ERLE reported on zero. Nothing was cancelling.
///
/// 2.9.1 broke that deadlock from the software side, by sending
/// `bypassVoiceProcessing` so the module stopped claiming a built-in canceller
/// and AEC3 could run. It worked on some handsets and not others: across one
/// live room on 2026-09-21, a Samsung SM-A175F cancelled 8-12 dB while a Redmi
/// M2004J7AC sat frozen at 0.77 dB — AEC3 present, never converging — and a
/// third phone reported no audio-source stats at all. Software cancellation
/// depends on aligning the microphone to what was played inside a bounded delay
/// window, and that window belongs to the device's audio path, not to us.
///
/// So 2.9.3 breaks the deadlock from the OTHER side: a publisher runs in
/// MODE_IN_COMMUNICATION, which is the built-in canceller's home, and the
/// module keeps its hardware AEC and NS. The platform cancels, on the path
/// Android tunes for. This file therefore asserts the OPPOSITE of what it
/// asserted for one day, and the history above is why.

void main() {
  test('no flags: engine defaults, nothing overridden (Android: only the default AI noise suppression)', () {
    expect(UtdmClient.initializeOptions(isAndroid: true), {'fieldTrials': UtdmClient.defaultAiNsTrial});
    expect(UtdmClient.initializeOptions(isAndroid: false), isEmpty);
  });

  for (final flag in ['mediaAudioProfile', 'bypassVoiceProcessing']) {
    test('$flag: the Android audio device module is built with MEDIA '
        'attributes, so listener playout routes like music, not like a call',
        () {
      final options = UtdmClient.initializeOptions(
        mediaAudioProfile: flag == 'mediaAudioProfile',
        bypassVoiceProcessing: flag == 'bypassVoiceProcessing',
        isAndroid: true,
      );

      final android = options['androidAudioConfiguration'];
      expect(android, isA<Map<String, dynamic>>(),
          reason: 'without this the module keeps USAGE_VOICE_COMMUNICATION '
              'and first-join playout lands on the earpiece');
      final config = android as Map<String, dynamic>;
      expect(config['androidAudioAttributesUsageType'], 'media');
      // The native side applies the attributes ONLY when both are present
      // (it logs a warning and silently skips otherwise) — so the content type
      // is not optional, and it must be a value the native mapping knows.
      expect(config['androidAudioAttributesContentType'], 'speech');
    });
  }

  test('the media profile leaves the platform canceller in place, on every '
      'platform', () {
    // The module keeps its hardware AEC and NS; a publisher meets them in
    // MODE_IN_COMMUNICATION, where they actually run. Sending the bypass here
    // hands the job to software that does not converge on every handset — one
    // live room, three phones, one of them frozen at 0.77 dB.
    for (final android in [true, false]) {
      final options = UtdmClient.initializeOptions(
        mediaAudioProfile: true,
        isAndroid: android,
      );
      expect(options.containsKey('bypassVoiceProcessing'), isFalse);
    }
  });

  test('ANDROID asks for hardware AEC/NS off with the call capture path kept',
      () {
    // The combination upstream cannot express, and the reason the fork exists:
    // turning the hardware pair off via `bypassVoiceProcessing` also swaps the
    // capture source to a raw MIC, and the software canceller cannot track the
    // delay on that path. Measured: 8-12 dB cancelled on a Samsung, nothing at
    // all on a Redmi, on the same build.
    final options =
        UtdmClient.initializeOptions(mediaAudioProfile: true, isAndroid: true);
    expect(options['softwareVoiceProcessing'], isTrue);
    expect(options.containsKey('bypassVoiceProcessing'), isFalse,
        reason: 'that one would take the call capture path with it');
  });

  test('2.12.0: no handset is handed to the platform canceller any more (preferPlatformVoiceProcessing is ignored on Android)', () {
    // Owner decision 2026-11-23: echo cancellation and noise suppression are
    // ours on every phone. A kit that still sends the per-model opt-out (the
    // old M2004J7AC list) gets exactly what every other handset gets.
    final withOptOut = UtdmClient.initializeOptions(
      mediaAudioProfile: true,
      preferPlatformVoiceProcessing: true,
      isAndroid: true,
    );
    final without = UtdmClient.initializeOptions(mediaAudioProfile: true, isAndroid: true);
    expect(withOptOut['softwareVoiceProcessing'], isTrue);
    expect(withOptOut, equals(without), reason: 'the opt-out changes nothing at all');
    expect(withOptOut.containsKey('bypassVoiceProcessing'), isFalse,
        reason: 'the call capture path stays (VOICE_COMMUNICATION, effects off)');
  });

  test('not on iOS — there the voice-processing unit IS the canceller', () {
    final options =
        UtdmClient.initializeOptions(mediaAudioProfile: true, isAndroid: false);
    expect(options.containsKey('softwareVoiceProcessing'), isFalse);
  });

  test('the explicit raw-microphone mode still wins, and asks for neither', () {
    final options = UtdmClient.initializeOptions(
        bypassVoiceProcessing: true, isAndroid: true);
    expect(options['bypassVoiceProcessing'], isTrue);
    expect(options.containsKey('softwareVoiceProcessing'), isFalse,
        reason: 'raw microphone means no processing at all, by definition');
  });

  test('a call-profile initialize asks for nothing', () {
    final options = UtdmClient.initializeOptions(isAndroid: true);
    expect(options.containsKey('softwareVoiceProcessing'), isFalse);
    expect(options, {'fieldTrials': UtdmClient.defaultAiNsTrial});
  });

  test('the media ROUTING declaration survives that', () {
    // Routing and processing are two decisions. Dropping the bypass must not
    // drop the media audio attributes, or a listener's first join goes back to
    // the earpiece.
    final options =
        UtdmClient.initializeOptions(mediaAudioProfile: true, isAndroid: true);
    expect(options['androidAudioConfiguration'], isA<Map<String, dynamic>>());
  });

  test('the explicit bypassVoiceProcessing flag still bypasses, on every '
      'platform', () {
    for (final android in [true, false]) {
      final options = UtdmClient.initializeOptions(
        bypassVoiceProcessing: true,
        isAndroid: android,
      );
      expect(options['bypassVoiceProcessing'], isTrue);
    }
  });

  test('the media declaration never leaks into a call-profile initialize',
      () {
    for (final android in [true, false]) {
      final options = UtdmClient.initializeOptions(
        mediaAudioProfile: false,
        bypassVoiceProcessing: false,
        isAndroid: android,
      );
      expect(options.containsKey('androidAudioConfiguration'), isFalse);
      expect(options.containsKey('bypassVoiceProcessing'), isFalse);
    }
  });

  group('fieldTrials', () {
    test('null or empty: Android gets only the default AI noise suppression; other platforms get nothing', () {
      expect(UtdmClient.initializeOptions(isAndroid: true, fieldTrials: null), {'fieldTrials': UtdmClient.defaultAiNsTrial});
      expect(UtdmClient.initializeOptions(isAndroid: true, fieldTrials: ''), {'fieldTrials': UtdmClient.defaultAiNsTrial});
      expect(UtdmClient.initializeOptions(isAndroid: false, fieldTrials: null), isEmpty);
    });

    test('goes into the same map as the other engine options', () {
      final o = UtdmClient.initializeOptions(isAndroid: true, mediaAudioProfile: true, fieldTrials: 'UTD-AecDelay/Enabled/');
      expect(o['fieldTrials'], 'UTD-AecDelay/Enabled/${UtdmClient.defaultAiNsTrial}');
      expect(o['softwareVoiceProcessing'], isTrue);
      expect(o.containsKey('androidAudioConfiguration'), isTrue);
    });

    test('only UTD- keys leave Dart; a malformed tail is dropped', () {
      expect(UtdmClient.sanitizeFieldTrials('UTD-A/Enabled/WebRTC-Other/Enabled/UTD-B/x/'), 'UTD-A/Enabled/UTD-B/x/');
      expect(UtdmClient.sanitizeFieldTrials('UTD-A/Enabled/UTD-Lonely'), 'UTD-A/Enabled/');
      expect(UtdmClient.sanitizeFieldTrials('WebRTC-Only/Enabled/'), '');
      expect(UtdmClient.initializeOptions(isAndroid: true, fieldTrials: 'WebRTC-Only/Enabled/'),
          {'fieldTrials': UtdmClient.defaultAiNsTrial});
    });
  });

  group('AI noise suppression by default (owner 2026-11-23)', () {
    test('the default is the measured one: RNNoise, floor 30', () {
      expect(UtdmClient.defaultAiNsTrial, 'UTD-AiNs/Enabled,model:rnnoise,floor:30/');
    });

    test('the server kill switch UTD-AiNs/Disabled/ wins: no default is added', () {
      expect(UtdmClient.initializeOptions(isAndroid: true, fieldTrials: 'UTD-AiNs/Disabled/')['fieldTrials'], 'UTD-AiNs/Disabled/');
      expect(UtdmClient.initializeOptions(isAndroid: true, fieldTrials: 'UTD-AecDelay/Enabled/UTD-AiNs/Disabled/')['fieldTrials'],
          'UTD-AecDelay/Enabled/UTD-AiNs/Disabled/');
    });

    test('server settings of its own are kept as they are', () {
      const own = 'UTD-AiNs/Enabled,model:gtcrn/';
      expect(UtdmClient.initializeOptions(isAndroid: true, fieldTrials: own)['fieldTrials'], own);
    });

    test('a key that only ends with UTD-AiNs is not taken for it', () {
      expect(UtdmClient.withDefaultAiNs('UTD-AiNsX/Enabled/', android: true), 'UTD-AiNsX/Enabled/${UtdmClient.defaultAiNsTrial}');
    });
  });

  // Coordinator 2026-11-23: the AI residual-echo suppressor (UTD-AiRes) on by default on 64-bit ARM Android only, the
  // server kill switch UTD-AiRes/Disabled/ wins, never on 32-bit ARM.
  group('default AI residual-echo suppressor (UTD-AiRes)', () {
    tearDown(() => UtdmClient.debugIsArm64 = null);

    test('the default is the measured one: t 300, s 500, render gate on', () {
      expect(UtdmClient.defaultAiResTrial, 'UTD-AiRes/Enabled,t:300,s:500,gate:1/');
    });

    test('64-bit ARM Android: added after the AI noise suppression', () {
      UtdmClient.debugIsArm64 = true;
      expect(UtdmClient.initializeOptions(isAndroid: true),
          {'fieldTrials': '${UtdmClient.defaultAiNsTrial}${UtdmClient.defaultAiResTrial}'});
    });

    test('32-bit ARM (or any other ABI): not added', () {
      UtdmClient.debugIsArm64 = false;
      expect(UtdmClient.initializeOptions(isAndroid: true), {'fieldTrials': UtdmClient.defaultAiNsTrial});
    });

    test('not Android: nothing, even on a 64-bit ARM machine', () {
      UtdmClient.debugIsArm64 = true;
      expect(UtdmClient.initializeOptions(isAndroid: false), isEmpty);
    });

    test('the server kill switch UTD-AiRes/Disabled/ wins: no default is added', () {
      UtdmClient.debugIsArm64 = true;
      expect(UtdmClient.initializeOptions(isAndroid: true, fieldTrials: 'UTD-AiRes/Disabled/')['fieldTrials'],
          'UTD-AiRes/Disabled/${UtdmClient.defaultAiNsTrial}');
    });

    test('Amr: the AI NS kill switch UTD-AiNs/Disabled/ turns both off', () {
      UtdmClient.debugIsArm64 = true;
      expect(UtdmClient.initializeOptions(isAndroid: true, fieldTrials: 'UTD-AiNs/Disabled/')['fieldTrials'], 'UTD-AiNs/Disabled/');
    });

    test('server AI NS settings of its own (enabled): the residual-echo suppressor is added', () {
      UtdmClient.debugIsArm64 = true;
      expect(UtdmClient.initializeOptions(isAndroid: true, fieldTrials: 'UTD-AiNs/Enabled,model:gtcrn/')['fieldTrials'],
          'UTD-AiNs/Enabled,model:gtcrn/${UtdmClient.defaultAiResTrial}');
    });

    test('UTD-AiRes/Disabled/ turns only the residual-echo suppressor off and reaches the engine as it is', () {
      UtdmClient.debugIsArm64 = true;
      expect(UtdmClient.initializeOptions(isAndroid: true, fieldTrials: 'UTD-AiNs/Disabled/UTD-AiRes/Disabled/')['fieldTrials'],
          'UTD-AiNs/Disabled/UTD-AiRes/Disabled/');
    });

    test('a key that only ends with UTD-AiRes is not taken for it', () {
      UtdmClient.debugIsArm64 = true;
      expect(UtdmClient.withDefaultAiNs('UTD-AiResX/Enabled/', android: true),
          'UTD-AiResX/Enabled/${UtdmClient.defaultAiNsTrial}${UtdmClient.defaultAiResTrial}');
    });
  });
}
