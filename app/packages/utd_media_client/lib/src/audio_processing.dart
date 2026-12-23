import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Controls of the audio library's AI noise suppression (Android). They exist only in a build of the UTD audio library that carries the
/// noise-suppression stage; on any other build, and on every other platform, each call answers "not available" and changes nothing.
class UtdmAudioProcessing {
  UtdmAudioProcessing._();

  /// Test seam.
  @visibleForTesting
  static MethodChannel channel = const MethodChannel('utd_media_client/audio_processing');

  /// Test seam: pretend to be on Android.
  @visibleForTesting
  static bool? debugIsAndroid;

  static bool get _android => debugIsAndroid ?? (!kIsWeb && Platform.isAndroid);

  /// Tells the noise suppression whether a SINGING / MUSIC seat is speaking. In music mode it leaves the voice alone (the
  /// speech-oriented model would clip a song); without this call a singer is processed as speech. True when the audio library took it,
  /// false when it has no such control (an older build, another platform).
  static Future<bool> setMusicMode(bool on) async {
    if (!_android) return false;
    try {
      return await channel.invokeMethod<bool>('setMusicMode', {'on': on}) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// The state of the AI noise suppression as the audio library numbers it (a small integer: 0 off, then the reasons it runs or does not),
  /// or null when the library has none. Meant for the quality report (`ai_ns_state`).
  static Future<int?> aiNsState() => _int('aiNsState');

  /// Microseconds the noise suppression takes per 10 ms of audio, or null when not available. Meant for the quality report
  /// (`ns_cpu_us_per_10ms`).
  static Future<int?> aiNsCpuUs() => _int('aiNsCpuUs');

  /// Which noise-suppression model the audio library is running, as it numbers them, or null when the library has none (an older
  /// build). Meant for the quality report.
  static Future<int?> aiNsModel() => _int('aiNsModel');

  /// Microseconds per 10 ms of audio that the layer after the echo canceller takes (the residual-echo layer), or null when the audio
  /// library has none. Meant for the quality report.
  static Future<int?> aiResCpuUs() => _int('aiResCpuUs');

  /// The state of the AI residual-echo layer (AiRes), as the audio library numbers it: 0 not running (the flag is off, the server switched it off
  /// with `UTD-AiRes/Disabled/`, the device is not 64-bit ARM, or the noise suppression is off), 1 running, 2 closed by the CPU guard until the
  /// process ends, 3 paused because the music player runs. Null when the library has none. It can change in the middle of a call (2 or 3), so read
  /// it for every quality report.
  static Future<int?> aiResState() => _int('aiResState');

  /// The processor time of the AiRes layer per 10 ms of audio, in microseconds, at the clock the cores ACTUALLY ran at. Null when the library has none,
  /// when AiRes is not running or has not run for 5 seconds yet (the library answers -1).
  static Future<int?> aiResCpuRawUs() => _int('aiResCpuRawUs', negativeIsNull: true);

  /// The mean clock of the cores AiRes ran on, as a percentage of their maximum. Null like [aiResCpuRawUs].
  static Future<int?> aiResClockPercent() => _int('aiResClockPercent', negativeIsNull: true);

  /// The raw processor time of the noise-suppression thread per 10 ms of audio, in microseconds, at the clock the cores ACTUALLY ran
  /// at (so it is larger than [aiNsCpuUs] on a phone whose small cores slow down in a call). Null when the library has none or cannot
  /// measure it (the library answers -1). Meant for the quality report.
  static Future<int?> aiNsCpuRawUs() => _int('aiNsCpuRawUs', negativeIsNull: true);

  /// The mean clock of the cores the noise suppression ran on, as a percentage of their maximum clock. Null when the library has none or
  /// `cpufreq` cannot be read (the library answers -1). With [aiNsCpuRawUs] it tells a slow clock from a slow model.
  static Future<int?> aiNsClockPercent() => _int('aiNsClockPercent', negativeIsNull: true);

  /// Hands the audio library the two engine settings the official `flutter_webrtc` ignores, BEFORE the native engine is built (it is built
  /// once per process, so a later call changes nothing): [softwareVoiceProcessing] (the handset's hardware echo canceller and noise
  /// suppressor off, so the software ones run) and [fieldTrials] (`Key/Value/` pairs; the library keeps only the `UTD-` ones). A null
  /// argument is not sent. The answer says, per setting, whether the audio library has it and took it; `{}` on another platform or an
  /// older library (then a fork of the plugin, if the app uses one, still reads the same keys from the options of
  /// `UtdmClient.initialize`).
  static Future<Map<String, bool>> configureEngine({bool? softwareVoiceProcessing, String? fieldTrials}) async {
    if (!_android) return const {};
    try {
      final args = <String, Object?>{
        if (softwareVoiceProcessing != null) 'softwareVoiceProcessing': softwareVoiceProcessing,
        if (fieldTrials != null) 'fieldTrials': fieldTrials,
      };
      if (args.isEmpty) return const {};
      final v = await channel.invokeMethod<Map<Object?, Object?>>('configureEngine', args);
      return {for (final e in (v ?? const {}).entries) e.key.toString(): e.value == true};
    } on PlatformException {
      return const {};
    } on MissingPluginException {
      return const {};
    }
  }

  /// The engine settings as the audio library holds them now (`softwareVoiceProcessing`, `fieldTrials`), each null when the library has
  /// none. Meant for diagnostics and tests of the apps.
  static Future<Map<String, Object?>> engineConfig() async {
    if (!_android) return const {};
    try {
      final v = await channel.invokeMethod<Map<Object?, Object?>>('engineConfig');
      return {for (final e in (v ?? const {}).entries) e.key.toString(): e.value};
    } on PlatformException {
      return const {};
    } on MissingPluginException {
      return const {};
    }
  }

  static Future<int?> _int(String method, {bool negativeIsNull = false}) async {
    if (!_android) return null;
    try {
      final v = await channel.invokeMethod<Object?>(method);
      if (v is! num) return null;
      return negativeIsNull && v < 0 ? null : v.toInt();
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
