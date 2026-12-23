import '../api/utd_api_client.dart';

/// One video snapshot of a quality report: what this device is SENDING if it publishes ([direction] `send`), or what it is RECEIVING if it does not (`receive`). The two answer different
/// complaints (a host whose encoder chokes, a viewer whose picture stopped) and must never be one cohort. Every figure is nullable: null is "not measured", never a fabricated zero.
class UTDQualityVideoSample {
  const UTDQualityVideoSample({
    this.direction,
    this.bitrate,
    this.fps,
    this.packetLoss,
    this.frozenFrames,
    this.width,
    this.height,
    this.qualityLimit,
    this.sourceFps,
    this.freezeCount,
    this.totalFreezeMs,
  });

  /// `send` or `receive`.
  final String? direction;

  /// Bits per second over the window.
  final int? bitrate;

  /// Frames per second SENT (publisher) or shown (viewer).
  final double? fps;

  /// A fraction, 0..1.
  final double? packetLoss;

  /// Frames dropped by the decoder since the last report (viewer).
  final int? frozenFrames;
  final int? width;
  final int? height;

  /// The encoder's own reason for limiting the picture (`none`, `bandwidth`, `cpu`, `other`); publisher only.
  final String? qualityLimit;

  /// What the CAMERA produces, against [fps] (what is sent): source 30 and sent 3 is a bottleneck, source 3 is a dead capture. Needs a media client that reports it.
  final double? sourceFps;

  /// Freezes since the last report and their total length (viewer). Need a media client that reports them.
  final int? freezeCount;
  final int? totalFreezeMs;

  /// The `video` object of the report; null when nothing was measured (no `video` key at all).
  Map<String, Object?>? toWire() {
    if (bitrate == null && fps == null && frozenFrames == null && width == null && sourceFps == null && freezeCount == null) return null;
    return {
      'bitrate': bitrate,
      'fps': fps,
      'packet_loss': packetLoss,
      'frozen_frames': frozenFrames,
      'width': width,
      'height': height,
      'quality_limit': qualityLimit,
      if (sourceFps != null) 'source_fps': sourceFps,
      if (freezeCount != null) 'freeze_count': freezeCount,
      if (totalFreezeMs != null) 'total_freeze_ms': totalFreezeMs,
      if (direction != null) 'direction': direction,
    };
  }
}

/// REST API client for the UTD Stream Engine quality-report endpoint.
///
/// `POST /api/v1/quality` — one report per identity per 10 seconds (the
/// server returns `429` above that). Authenticated by the per-user bearer
/// plus `X-App-Id`, already attached by [UTDApiClient].
///
/// Sent as BACKGROUND: an expired token is not renewed on its behalf. A report
/// is worthless the moment it fails, and on a 15-second timer it was doing real
/// harm — 17,506 of production's 17,553 expiry refusals in three days came from
/// this one endpoint, each of them resetting the token refresher's backoff.
class UTDQualityApi {
  final Future<void> Function(String path, Map<String, dynamic> body) _send;

  UTDQualityApi(UTDApiClient client)
      : _send = ((path, body) => client.postWith(path, body, background: true));

  /// For a host that owns its own HTTP stack (the UIKit): [send] must post `body` to [path] as a
  /// BACKGROUND request (never renew a token for it, see above) and throw on failure.
  UTDQualityApi.withSender(Future<void> Function(String path, Map<String, dynamic> body) send) : _send = send;

  /// Sends one quality snapshot for [identity] in [roomName].
  ///
  /// [audioPacketLoss] is a fraction (0..1), [audioJitterMs]/[latencyMs] are
  /// milliseconds, [audioBitrate] is bits per second. Null fields are simply
  /// not stored. Lets errors propagate — the caller (the kit's periodic
  /// reporter) swallows them; a lost report is worthless to retry.
  /// [audioProfileIsMedia], [audioErlDb] and [audioErleDb] answer "is echo
  /// cancellation running on this handset, and how well" — see
  /// [UTDQualityReporter]. All three are optional; a null is stored as "not
  /// measured" and is never confused with a measured zero.
  Future<void> report({
    required String roomName,
    required String identity,
    int? audioBitrate,
    double? audioPacketLoss,
    double? audioJitterMs,
    double? latencyMs,
    bool? audioProfileIsMedia,
    double? audioErlDb,
    double? audioErleDb,
    double? audioLevel,
    double? audioMicRms,
    String? audioRoute,
    String? deviceModel,
    String? osName,
    String? osVersion,
    String? aecPath,
    Map<String, Object?>? extraAudio,
    Map<String, Object?>? extraTop,
  }) async {
    final body = <String, dynamic>{
      'room_name': roomName,
      'identity': identity,
      // Which handset produced the numbers below. Null-safe on the engine: a
      // report without them is stored exactly as before.
      'device_model': deviceModel,
      'os_name': osName,
      'os_version': osVersion,
      'audio': {
        'bitrate': audioBitrate,
        'packet_loss': audioPacketLoss,
        'jitter_ms': audioJitterMs,
        'profile_is_media': audioProfileIsMedia,
        // 'software' (ours) | 'platform' (the device's). It sits with the echo
        // figures because it is what makes them readable: no figures on the
        // platform path is expected, and on ours it means nothing is running.
        'aec_path': aecPath,
        'erl_db': audioErlDb,
        'erle_db': audioErleDb,
        'level': audioLevel,
        // Mean microphone amplitude over the whole window, silences included —
        // the only echo/noise evidence that survives when the handset is on the
        // platform's voice processing and the canceller reports nothing.
        'mic_rms': audioMicRms,
        'route': audioRoute,
      },
      'latency_ms': latencyMs,
    };
    // Telemetry v2 keys (none today). They are added AFTER the existing keys and never
    // replace one, so a report without them is byte-identical to the one before.
    if (extraAudio != null) {
      final audio = body['audio'] as Map<String, dynamic>;
      extraAudio.forEach((k, v) => audio.putIfAbsent(k, () => v));
    }
    if (extraTop != null) {
      extraTop.forEach((k, v) => body.putIfAbsent(k, () => v));
    }
    await _send('/api/v1/quality', body);
  }
}
