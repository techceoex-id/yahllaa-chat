/// Audio quality stats for a [UTDQualityReport].
class UTDAudioStats {
  const UTDAudioStats({this.bitrate, this.packetLoss, this.jitterMs});

  /// Audio bitrate (bps).
  final int? bitrate;

  /// Packet loss (engine column `audio_packet_loss`).
  final num? packetLoss;

  /// Jitter in milliseconds.
  final num? jitterMs;

  Map<String, dynamic> toJson() => {
    if (bitrate != null) 'bitrate': bitrate,
    if (packetLoss != null) 'packet_loss': packetLoss,
    if (jitterMs != null) 'jitter_ms': jitterMs,
  };
}

/// Video quality stats for a [UTDQualityReport].
class UTDVideoStats {
  const UTDVideoStats({this.bitrate, this.fps, this.packetLoss, this.frozenFrames});

  /// Video bitrate (bps).
  final int? bitrate;

  /// Frames per second.
  final num? fps;

  /// Packet loss.
  final num? packetLoss;

  /// Count of frozen frames in the window.
  final int? frozenFrames;

  Map<String, dynamic> toJson() => {
    if (bitrate != null) 'bitrate': bitrate,
    if (fps != null) 'fps': fps,
    if (packetLoss != null) 'packet_loss': packetLoss,
    if (frozenFrames != null) 'frozen_frames': frozenFrames,
  };
}

/// A periodic connection-quality report posted to the engine (for the
/// dashboard). The engine rate-limits these to one per 10s per identity, so a
/// reporter should not exceed that cadence.
///
/// The SDK is headless and does not impose a stats-collection mechanism: build
/// this from the media engine's per-track stats (or your own measurements) and send it
/// via `session.reportQuality`.
class UTDQualityReport {
  const UTDQualityReport({this.audio, this.video, this.latencyMs});

  /// Audio stats, if any.
  final UTDAudioStats? audio;

  /// Video stats, if any.
  final UTDVideoStats? video;

  /// Round-trip latency in milliseconds, if measured.
  final int? latencyMs;

  Map<String, dynamic> toJson() => {
    if (audio != null) 'audio': audio!.toJson(),
    if (video != null) 'video': video!.toJson(),
    if (latencyMs != null) 'latency_ms': latencyMs,
  };
}
