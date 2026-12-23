import '../models/parsing.dart';

/// The audio settings the engine says fit THIS device, from the `audio_profile` of the token answer (`POST /api/v1/token`).
///
/// The engine keeps a table of what is known to work per handset; the answer is the row that matched, the settings to use, and the
/// settings of the rungs after it ([fallbacks]) for a device that cannot apply the first. Everything is read tolerantly: a value the
/// SDK does not know (a newer engine) is kept as text and treated as "not supported", never as an error.
class UTDDeviceAudioProfile {
  const UTDDeviceAudioProfile({
    required this.profileId,
    this.source = 'default',
    this.rung = 0,
    this.settings = const UTDDeviceAudioSettings(),
    this.fallbacks = const [],
    this.disabledTrials = const [],
    this.killSwitchesGiven = false,
  });

  /// Names the row, the rung and the version of the row (`dp<row>r<rung>v<version>`), or `default` when no row matched. Put it in
  /// `profile_id` of the quality reports so reports measured under different settings never share a cohort.
  final String profileId;

  /// `table` (a row matched) or `default`.
  final String source;

  /// Which setting of the row is current: 0 is the row's own, n is its nth fallback.
  final int rung;

  /// What to use.
  final UTDDeviceAudioSettings settings;

  /// The complete settings of the rungs after the current one, in order.
  final List<UTDDeviceAudioSettings> fallbacks;

  /// The server's kill switches (`audio_profile.disabled_trials`): each one is exactly `UTD-<Name>/Disabled/`. They switch a feature of the audio
  /// library off for every device of the project (`UTD-AiRes`, `UTD-AiNs`, `UTD-MuteKeepsMic`, `UTD-MusicPlayer`, `UTD-RouteRealign`), they
  /// beat any default or `Enabled` value, and they reach the engine only if it has not been built yet (see `UTDAudioMode.applyDeviceProfile`).
  /// Anything else in the list is dropped here.
  final List<String> disabledTrials;

  /// Whether the answer carried a `disabled_trials` list at all (an empty one is the server saying "nothing is locked"; no list says nothing).
  final bool killSwitchesGiven;

  static final RegExp _disabledTrial = RegExp(r'^UTD-[A-Za-z0-9]{1,40}/Disabled/$');

  /// The valid kill switches of [raw] (a list of strings, each exactly `UTD-<Name>/Disabled/`), without repeats, at most 16 (the engine sends at most 16 in total). A value that is
  /// not a list, or an element that is not a string of that exact shape, is dropped: the server never gets to put another trial, an
  /// `Enabled` value or a different key into the engine through this field.
  static List<String> sanitizeDisabledTrials(Object? raw) {
    if (raw is! List) return const [];
    final out = <String>[];
    for (final e in raw) {
      if (e is String && _disabledTrial.hasMatch(e) && !out.contains(e)) out.add(e);
      if (out.length >= 16) break;
    }
    return List<String>.unmodifiable(out);
  }

  /// The profile of the answer, or null when [json] has none (an engine that predates it, or a project that opted out).
  static UTDDeviceAudioProfile? tryParse(Object? json) {
    if (json is! Map) return null;
    try {
      final j = json.cast<String, dynamic>();
      final disabled = sanitizeDisabledTrials(j['disabled_trials']);
      final id = stringOrNull(j['profile_id']) ?? (disabled.isNotEmpty ? 'default' : null);
      if (id == null) return null;
      final fb = j['fallbacks'];
      return UTDDeviceAudioProfile(
        profileId: id,
        source: stringOrNull(j['source']) ?? 'default',
        rung: intFromJson(j['rung']) ?? 0,
        settings: UTDDeviceAudioSettings.fromJson(j['settings']),
        fallbacks: fb is List ? [for (final f in fb) UTDDeviceAudioSettings.fromJson(f)] : const [],
        disabledTrials: disabled,
        killSwitchesGiven: j['disabled_trials'] is List,
      );
    } catch (_) {
      return null;
    }
  }

  /// The WebRTC field trials (`Key/Value/`) that carry the noise-suppression choice into the native engine, or null when the
  /// settings ask for nothing this build supports. This build supports `rnnoise` only (and `webrtc`, the library's own, which
  /// needs no trial): a row that names `df3` or `gtcrn` is read as "not supported here" and the first rung after it that this build
  /// supports is used instead.
  String? get fieldTrials {
    for (final s in [settings, ...fallbacks]) {
      final model = s.nsModel;
      if (model == null || model == 'webrtc') return null;
      if (model == 'rnnoise') return s.aiNsFieldTrial;
      // df3, gtcrn, anything newer: not in this build, try the next rung
    }
    return null;
  }
}

/// One rung of settings. Every field is nullable: absent means "the library's own value".
class UTDDeviceAudioSettings {
  const UTDDeviceAudioSettings({
    this.capturePreset,
    this.admType,
    this.aecProfileId,
    this.nsModel,
    this.nsStrengthDb,
  });

  /// `VOICE_COMMUNICATION`, `MIC`, `UNPROCESSED`, `VOICE_PERFORMANCE`, or a newer value kept as text.
  final String? capturePreset;

  /// The audio device module: `java`, `java_timestamps`, `aaudio`, `oboe`, `opensles`, or a newer value.
  final String? admType;

  /// A token naming an echo-canceller profile of the kit (`default` = the library's).
  final String? aecProfileId;

  /// `rnnoise`, `df3`, `gtcrn`, `webrtc`, or a newer value.
  final String? nsModel;

  /// The attenuation limit of the noise suppression in dB (0-100, 0 = none), when the row sets one.
  final int? nsStrengthDb;

  /// The default attenuation floor of `rnnoise`, used when the row sets none.
  static const int defaultNsFloorDb = 20;

  /// `UTD-AiNs/Enabled,model:rnnoise,floor:N/` for a `rnnoise` rung, or null for any other model.
  String? get aiNsFieldTrial {
    if (nsModel != 'rnnoise') return null;
    final floor = (nsStrengthDb ?? defaultNsFloorDb).clamp(0, 100);
    return 'UTD-AiNs/Enabled,model:rnnoise,floor:$floor/';
  }

  factory UTDDeviceAudioSettings.fromJson(Object? json) {
    if (json is! Map) return const UTDDeviceAudioSettings();
    final j = json.cast<String, dynamic>();
    final ns = j['ns'];
    final nsMap = ns is Map ? ns.cast<String, dynamic>() : const <String, dynamic>{};
    return UTDDeviceAudioSettings(
      capturePreset: stringOrNull(j['capture_preset']),
      admType: stringOrNull(j['adm_type']),
      aecProfileId: stringOrNull(j['aec_profile_id']),
      nsModel: stringOrNull(nsMap['model'] ?? j['ns_model']),
      nsStrengthDb: intFromJson(nsMap['strength_db'] ?? j['ns_strength_db']),
    );
  }
}
