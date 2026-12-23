import 'dart:developer' as developer;
import 'dart:async' show unawaited;
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:utd_media_client/utd_media_client.dart';
// Utdm does not re-export these from its public barrel, but the "in a call"
// behaviour is driven entirely from them, so we reach into the implementation
// to neutralise it. Pinned to the resolved utd_media_client (2.8.x) API.
// ignore: implementation_imports
import 'package:utd_media_client/src/support/native_audio.dart';
// ignore: implementation_imports
import 'package:utd_media_client/src/support/native.dart';
// ignore: implementation_imports
import 'package:utd_media_client/src/track/audio_management.dart';
import 'audio_log.dart';
import 'device_audio_profile.dart';

/// Configures the RTC engine so an audio room does NOT put the OS into
/// telephony / VoIP ("you're in a call") mode.
///
/// By default Utdm + WebRTC run a voice room in the platform's call profile:
///  * iOS  → `AVAudioSession` `playAndRecord` + mode `voiceChat`
///  * Android → `MODE_IN_COMMUNICATION` + the `voiceCall` stream
///
/// That profile is what makes the OS treat the app as being on a phone call:
/// earpiece-first routing, the volume buttons controlling *call* volume, the
/// system in-call indicator, other apps ducked/interrupted, and — most visibly
/// to users — other apps reporting "you're already in a call" and being blocked
/// from the microphone.
///
/// This applies the media/playback profile instead so none of that happens:
///  * `UtdmClient.initialize(mediaAudioProfile: true)` — makes Utdm's own
///    automatic Android connect path pick `AndroidAudioConfiguration.media`
///    (`MODE_NORMAL`, `music` stream) instead of `communication`, initialises
///    the native audio device module without the OS voice-processing path
///    (no Android hardware AEC/NS registration, no Apple voice-processing IO
///    unit — both of which are what give audio its "phone call" character),
///    and — unlike the old `bypassVoiceProcessing` route — KEEPS WebRTC's
///    software audio processing (AEC/NS/AGC) running on the mic, so on-seat
///    speakers get real echo cancellation instead of a raw microphone.
///  * A custom [onConfigureNativeAudio] — iOS re-applies its audio session on
///    every audio-track change; the default returns `voiceChat`/`videoChat`.
///    We override it to return media-oriented categories/modes: `playback` for
///    listeners, `playAndRecord` + `videoChat` (speaker, never `voiceChat`
///    earpiece) only while the local mic is actually publishing.
///
/// Idempotent and safe to call before every `Room` connect.
/// Which audio profile a session runs on.
///
/// [media] is the profile of every audio room and live stream: the OS never enters telephony / VoIP ("you are in a call")
/// mode, not even for the person speaking: Android stays on `MODE_NORMAL` with the media stream and usage, iOS on a
/// playback (listener) or playAndRecord + videoChat (publisher) session. It is the owner's rule for rooms: a room is never a
/// phone call, not even as an option.
///
/// [call] is for 1:1 audio and video calls only (`UTDCallSession`): there the phone-call profile (earpiece by default,
/// the platform's echo canceller in communication mode) is what the user expects. A call is the only place the SDK asks
/// the OS for `MODE_IN_COMMUNICATION`.
enum UTDAudioProfile { media, call }

class UTDAudioMode {
  UTDAudioMode._();

  static Future<void>? _engineInit;

  static bool _installed = false;

  /// The profile the process-wide native engine was BUILT with, decided by whoever touched it first, or null before that.
  ///
  /// The native engine is built once per process and nothing can rebuild it. Two facts follow from how the media client is made:
  ///
  ///  * What an engine built with [UTDAudioProfile.media] fixes for good: the playout attributes (`USAGE_MEDIA`) and the software
  ///    voice processing; one built with [UTDAudioProfile.call] fixes the call versions of both.
  ///  * What is a plain runtime switch and does follow every session: the Android audio mode and stream (`MODE_NORMAL` +
  ///    music, or `MODE_IN_COMMUNICATION` + voice call, re-chosen on each track-state change from two flags) and the iOS audio
  ///    session recipe (a callback). [activate] flips exactly those.
  ///
  /// So an app that has rooms AND calls gets the right OS mode for each session (a call is `MODE_IN_COMMUNICATION`, a room is
  /// `MODE_NORMAL`) whatever the engine was built with. What it cannot get is the other profile's engine-level details: choose
  /// the engine for the product you care about most with [prepare] at start-up (rooms: `prepare(UTDAudioProfile.media)`).
  static UTDAudioProfile? get engineProfile => _engineProfile;
  static UTDAudioProfile? _engineProfile;

  /// Whether the engine was built with [profile]. False means the sessions of that profile run the right OS mode on an engine
  /// whose playout attributes and voice processing belong to the other profile.
  static bool engineMatches(UTDAudioProfile profile) => _engineProfile == profile;

  /// WebRTC field trials handed to the native engine when it is built (`Key/Value/`; only `UTD-` keys are passed). Applied ONCE, so
  /// set it before the first session or [prepare]; null sends nothing. The value is meant to come from the engine's per-project audio
  /// profile (the token) once that exists.
  static String? fieldTrials;

  /// The profile id of the device audio settings that reached the engine (see [applyDeviceProfile]), or null when none did. Put it in
  /// `profile_id` of the quality reports.
  static String? get appliedDeviceProfileId => _appliedProfileId;
  static String? _appliedProfileId;

  /// Applies the audio settings the engine chose for this device (`UTDTokenResponse.audioProfile`). Today it carries the AI noise
  /// suppression into the field trials (`UTD-AiNs`, model and floor). The engine is built ONCE, with the trials of that moment: this
  /// takes effect only if no engine has been built yet in this process (call it between the token and the first dial), and it
  /// answers whether it did. A value an app already set in [fieldTrials] for the same key wins.
  @visibleForTesting
  static void debugResetDeviceProfile() => _appliedProfileId = null;

  /// The valid kill switches of [raw]: see [UTDDeviceAudioProfile.sanitizeDisabledTrials] (the one filter; this is the same function).
  @visibleForTesting
  static List<String> sanitizeDisabledTrials(Object? raw) => UTDDeviceAudioProfile.sanitizeDisabledTrials(raw);

  /// [current] trials with every key of [disabled] forced to Disabled: an entry for the same key is removed, then the Disabled one is added.
  @visibleForTesting
  static String mergeDisabledTrials(String current, List<String> disabled) {
    var out = current;
    for (final d in disabled) {
      final name = d.substring(0, d.indexOf('/'));
      out = out.replaceAll(RegExp('${RegExp.escape(name)}/[^/]*/'), '');
      out = '$out$d';
    }
    return out;
  }

  // The server's kill switches of the LATEST token answer are kept on the device, so an engine that is built before any token (the first room of
  // a session that starts with the app, a kit that builds it at start-up) still gets them: the lock then starts the next time the app is opened.
  static const String _disabledTrialsPrefsKey = 'utd_disabled_trials';

  /// The kill switches of the latest token answer of THIS process, or null when no answer was seen yet (then the stored list is the source).
  static List<String>? _serverDisabled;

  /// True from the moment the engine's options are read: nothing put into [fieldTrials] after it can reach the engine.
  static bool _trialsFrozen = false;

  /// Test seam: forgets what this process knows about the server's kill switches.
  @visibleForTesting
  static void debugResetServerTrials() {
    _serverDisabled = null;
    _trialsFrozen = false;
  }

  static Future<List<String>> _storedDisabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return sanitizeDisabledTrials(prefs.getStringList(_disabledTrialsPrefsKey));
    } catch (_) {
      return const [];
    }
  }

  static void _storeDisabled(List<String> list) {
    unawaited(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        if (list.isEmpty) {
          await prefs.remove(_disabledTrialsPrefsKey);
        } else {
          await prefs.setStringList(_disabledTrialsPrefsKey, list);
        }
      } catch (_) {
        // the next answer stores it again
      }
    }());
  }

  /// Puts the kill switches of a token answer ([list], already sanitized) into the field trials if the engine's options are still open, and
  /// keeps them for the next engine build. An empty list clears what was kept. True when they went into [fieldTrials].
  static bool _noteServerDisabled(List<String> list) {
    _serverDisabled = list;
    _storeDisabled(list);
    // nothing put in after the engine began (its options are read, or it is being initialised) can reach it
    if (list.isEmpty || _trialsFrozen || _engineInit != null) return false;
    fieldTrials = mergeDisabledTrials(fieldTrials ?? '', list);
    return true;
  }

  /// Call right before the engine is built (it is built once): when no token answer of this process came first, the kill switches kept from the
  /// last answer go into [fieldTrials], then the options are frozen. A later answer changes nothing for this process.
  @visibleForTesting
  static Future<void> prepareFieldTrials() async {
    if (_serverDisabled == null) {
      final stored = await _storedDisabled();
      if (stored.isNotEmpty && !_trialsFrozen) fieldTrials = mergeDisabledTrials(fieldTrials ?? '', stored);
    }
    _trialsFrozen = true;
  }

  /// Puts the server's kill switches (`audio_profile.disabled_trials` of EVERY token answer: join, renew, redial) into the field trials before
  /// the audio engine is built (it is built once; later answers change nothing for this process but are kept for the next one). They beat any
  /// default or `Enabled` value of the same key, the noise suppression of the device profile included. [audioProfile] is the raw
  /// `audio_profile` map of the answer, or null when it has none (which clears the kept list).
  static bool applyServerDisabledTrials(Map<String, dynamic>? audioProfile) =>
      _noteServerDisabled(sanitizeDisabledTrials(audioProfile?['disabled_trials']));

  static bool applyDeviceProfile(UTDDeviceAudioProfile? profile, {bool explicitlyEmpty = false}) {
    // EVERY room answer counts for the kill switches, not only the first: an answer that comes after the engine was built (a second room, a redial) cannot change this process but is
    // kept for the next one. What was kept is cleared only when the answer SAYS there is nothing to lock (`audio_profile: {}`, or `disabled_trials: []`): an answer with no
    // `audio_profile` at all (an engine that does not send it, a failure that is passing) says nothing, and a kill switch must not disappear because of that.
    if (profile == null) {
      if (explicitlyEmpty) _noteServerDisabled(const []);
      return false;
    }
    final tooLate = _trialsFrozen || _engineInit != null; // the native options apply on the engine's one-time initialization
    // The server's kill switches (`UTD-<Name>/Disabled/`) come first and beat everything: an app value for the same key is replaced, and a
    // default or an `Enabled` value of the same key (the noise suppression of this very profile) is not added.
    if (profile.disabledTrials.isNotEmpty || profile.killSwitchesGiven) _noteServerDisabled(profile.disabledTrials);
    if (tooLate) return false;
    final trial = profile.fieldTrials;
    _appliedProfileId = profile.profileId;
    if (trial == null) return true;
    final current = fieldTrials ?? '';
    if (current.contains('UTD-AiNs/')) return true;
    fieldTrials = '$current$trial';
    return true;
  }

  /// Completes when the native engine has been built (or failed to), right away when nothing is being built.
  ///
  /// The engine is built after an asynchronous device lookup (which echo canceller this handset needs), and it must be the FIRST
  /// thing that touches WebRTC: a connect that starts before it finishes makes the plugin build the engine implicitly with no
  /// options, and the profile and the field trials are silently dropped for the whole process. [UTDRoom] waits on this before it
  /// dials; wait on it too before anything of yours touches WebRTC.
  static Future<void> get engineReady => _engineInit ?? Future<void>.value();

  /// Test seam: stands in for the engine build, so a test can hold the dial back.
  @visibleForTesting
  static set debugEngineInit(Future<void>? f) => _engineInit = f;

  static final List<_AudioLease> _leases = <_AudioLease>[];
  static UTDAudioProfile _idle = UTDAudioProfile.media;

  /// The profile the process runs on right now: that of the newest active session, else the one set by [prepare] (media by
  /// default). Two sessions at once (a room minimised while a call comes in) cannot have two OS audio modes: the newest wins,
  /// and [release] gives the process back to the one that is still live.
  static UTDAudioProfile get activeProfile => _leases.isNotEmpty ? _leases.last.profile : _idle;

  /// Builds the engine with [profile] if nothing has built it yet, and makes [profile] the process's idle profile (what runs
  /// when no session is active). An app that has rooms and calls calls `prepare(UTDAudioProfile.media)` before anything touches
  /// WebRTC, so the engine is the room's (the owner's rule: a room is never a phone call). A session that is active keeps its
  /// own profile: this never flips a live call to media.
  static void prepare(UTDAudioProfile profile) {
    _buildEngine(profile);
    if (_leases.isEmpty) {
      _idle = profile;
      _applyProfile(profile);
    }
    _installed = true;
  }

  /// Installs the media mode: [prepare] with [UTDAudioProfile.media]. Kept for the kit and for apps that called it.
  static void enableMediaMode() => prepare(UTDAudioProfile.media);

  /// A session starts: from now on the process runs on [profile] (the OS audio mode, the iOS recipe) until the returned lease is
  /// given back with [release]. Builds the engine too if this is the first session of the process.
  static Object activate(UTDAudioProfile profile) {
    _buildEngine(profile);
    final lease = _AudioLease(profile);
    _leases.add(lease);
    _applyProfile(profile);
    _installed = true;
    return lease;
  }

  /// The session that took [lease] ended: the process goes back to the profile of the session still live, else to the idle one.
  static void release(Object lease) {
    if (lease is! _AudioLease || !_leases.remove(lease)) return;
    final back = activeProfile;
    _applyProfile(back);
    _reapplyOnDevice(back);
  }

  /// The runtime part of a profile: three values the media client reads whenever a track state changes, and the iOS recipe.
  static void _applyProfile(UTDAudioProfile profile) {
    final media = profile == UTDAudioProfile.media;
    // ignore: invalid_use_of_internal_member
    Native.useMediaAudioProfile = media;
    // ignore: invalid_use_of_internal_member
    Native.mediaProfileWhilePublishing = media;
    onConfigureNativeAudio = media ? _mediaNativeAudioConfiguration : defaultNativeAudioConfigurationFunc;
  }

  /// Makes a profile that changed under a LIVE session take effect now (a track-state change would do it by itself, later).
  static void _reapplyOnDevice(UTDAudioProfile profile) {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    if (_leases.isEmpty) return;
    if (Platform.isAndroid) {
      rtc.Helper.setAndroidAudioConfiguration(androidAudioConfigurationFor(audioTrackState)).catchError((Object e) {
        utdAudioLog(() => '[UTDAudioMode] reapply failed: $e');
      });
    } else {
      reapplyNativeAudio();
    }
  }

  /// Builds the process-wide engine with [profile] unless something already did.
  static void _buildEngine(UTDAudioProfile profile) {
    _engineProfile ??= profile;
    // The profile is a MOBILE concern (Android audio mode / iOS audio session). On any other platform, including the plain
    // Dart test environment, the Hardware chain below would touch platform channels that do not exist.
    if (!Platform.isAndroid && !Platform.isIOS) return;
    if (_engineInit != null) return;
    final media = _engineProfile == UTDAudioProfile.media;
    // Must be the FIRST call that touches the WebRTC engine: the native options only apply on the engine's one-time
    // initialization.
    //
    _engineInit ??= Future<void>(() async {
      await prepareFieldTrials();
      _aecPath = 'software';
      return UtdmClient.initialize(
        mediaAudioProfile: media,
        // A room is never a phone call, not even for the person speaking: the microphone stays on the media profile (Android
        // `MODE_NORMAL`). Measured on two shipping room apps on 2026-11-16, both do exactly that.
        mediaProfileWhilePublishing: media,
        fieldTrials: fieldTrials,
      );
    }).catchError((Object e) {
      utdAudioLog(() => '[UTDAudioMode] engine initialize failed: $e');
    });

    // Prefer the loudspeaker (media apps default to speaker, not earpiece). Chained after the engine init so touching Hardware
    // cannot race the native initialization options. Guarded: never let a routing hiccup block a room connect.
    _engineInit!.then((_) {
      // The engine is up (or failed): find out whether the profile this whole class depends on actually reached it, and say
      // so where production can see it. Everything below is best-effort routing; this is the contract.
      _recordEngineAudioProfile();
      if (media) {
        Hardware.instance.setSpeakerphoneOn(true).catchError((Object e) {
          utdAudioLog(() => '[UTDAudioMode] setSpeakerphoneOn failed: $e');
        });
      }
    });
  }

  /// Test seam: sets the two facts the quality report reads, so a test can see them reach the wire.
  @visibleForTesting
  static void debugSet({String? aecPath, bool? engineAudioProfileIsMedia}) {
    _aecPath = aecPath;
    _engineAudioProfileIsMedia = engineAudioProfileIsMedia;
  }

  /// Which echo canceller this process runs: always `software` (UTD Stream's own, on every handset since the media client 2.12.0 line).
  /// Reported with every quality sample (`audio.aec_path`); null before the engine initialization resolves.
  static String? get aecPath => _aecPath;
  static String? _aecPath;

  /// Whether [enableMediaMode] has been applied in this isolate.
  static bool get isInstalled => _installed;

  /// Test seam: forget that the media mode was installed (the native engine init itself cannot be undone).
  @visibleForTesting
  static void debugReset() {
    _installed = false;
    _engineInit = null;
    _engineProfile = null;
    _leases.clear();
    _idle = UTDAudioProfile.media;
    _applyProfile(UTDAudioProfile.media);
  }

  /// Whether the native media engine actually came up on the media audio
  /// profile. `null` until [enableMediaMode]'s engine initialization resolves,
  /// and on desktop/web, where there is no profile to apply.
  ///
  /// The engine is built ONCE per process. If anything touched WebRTC before
  /// this kit — another room/call SDK, a video renderer, a device enumeration,
  /// a speakerphone toggle at app start — the profile requested here is
  /// silently dropped and NOTHING later repairs it: the room behaves as a
  /// phone call, listeners get earpiece routing, and other apps report the
  /// user as busy on a call. That failure used to be visible only in a debug
  /// console. Read this, or [onAudioProfileResolved], and report it.
  static bool? get engineAudioProfileIsMedia => _engineAudioProfileIsMedia;
  static bool? _engineAudioProfileIsMedia;

  /// Called once with the answer above as soon as the engine initialization
  /// resolves. Set it before the first room connect to forward the result to
  /// crash/analytics reporting — a `false` here explains an entire class of
  /// "audio is wrong on this device" reports that otherwise look random.
  static void Function(bool isMedia)? onAudioProfileResolved;

  static void _recordEngineAudioProfile() {
    if (_engineAudioProfileIsMedia != null) return;
    final isMedia = UtdmClient.engineHasMediaAudioProfile;
    _engineAudioProfileIsMedia = isMedia;
    if (!isMedia) {
      // Deliberately NOT utdLog: that is compiled out of release builds, and
      // this is the one condition a customer must be able to see in a
      // production log.
      developer.log(
        'media audio profile NOT applied — the WebRTC engine was already '
        'initialized before UTDAudioMode.enableMediaMode(). The session will '
        'behave as a phone call (earpiece routing, other apps blocked from '
        'the microphone) and no later call can repair it: whatever touches '
        'WebRTC first in this app must run AFTER the room kit.',
        name: 'UTDAudioMode',
        level: 1000, // SEVERE
      );
    }
    try {
      onAudioProfileResolved?.call(isMedia);
    } catch (e) {
      utdAudioLog(() => '[UTDAudioMode] onAudioProfileResolved threw: $e');
    }
  }

  /// Re-applies THIS class's recipe for whatever the audio session is doing
  /// right now (iOS only; a no-op elsewhere).
  ///
  /// The engine applies [onConfigureNativeAudio] on audio-track-state changes.
  /// Anything that needs the session re-asserted between those changes — a
  /// route change, an app-side "use the speaker" call — must come back through
  /// here. It must NOT reach for `Helper.setSpeakerphoneOn*`: those talk to the
  /// AVAudioSession directly with WebRTC's own call profile
  /// (`playAndRecord` + `voiceChat`) and silently replace everything this class
  /// sets up. That is what put listeners into a phone call: `playAndRecord`
  /// needs microphone permission, so a listener who never granted it got
  /// `setActive:YES` failing and heard NOTHING until they went on the mic — and
  /// `voiceChat` routes to the earpiece, which is the "call audio" users
  /// reported after coming back down.
  static Future<void> reapplyNativeAudio() async {
    if (!Platform.isIOS) return;
    try {
      // Hardware.setSpeakerphoneOn is the SDK's public route to the same
      // place: on iOS it resolves [onConfigureNativeAudio] for the current
      // track state — our recipe — and applies it. `forceSpeakerOutput` stays
      // false on purpose: it would add `defaultToSpeaker`, which AVAudioSession
      // only accepts on `playAndRecord`, so on a listener's `playback` session
      // setCategory would throw and leave the session unconfigured.
      await Hardware.instance.setSpeakerphoneOn(true);
    } catch (e) {
      utdAudioLog(() => '[UTDAudioMode] reapplyNativeAudio failed: $e');
    }
  }

  /// The session recipe [enableMediaMode] installs, readable without touching
  /// the platform channels — so the contract it encodes (a listener is never
  /// put on a recording session; an on-mic speaker never on the telephony
  /// mode) can be asserted directly.
  @visibleForTesting
  static Future<NativeAudioConfiguration> recipeFor(AudioTrackState state) =>
      _mediaNativeAudioConfiguration(state);

  /// Media-oriented replacement for Utdm's default iOS audio-session recipe.
  ///
  /// Mirrors the SDK's own signature so it slots into [onConfigureNativeAudio].
  static Future<NativeAudioConfiguration> _mediaNativeAudioConfiguration(
    AudioTrackState state,
  ) async {
    switch (state) {
      case AudioTrackState.none:
        // Nothing playing/recording — a pure ambient/playback session that
        // mixes with other apps and never claims the mic.
        return NativeAudioConfiguration(
          appleAudioCategory: AppleAudioCategory.playback,
          appleAudioCategoryOptions: {
            AppleAudioCategoryOption.mixWithOthers,
          },
          appleAudioMode: AppleAudioMode.moviePlayback,
        );
      case AudioTrackState.remoteOnly:
        // Listener: only hearing the room. Pure playback → media volume,
        // speaker/BT routing, no "in call" state, does not seize the mic.
        //
        // The options set is EMPTY and must stay explicit: AVAudioSession only
        // accepts allowBluetoothA2DP/allowAirPlay on `playAndRecord` — on
        // `playback` (iOS 26 enforces this) setCategory throws -50 and
        // discards the WHOLE configuration, leaving the session unconfigured
        // and inactive. That shipped in 3.0.2 and silenced every iOS 26
        // listener: telemetry showed audio arriving (~40kbps, zero loss)
        // with nothing playing. On playback, A2DP/AirPlay route implicitly —
        // requesting them is not just fatal, it is redundant. Empty (not
        // omitted) so WebRTC's own playAndRecord-only defaults cannot leak.
        return NativeAudioConfiguration(
          appleAudioCategory: AppleAudioCategory.playback,
          appleAudioCategoryOptions: <AppleAudioCategoryOption>{},
          appleAudioMode: AppleAudioMode.moviePlayback,
        );
      case AudioTrackState.localOnly:
      case AudioTrackState.localAndRemote:
        // On-seat speaker: the mic must record, so a record-capable category is
        // unavoidable — but use `videoChat` (speaker-routed) rather than
        // `voiceChat` (earpiece), which keeps the session out of the pure
        // telephony profile while still capturing audio.
        return NativeAudioConfiguration(
          appleAudioCategory: AppleAudioCategory.playAndRecord,
          appleAudioCategoryOptions: {
            AppleAudioCategoryOption.allowBluetooth,
            AppleAudioCategoryOption.allowBluetoothA2DP,
            AppleAudioCategoryOption.allowAirPlay,
            AppleAudioCategoryOption.defaultToSpeaker,
          },
          appleAudioMode: AppleAudioMode.videoChat,
        );
    }
  }


  /// Test seam: replaces [applyBluetoothRouting], to see WHEN the SDK re-applies the routing.
  @visibleForTesting
  static Future<bool> Function(UTDAudioProfile profile)? debugBluetoothRouting;

  /// The Android audio configuration of [profile]. The media profile is `MODE_NORMAL` with the music stream and the media
  /// usage, and it NEVER asks for `MODE_IN_COMMUNICATION`; `forceHandleAudioRouting` makes WebRTC select devices
  /// (Bluetooth included) even outside communication mode. Only [UTDAudioProfile.call] gets the communication mode.
  static rtc.AndroidAudioConfiguration androidConfigFor(UTDAudioProfile profile) {
    if (profile == UTDAudioProfile.call) {
      return rtc.AndroidAudioConfiguration(
        manageAudioFocus: true,
        androidAudioMode: rtc.AndroidAudioMode.inCommunication,
        androidAudioFocusMode: rtc.AndroidAudioFocusMode.gain,
        androidAudioStreamType: rtc.AndroidAudioStreamType.voiceCall,
        androidAudioAttributesUsageType: rtc.AndroidAudioAttributesUsageType.voiceCommunication,
        androidAudioAttributesContentType: rtc.AndroidAudioAttributesContentType.speech,
        forceHandleAudioRouting: true,
      );
    }
    return rtc.AndroidAudioConfiguration(
      manageAudioFocus: true,
      androidAudioMode: rtc.AndroidAudioMode.normal,
      androidAudioFocusMode: rtc.AndroidAudioFocusMode.gain,
      androidAudioStreamType: rtc.AndroidAudioStreamType.music,
      androidAudioAttributesUsageType: rtc.AndroidAudioAttributesUsageType.media,
      androidAudioAttributesContentType: rtc.AndroidAudioAttributesContentType.unknown,
      forceHandleAudioRouting: true, // route devices even in media mode
    );
  }

  /// The ONE place allowed to call flutter_webrtc's speakerphone helper for Bluetooth preference.
  ///
  /// On iOS that helper talks to the AVAudioSession directly and sets WebRTC's call profile (`playAndRecord` + `voiceChat`),
  /// which throws away the media session [enableMediaMode] installs: a listener sat on a `playAndRecord` session they had no
  /// microphone permission for, so it never activated and they heard NOTHING, and coming off the mic left the room on
  /// `voiceChat`, playing out of the earpiece at call volume. So on iOS this re-applies OUR recipe. On Android it is still
  /// the right call: under MODE_NORMAL WebRTC turns its own routing off and this is what re-enables device selection.
  static Future<void> preferBluetoothRouting([UTDAudioProfile profile = UTDAudioProfile.media]) async {
    if (profile == UTDAudioProfile.call || Platform.isAndroid) {
      await rtc.Helper.setSpeakerphoneOnButPreferBluetooth();
      return;
    }
    await reapplyNativeAudio();
  }

  /// THE Bluetooth fix in the media profile: re-applies the audio configuration with `forceHandleAudioRouting: true` so
  /// device selection (Bluetooth) takes effect for playback AND mic capture WITHOUT re-arming the call profile. Run it AFTER
  /// the room connected and AFTER the local mic track was published (that is when the engine re-applies its own config),
  /// and again on a device change or a reconnect. Returns false when the platform refused (routing is best-effort).
  static Future<bool> applyBluetoothRouting(UTDAudioProfile profile) async {
    final probe = debugBluetoothRouting;
    if (probe != null) return probe(profile);
    if (!Platform.isAndroid) {
      // iOS: re-assert OUR media recipe. Bluetooth needs nothing extra per state: a listener's `playback` session routes A2DP
      // implicitly (and must not request it: the option is playAndRecord-only and voids the whole setCategory), while the
      // publishing recipe carries HFP + defaultToSpeaker.
      await preferBluetoothRouting(profile);
      return true;
    }
    try {
      await rtc.Helper.setAndroidAudioConfiguration(androidConfigFor(profile));
      await preferBluetoothRouting(profile);
      return true;
    } catch (e) {
      utdAudioLog(() => '[UTDAudioMode] applyBluetoothRouting failed: $e');
      return false;
    }
  }
}

class _AudioLease {
  _AudioLease(this.profile);
  final UTDAudioProfile profile;
}
