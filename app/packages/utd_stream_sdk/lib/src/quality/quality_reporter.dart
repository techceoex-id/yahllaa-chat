import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:utd_media_client/utd_media_client.dart';

import 'quality_api.dart';

void _log(String Function() message) {
  if (kDebugMode) debugPrint(message());
}

/// What the reporter cannot find out by itself: facts that belong to the app or
/// to the audio layer above the SDK. Every field is optional; a missing one is
/// sent as null ("not measured"), exactly as before.
///
/// [extraAudio] and [extraTop] are the place telemetry v2 will use: they are
/// merged into the report AFTER the existing keys and never replace one, and
/// they are empty today, so the wire is unchanged.
class UTDQualityEnvironment {
  const UTDQualityEnvironment({
    this.deviceModel,
    this.osName,
    this.osVersion,
    this.aecPath,
    this.audioProfileIsMedia,
    this.audioRoute,
    this.extraAudio,
    this.extraTop,
    this.prepare,
  });

  /// The handset model ("SM-A155F"), resolved by the caller (cached).
  final String? Function()? deviceModel;
  final String? Function()? osName;
  final String? Function()? osVersion;

  /// `software` (our echo canceller) or `platform` (the device's). Known by the
  /// audio layer, not by the SDK.
  final String? Function()? aecPath;

  /// Whether the media audio profile reached the native engine.
  final bool? Function()? audioProfileIsMedia;

  /// The audio route category (`bluetooth`, `speaker`, ...). When null the
  /// reporter reads it from the media engine's selected output.
  final String? Function()? audioRoute;

  /// Extra keys for the report's `audio` object (telemetry v2).
  final Map<String, Object?> Function()? extraAudio;

  /// Extra top-level keys of the report (telemetry v2).
  final Map<String, Object?> Function()? extraTop;

  /// Awaited before each sample, so a value that is read from the platform (asynchronous) is fresh when the synchronous functions above
  /// read it. A failure here costs nothing: the sample goes on without it.
  final Future<void> Function()? prepare;
}

/// Periodic WebRTC audio-quality telemetry: samples `getStats()` on the local
/// and remote audio tracks every [interval] and posts one snapshot to the
/// engine's `POST /api/v1/quality`. This is the ONLY source the engine has for
/// packet loss / jitter / RTT — the server side sees signaling, not media, so
/// without these reports its quality dashboard stays empty.
///
/// While the local user publishes, the report reflects the UPLINK (sender
/// stats: remote-perceived jitter/loss) — that is what everyone else hears.
/// Listeners report their aggregated DOWNLINK (receiver stats across all remote
/// audio tracks). Loss is a fraction (0..1) over the sample window, matching
/// the engine's SLA/MOS math.
///
/// EVERY report carries `latency_ms`, uplink and downlink alike. Latency used
/// to come from sender stats only, so a listener — most of the room — reported
/// none: 3,711 reports a day on one project with the field empty, which is the
/// first number anyone asks for when a room feels slow. RTT is now read from
/// the transport's selected ICE candidate pair, which exists whether or not the
/// user publishes; the sender's own RTT stays as the fallback.
///
/// Entirely best-effort: sampling and posting never throw, a failed POST is
/// dropped (a stale quality sample is worthless to retry), and the interval
/// stays above the server's 1-per-10s rate limit.
///
/// And best-effort must mean QUIET when it is not working. A report that keeps
/// failing keeps failing for a reason that another attempt 15 seconds later
/// will not change — a dead user token, most often, which no amount of
/// telemetry repairs. Production, three days: 17,506 expiry refusals on this
/// one endpoint, 2,879 of them from a single identity over 44 hours. That is
/// this timer, at full cadence, against a session that had already ended:
/// the user's battery and data spent on reports nobody could store, and — worse
/// — every one of those refusals kicking the token refresher's backoff back to
/// zero, so the renewal that might have fixed it never got to run.
///
/// So consecutive failures double the wait, up to [maxBackoff]. One success
/// clears it. Telemetry is never the loudest client in the room.
class UTDQualityReporter {
  UTDQualityReporter({
    required UTDQualityApi api,
    required String roomName,
    required String identity,
    required LocalParticipant? Function() localParticipant,
    required List<RemoteParticipant> Function() remoteParticipants,
    required bool Function() isConnected,
    Future<double?> Function()? transportRttMs,
    UTDQualityEnvironment environment = const UTDQualityEnvironment(),
    this.interval = const Duration(seconds: 15),
    this.maxBackoff = const Duration(minutes: 5),
  })  : _api = api,
        _environment = environment,
        _transportRttMs = transportRttMs,
        _roomName = roomName,
        _identity = identity,
        _localParticipant = localParticipant,
        _remoteParticipants = remoteParticipants,
        _isConnected = isConnected;

  final UTDQualityApi _api;

  final UTDQualityEnvironment _environment;
  final String _roomName;
  final String _identity;
  final LocalParticipant? Function() _localParticipant;
  final List<RemoteParticipant> Function() _remoteParticipants;
  final bool Function() _isConnected;

  /// Reads RTT from the live session's transport. Null when the caller did not
  /// wire one (the reporter then falls back to sender RTT, as before).
  final Future<double?> Function()? _transportRttMs;

  final Duration interval;

  /// Ceiling on the wait after repeated failures. Five minutes is far enough
  /// out that a dead session costs ~12 refusals an hour instead of 240, and
  /// near enough that a room which recovers is sampled again within one song.
  final Duration maxBackoff;

  Timer? _timer;
  bool _sampling = false;

  /// Consecutive failed reports. Exposed for tests and for an integrator that
  /// wants to show "quality unavailable".
  int get consecutiveFailures => _consecutiveFailures;
  int _consecutiveFailures = 0;

  /// Wall-clock ms before which ticks are skipped. 0 = report normally.
  int _resumeAtMs = 0;

  /// Whether reporting is currently standing down after repeated failures.
  bool get isBackingOff => nextAttemptIn > Duration.zero;

  /// How long until reporting resumes; zero while reporting normally. Exposed
  /// so an integrator can show "quality unavailable, retrying in Ns" — and so
  /// the widening gap is assertable without sleeping through it.
  Duration get nextAttemptIn {
    final ms = _resumeAtMs - DateTime.now().millisecondsSinceEpoch;
    return ms <= 0 ? Duration.zero : Duration(milliseconds: ms);
  }

  /// Ends a stand-down immediately, without clearing the failure count.
  /// Visible so a test can step through the widening gaps without sleeping
  /// through them — sleeping on real milliseconds is how a timing test starts
  /// failing on a loaded machine.
  @visibleForTesting
  void clearBackoff() => _resumeAtMs = 0;

  /// Cumulative counters from the previous tick, keyed by stream id, used to
  /// turn WebRTC's monotonic totals into per-window deltas.
  final Map<String, _PrevCounters> _prev = {};

  void start() {
    _timer ??= Timer.periodic(interval, (_) => runTick());
  }

  /// Whether the periodic timer is armed. False before [start], after [stop].
  bool get isRunning => _timer != null;

  /// How many streams currently have a baseline (the previous tick's counters).
  /// Zero right after [rebaseline] or [stop]. For tests and diagnostics.
  @visibleForTesting
  int get debugBaselineCount => _prev.length;

  /// Puts one fake stream baseline in place. For tests of [rebaseline] / [stop].
  @visibleForTesting
  void debugSeedBaseline() => _prev['tx:test'] = _PrevCounters(packets: 0, lost: 0, bytes: 0, atMs: 0);

  /// Forget the counters of the previous RTC session. Call after a reconnect: the
  /// new session has new streams, so the next report is a baseline again.
  void rebaseline() {
    _prev.clear();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _prev.clear();
    _consecutiveFailures = 0;
    _resumeAtMs = 0;
  }

  /// One timer tick: sample, post, and keep the failure state. Visible so a
  /// test can drive the cadence without a timer, an SFU or a network — the
  /// same seam [reportSample] already opens one step down.
  @visibleForTesting
  Future<void> runTick() async {
    if (_sampling || !_isConnected()) return;
    if (isBackingOff) return;
    _sampling = true;
    try {
      await sampleAndReport();
      // Any success means the far end is answering again; report at full
      // cadence from here.
      _consecutiveFailures = 0;
      _resumeAtMs = 0;
    } catch (e) {
      _backOff(e);
    } finally {
      _sampling = false;
    }
  }

  /// Widens the gap after a failed report: interval x 2^n, capped at
  /// [maxBackoff]. The counter is what makes this a backoff and not a retry —
  /// it survives across ticks and is cleared only by a report that lands.
  void _backOff(Object error) {
    _consecutiveFailures++;
    final shift = _consecutiveFailures.clamp(1, 20);
    final ms = interval.inMilliseconds * (1 << shift);
    final wait = ms >= maxBackoff.inMilliseconds || ms <= 0
        ? maxBackoff.inMilliseconds
        : ms;
    _resumeAtMs = DateTime.now().millisecondsSinceEpoch + wait;
    _log(() => '[UTDQualityReporter] report failed (non-fatal, '
        '$_consecutiveFailures in a row; next in ${wait ~/ 1000}s): $error');
  }

  /// Reads the WebRTC stats and posts one snapshot. Visible (and overridable)
  /// so a test can make a tick succeed or fail on demand; nothing in the kit
  /// calls it but [runTick].
  @visibleForTesting
  Future<void> sampleAndReport() async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    // Video first: its baselines are kept on every tick, whichever audio branch ends the tick.
    UTDQualityVideoSample? video;
    try {
      video = await sampleVideo(nowMs);
    } catch (e) {
      _log(() => '[UTDQualityReporter] video sample failed (non-fatal): $e');
    }

    // --- Uplink: local mic sender stats (remote-perceived quality + RTT). ---
    // The stats result types are deliberately never named: utd_media_client
    // does not export them from its barrel, so they are used via inference.
    LocalAudioTrack? localTrack;
    final local = _localParticipant();
    if (local != null) {
      for (final pub in local.audioTrackPublications) {
        final track = pub.track;
        if (track is LocalAudioTrack && !pub.muted) {
          localTrack = track;
          break;
        }
      }
    }
    final sender = localTrack == null
        ? null
        : await localTrack.getSenderStats().catchError((Object _) => null);

    if (sender != null) {
      final key = 'tx:${sender.streamId}';
      final prev = _prev[key];
      // The echo canceller's own numbers, available only while publishing —
      // they describe the local microphone, so only an on-mic user has them.
      final source = sender.audioSourceStats;
      _prev[key] = _PrevCounters(
        packets: sender.packetsSent ?? 0,
        lost: sender.packetsLost ?? 0,
        bytes: sender.bytesSent ?? 0,
        energy: source?.totalAudioEnergy,
        samples: source?.totalSamplesDuration,
        atMs: nowMs,
      );
      if (prev == null) return; // first sample = baseline only
      final sent = (sender.packetsSent ?? 0) - prev.packets;
      final lost = (sender.packetsLost ?? 0) - prev.lost;
      // A republished track can reuse the stream id with reset counters —
      // a negative delta means the baseline is stale, so re-baseline instead
      // of reporting garbage.
      if (sent < 0 || lost < 0) return;
      // Loss is only KNOWN once the remote end has reported back. Until then
      // the counter is null, and reporting the resulting 0 would claim a
      // perfect uplink on no evidence — which is exactly how every speaker
      // came to look flawless. Send null: the dashboard can distinguish "no
      // loss" from "not known yet", and a real problem stops hiding behind a
      // fabricated zero.
      final lossKnown = sender.packetsLost != null;
      await reportSample(
        audioBitrate: _bitrate(sender.bytesSent, prev, nowMs),
        audioPacketLoss: lossKnown ? _lossFraction(lost, sent) : null,
        audioJitterMs: _toMs(sender.jitter),
        senderRttMs: _toMs(sender.roundTripTime),
        audioErlDb: source?.echoReturnLoss?.toDouble(),
        audioErleDb: source?.echoReturnLossEnhancement?.toDouble(),
        // From the SAME report as the two above, which is the point: with an audio level and no ERLE
        // the canceller is reporting nothing; with neither, the report itself never arrived and
        // the echo figures were measuring our own plumbing. The first real handset gave exactly
        // that ambiguity — publishing, profile applied, both echo fields null.
        audioLevel: source?.audioLevel?.toDouble(),
        audioRoute: _routeFromEngine(),
        audioMicRms: micRmsFromEnergy(
          source?.totalAudioEnergy, source?.totalSamplesDuration, prev.energy, prev.samples),
        video: video,
      );
      return;
    }

    // --- Downlink: aggregate receiver stats over all remote audio tracks. ---
    num deltaPackets = 0, deltaLost = 0, deltaBytes = 0;
    num jitterSum = 0;
    var jitterSamples = 0;
    int? prevTickAtMs; // all rx baselines come from the same previous tick
    final seen = <String>{};
    for (final participant in _remoteParticipants()) {
      for (final pub in participant.audioTrackPublications) {
        final track = pub.track;
        if (track is! RemoteAudioTrack) continue;
        final stats =
            await track.getReceiverStats().catchError((Object _) => null);
        if (stats == null) continue;
        final key = 'rx:${stats.streamId}';
        seen.add(key);
        final prev = _prev[key];
        _prev[key] = _PrevCounters(
          packets: stats.packetsReceived ?? 0,
          lost: stats.packetsLost ?? 0,
          bytes: stats.bytesReceived ?? 0,
          atMs: nowMs,
        );
        if (prev == null) continue; // baseline for this stream
        prevTickAtMs = prev.atMs;
        deltaPackets += (stats.packetsReceived ?? 0) - prev.packets;
        deltaLost += (stats.packetsLost ?? 0) - prev.lost;
        deltaBytes += (stats.bytesReceived ?? 0) - prev.bytes;
        if (stats.jitter != null) {
          jitterSum += stats.jitter!;
          jitterSamples++;
        }
      }
    }
    // Drop counters for streams that disappeared (speaker left) so a stream id
    // reused later can't produce a negative delta.
    _prev.removeWhere((k, _) => k.startsWith('rx:') && !seen.contains(k));
    if (prevTickAtMs == null) return;

    final elapsedMs = nowMs - prevTickAtMs;
    await reportSample(
      audioBitrate: elapsedMs > 0 && deltaBytes >= 0
          ? (deltaBytes * 8 * 1000 / elapsedMs).round()
          : null,
      audioPacketLoss: _lossFraction(deltaLost, deltaPackets),
      audioJitterMs:
          jitterSamples > 0 ? _toMs(jitterSum / jitterSamples) : null,
      video: video,
    );
  }

  /// The stats of the local video layers of the first published, unmuted camera track (empty when there is none). The stats types are never named: `utd_media_client` does not export
  /// them, and a test gives its own.
  @visibleForTesting
  Future<List<dynamic>> readSenderVideoStats() async {
    final local = _localParticipant();
    if (local == null) return const [];
    for (final pub in local.videoTrackPublications) {
      final track = pub.track;
      if (track is! LocalVideoTrack || pub.muted) continue;
      try {
        final stats = await track.getSenderStats();
        if (stats.isNotEmpty) return List<dynamic>.of(stats);
      } catch (_) {
        continue;
      }
    }
    return const [];
  }

  /// The receiver stats of every remote video track.
  @visibleForTesting
  Future<List<dynamic>> readReceiverVideoStats() async {
    final out = <dynamic>[];
    for (final participant in _remoteParticipants()) {
      for (final pub in participant.videoTrackPublications) {
        final track = pub.track;
        if (track is! RemoteVideoTrack) continue;
        final stats = await track.getReceiverStats().catchError((Object _) => null);
        if (stats != null) out.add(stats);
      }
    }
    return out;
  }

  /// A figure that only some media clients report (`source_fps`, the freezes): null when this one does not have it.
  num? _opt(dynamic stats, num? Function(dynamic s) read) {
    try {
      return read(stats);
    } catch (_) {
      return null;
    }
  }

  /// One video snapshot: what this device SENDS if it publishes, and what it RECEIVES if it does not. The two answer different complaints and are never mixed: [UTDQualityVideoSample.direction]
  /// says which. Null when there is no video (or only a baseline): the report then carries no video fields instead of a row of fabricated zeros.
  @visibleForTesting
  Future<UTDQualityVideoSample?> sampleVideo(int nowMs) async {
    final sent = await readSenderVideoStats();
    if (sent.isNotEmpty) {
      // Simulcast sends several layers: the bytes add up, and the best layer gives the shape.
      final key = 'txv:${sent.first.streamId}';
      final prev = _prev[key];
      num bytes = 0, packets = 0, lost = 0;
      num? fps, sourceFps;
      int? width, height;
      String? limit;
      var lossKnown = false;
      for (final layer in sent) {
        bytes += (layer.bytesSent as num? ?? 0);
        packets += (layer.packetsSent as num? ?? 0);
        if (layer.packetsLost != null) {
          lost += layer.packetsLost as num;
          lossKnown = true;
        }
        final w = (layer.frameWidth as num?)?.toInt();
        if (w != null && (width == null || w > width)) {
          width = w;
          height = (layer.frameHeight as num?)?.toInt();
          fps = layer.framesPerSecond as num?;
          sourceFps = _opt(layer, (s) => s.mediaSourceFramesPerSecond as num?);
        }
        // `none` is a real answer (the encoder is not limited): stored as such, so a limited device stands out against it and not against silence.
        limit ??= layer.qualityLimitationReason as String?;
      }
      _prev[key] = _PrevCounters(packets: packets, lost: lost, bytes: bytes, atMs: nowMs);
      if (prev == null) return null; // a baseline only
      final delta = packets - prev.packets;
      final lostDelta = lost - prev.lost;
      if (delta < 0 || lostDelta < 0) return null; // republished: a new baseline
      return UTDQualityVideoSample(
        direction: 'send',
        bitrate: _bitrate(bytes, prev, nowMs),
        fps: fps?.toDouble(),
        packetLoss: lossKnown ? _lossFraction(lostDelta, delta) : null,
        width: width,
        height: height,
        qualityLimit: limit,
        sourceFps: sourceFps?.toDouble(),
      );
    }

    // A viewer: the picture as it ARRIVES. `framesDropped` is the closest thing WebRTC gives to "it froze".
    num deltaBytes = 0, deltaPackets = 0, deltaLost = 0, deltaDropped = 0, deltaFreezes = 0, deltaFreezeSec = 0;
    var freezesKnown = false;
    num fpsSum = 0;
    var fpsSamples = 0;
    int? width, height, prevTickAtMs;
    final seen = <String>{};
    for (final stats in await readReceiverVideoStats()) {
      final key = 'rxv:${stats.streamId}';
      seen.add(key);
      final prev = _prev[key];
      final freezes = _opt(stats, (s) => s.freezeCount as num?);
      final freezeSec = _opt(stats, (s) => s.totalFreezesDuration as num?);
      _prev[key] = _PrevCounters(
        packets: (stats.packetsReceived as num? ?? 0),
        lost: (stats.packetsLost as num? ?? 0),
        bytes: (stats.bytesReceived as num? ?? 0),
        atMs: nowMs,
        extra: (stats.framesDropped as num? ?? 0),
        freezes: freezes,
        freezeSec: freezeSec,
      );
      if (prev == null) continue;
      // A stream whose counters went back (the track was subscribed again under the same id) is a new baseline, not a negative delta that cancels the others.
      if ((stats.packetsReceived as num? ?? 0) < prev.packets ||
          (stats.packetsLost as num? ?? 0) < prev.lost ||
          (stats.bytesReceived as num? ?? 0) < prev.bytes ||
          (stats.framesDropped as num? ?? 0) < prev.extra) {
        continue;
      }
      prevTickAtMs = prev.atMs;
      deltaPackets += ((stats.packetsReceived as num? ?? 0)) - prev.packets;
      deltaLost += ((stats.packetsLost as num? ?? 0)) - prev.lost;
      deltaBytes += ((stats.bytesReceived as num? ?? 0)) - prev.bytes;
      deltaDropped += ((stats.framesDropped as num? ?? 0)) - prev.extra;
      if (freezes != null && prev.freezes != null && freezeSec != null && prev.freezeSec != null) {
        freezesKnown = true;
        deltaFreezes += freezes - prev.freezes!;
        deltaFreezeSec += freezeSec - prev.freezeSec!;
      }
      if (stats.framesPerSecond != null) {
        fpsSum += stats.framesPerSecond as num;
        fpsSamples++;
      }
      final w = (stats.frameWidth as num?)?.toInt();
      if (w != null && (width == null || w > width)) {
        width = w;
        height = (stats.frameHeight as num?)?.toInt();
      }
    }
    _prev.removeWhere((k, _) => k.startsWith('rxv:') && !seen.contains(k));
    if (prevTickAtMs == null) return null;
    final elapsedMs = nowMs - prevTickAtMs;
    return UTDQualityVideoSample(
      direction: 'receive',
      bitrate: elapsedMs > 0 && deltaBytes >= 0 ? (deltaBytes * 8 * 1000 / elapsedMs).round() : null,
      fps: fpsSamples > 0 ? fpsSum / fpsSamples : null,
      packetLoss: _lossFraction(deltaLost, deltaPackets),
      frozenFrames: deltaDropped < 0 ? null : deltaDropped.toInt(),
      width: width,
      height: height,
      freezeCount: freezesKnown && deltaFreezes >= 0 ? deltaFreezes.toInt() : null,
      totalFreezeMs: freezesKnown && deltaFreezeSec >= 0 ? (deltaFreezeSec * 1000).round() : null,
    );
  }

  /// The single exit of this class: both the uplink and the downlink branch
  /// post through here, so `latency_ms` cannot be present on one and missing
  /// on the other. Transport RTT wins; [senderRttMs] is the fallback for an
  /// engine or platform that reports no candidate-pair RTT.
  @visibleForTesting
  Future<void> reportSample({
    int? audioBitrate,
    double? audioPacketLoss,
    double? audioJitterMs,
    double? senderRttMs,
    double? audioErlDb,
    double? audioErleDb,
    double? audioLevel,
    double? audioMicRms,
    String? audioRoute,
    UTDQualityVideoSample? video,
  }) async {
    // Fresh values for the synchronous reads of the environment below.
    try {
      await _environment.prepare?.call();
    } catch (e) {
      _log(() => '[UTDQualityReporter] environment prepare failed: $e');
    }

    double? transportRtt;
    try {
      transportRtt = await _transportRttMs?.call();
    } catch (e) {
      _log(() => '[UTDQualityReporter] transport RTT read failed: $e');
    }
    await _api.report(
      roomName: _roomName,
      identity: _identity,
      audioBitrate: audioBitrate,
      audioPacketLoss: audioPacketLoss,
      audioJitterMs: audioJitterMs,
      latencyMs: transportRtt ?? senderRttMs,
      // Sent on EVERY report, uplink and downlink alike: a listener's handset
      // can drop the profile exactly as a speaker's can, and a census that only
      // counts people on the mic would miss most of the room.
      audioProfileIsMedia: _safe(() => _environment.audioProfileIsMedia?.call()),
      audioErlDb: audioErlDb,
      audioErleDb: audioErleDb,
      audioLevel: audioLevel,
      audioMicRms: audioMicRms,
      audioRoute: audioRoute ?? _safe(() => _environment.audioRoute?.call()),
      // Which handset these numbers came from; null until the caller has
      // resolved it, which costs one report.
      deviceModel: _safe(() => _environment.deviceModel?.call()),
      osName: _safe(() => _environment.osName?.call()),
      osVersion: _safe(() => _environment.osVersion?.call()),
      // Which canceller this process is on. Without it, "no cancellation
      // figures" is ambiguous: expected on the platform path, and a broken
      // handset on ours.
      aecPath: _safe(() => _environment.aecPath?.call()),
      extraAudio: _safe(() => _environment.extraAudio?.call()),
      // The video object travels in `extraTop` (added after the existing keys, never replacing one): `UTDQualityApi.report` keeps its signature, so an app that
      // overrides it keeps compiling. Absent entirely when there is no video.
      extraTop: _withVideo(_safe(() => _environment.extraTop?.call()), video),
    );
  }

  Map<String, Object?>? _withVideo(Map<String, Object?>? extraTop, UTDQualityVideoSample? video) {
    final wire = video?.toWire();
    if (wire == null) return extraTop;
    return {...?extraTop, 'video': wire};
  }

  /// A diagnostic field must never cost a report.
  T? _safe<T>(T? Function() read) {
    try {
      return read();
    } catch (e) {
      _log(() => '[UTDQualityReporter] environment read failed: $e');
      return null;
    }
  }

  String? _routeFromEngine() {
    try {
      return audioRouteFrom(Hardware.instance.selectedAudioOutput?.deviceId);
    } catch (_) {
      return null;
    }
  }

  int? _bitrate(num? bytesNow, _PrevCounters prev, int nowMs) {
    if (bytesNow == null || bytesNow < prev.bytes) return null;
    final elapsedMs = nowMs - prev.atMs;
    if (elapsedMs <= 0) return null;
    return ((bytesNow - prev.bytes) * 8 * 1000 / elapsedMs).round();
  }

  /// WebRTC reports jitter/RTT in seconds; the engine stores milliseconds.
  double? _toMs(num? seconds) =>
      seconds == null ? null : (seconds * 1000).toDouble();

  double? _lossFraction(num lost, num delivered) {
    final total = lost + delivered;
    if (total <= 0 || lost < 0) return null;
    return (lost / total).clamp(0.0, 1.0).toDouble();
  }
}

class _PrevCounters {
  _PrevCounters({
    required this.packets,
    required this.lost,
    required this.bytes,
    required this.atMs,
    this.energy,
    this.samples,
    this.extra = 0,
    this.freezes,
    this.freezeSec,
  });

  final num packets;
  final num lost;
  final num bytes;
  final int atMs;

  /// Cumulative microphone energy and the audio duration it covers, for the
  /// window RMS in [_micRms].
  final num? energy;
  final num? samples;

  /// Video: the frames dropped so far, and the freezes (count, seconds) when the media client reports them.
  final num extra;
  final num? freezes;
  final num? freezeSec;
}

/// Mean microphone amplitude across the WHOLE window since the last report —
/// the only echo/noise evidence that survives on the platform branch.
///
/// 🔴 Why it exists. When a handset is on the platform's voice processing,
/// WebRTC's own canceller stands down and `echoReturnLoss`/
/// `echoReturnLossEnhancement` arrive null on every sample. Measured across two
/// hours of live traffic: the software branch reported echo figures on 186 of
/// 242 samples, the platform branch on **0 of 161**. So the branch where we hand
/// the work to the device is exactly the branch with no instrument on it — a
/// handset whose built-in processing is doing nothing looks identical to one
/// where it works perfectly, and the first sign either way is a user complaining.
///
/// `audioLevel` alone cannot fill the gap: it is the loudness at the instant the
/// report was taken, so it says "talking" or "not talking" and nothing about the
/// fifteen seconds in between. Energy is cumulative, so the delta between two
/// reports divided by the audio duration it covers is the MEAN square amplitude
/// over the entire window, silences included. Its square root is an RMS in the
/// same 0..1 units as `audioLevel`.
///
/// Read it as a noise floor: a microphone whose suppressor is working goes quiet
/// between words and lands low; one with nothing running carries the room — the
/// fan, the street, the wind — into every sample and never goes quiet on the
/// wire. That is the signature this number is here to expose, and it works on
/// both branches, so the two are finally comparable.
/// The audio route the sample was captured on — `bluetooth`, `wired-headset`,
/// `speaker`, `earpiece`, or `other` for a value this build does not know.
///
/// 🔴 Why it is reported. On 2026-09-22 a live room produced **0.020 and 0.181**
/// mic floors on the SAME handset within minutes of each other, and the only way
/// to tell the two regimes apart afterwards was the jitter figure — an accident,
/// not a measurement. The route was a Bluetooth headset the whole time, so
/// "Bluetooth is noisy" was wrong: the same route gave the cleanest floor of the
/// session (cleaner than the handset mic) and the worst, and something other than
/// the headset was deciding which. Without the route on the row, that question
/// cannot even be asked of the data.
///
/// The native side already classifies this into a fixed vocabulary and puts it in
/// `deviceId` (AudioDeviceKind.typeName), so this is a whitelist, not a guess.
///
/// 🔒 The device LABEL is deliberately not sent: headset names carry people's
/// names ("Ahmed's Buds"). The category answers the question; the name does not.
@visibleForTesting
String? audioRouteFrom(String? deviceId) {
  switch (deviceId) {
    case 'bluetooth':
    case 'wired-headset':
    case 'speaker':
    case 'earpiece':
      return deviceId;
    case null:
    case '':
      return null; // not known yet — must stay distinct from a known route
    default:
      return 'other'; // a route this build has no name for, never invented into one
  }
}

@visibleForTesting
double? micRmsFromEnergy(num? energy, num? samples, num? prevEnergy, num? prevSamples) {
  if (energy == null || samples == null) return null;
  if (prevEnergy == null || prevSamples == null) return null;
  final dEnergy = energy - prevEnergy;
  final dSamples = samples - prevSamples;
  // A republished track resets the counters; a negative delta means the baseline
  // belongs to a previous track, not to this window.
  if (dEnergy < 0 || dSamples <= 0) return null;
  return math.sqrt(dEnergy / dSamples);
}

/// Whether and how a session reports audio quality.
class UTDQualityConfig {
  const UTDQualityConfig({
    this.enabled = true,
    this.interval = const Duration(seconds: 15),
    this.maxBackoff = const Duration(minutes: 5),
  });

  /// No reports at all.
  static const UTDQualityConfig disabled = UTDQualityConfig(enabled: false);

  final bool enabled;

  /// Time between reports. Keep it above the engine's 1-per-10-seconds limit.
  final Duration interval;

  /// The longest wait after repeated failed reports.
  final Duration maxBackoff;
}
