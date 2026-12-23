import 'dart:math';

/// The published reconnection table.
///
/// When the media engine has stopped trying on its own (it resumes the session
/// by itself first, silently), the SDK dials the room again on THIS schedule,
/// with a fresh token every time:
///
/// | Step | Wait before it |
/// |---|---|
/// | engine auto-resume | immediately, inside the media engine (not in this table) |
/// | redial 1 | 4 s |
/// | redial 2 | 10 s |
/// | redial 3 | 20 s |
/// | redial 4 | 40 s |
/// | redial 5, 6, ... | 60 s |
/// | give up | 20 minutes after the FIRST drop (`UTDForceExitReason.reconnectTimeout`) |
///
/// About 22 redials in 20 minutes, not one every 20 s: after an engine-wide
/// incident every disconnected client redials, and the table is what keeps them
/// from re-creating the outage they are recovering from.
///
/// Each wait is multiplied by a random factor between [jitterMin] and
/// [jitterMax] (default 0.5 to 1.5, "full" jitter) so clients dropped by the
/// same event spread out instead of coming back together. When the engine
/// answers a redial with 429, a 5xx or a timeout, the NEXT wait doubles (again
/// and again, capped at [maxWait]).
///
/// Nothing else ends a session early: no 60-second exit. A server-side removal
/// (ban, kick) is not a drop and is not retried.
///
/// [UTDReconnectSchedule.disabled] switches the whole recovery off and gives
/// back the behavior of 0.3.x: no redial, state `disconnected`, and a
/// force-exit after 60 s of a long engine outage.
class UTDReconnectSchedule {
  const UTDReconnectSchedule({
    this.delays = const [Duration(seconds: 4), Duration(seconds: 10), Duration(seconds: 20), Duration(seconds: 40)],
    this.steadyDelay = const Duration(seconds: 60),
    this.giveUpAfter = const Duration(minutes: 20),
    this.jitterMin = 0.5,
    this.jitterMax = 1.5,
    this.maxWait = const Duration(seconds: 120),
    this.duplicateWait = const Duration(seconds: 30),
    this.enabled = true,
    Random? random,
  })  : assert(jitterMin > 0 && jitterMin <= jitterMax),
        _random = random;

  /// The 0.3.x behavior: no automatic redial, `disconnected` when the media
  /// engine gives up, and force-exit once an engine outage passes 60 s.
  static const UTDReconnectSchedule disabled = UTDReconnectSchedule(
    enabled: false,
    giveUpAfter: Duration(seconds: 60),
    jitterMin: 1,
    jitterMax: 1,
  );

  /// The first waits, in order (default 4, 10, 20, 40 s).
  final List<Duration> delays;

  /// The wait for every redial after [delays] (default 60 s).
  final Duration steadyDelay;

  /// Total time from the first drop after which the SDK gives up.
  final Duration giveUpAfter;

  /// Bounds of the random factor applied to each wait.
  final double jitterMin;
  final double jitterMax;

  /// Ceiling of a single wait, jitter and the doubling after errors included.
  final Duration maxWait;

  /// How long to wait before the first redial after `DUPLICATE_IDENTITY`: if
  /// the other session is a real, active device it must not be evicted at once.
  final Duration duplicateWait;

  /// False = recovery off (see [disabled]).
  final bool enabled;

  final Random? _random;

  static final Random _shared = Random();

  /// The un-jittered wait before redial number [attempt] (0-based).
  Duration baseDelayFor(int attempt) => attempt < delays.length ? delays[attempt] : steadyDelay;

  /// The wait before redial number [attempt] (0-based): jitter included, then
  /// doubled [penalty] times (once per consecutive transient engine error),
  /// never above [maxWait] and never negative.
  Duration delayBefore(int attempt, {int penalty = 0}) {
    final base = baseDelayFor(attempt).inMilliseconds;
    final span = jitterMax - jitterMin;
    final factor = span == 0 ? jitterMin : jitterMin + (_random ?? _shared).nextDouble() * span;
    var ms = base * factor * (1 << (penalty.clamp(0, 6)));
    final cap = maxWait.inMilliseconds;
    if (ms > cap) ms = cap.toDouble();
    return Duration(milliseconds: ms < 0 ? 0 : ms.round());
  }

  /// The un-jittered moments, counted from the engine giving up, at which the
  /// redials are made, until [giveUpAfter]. Used by the documentation and by the
  /// test that pins the table.
  List<Duration> plan() {
    final out = <Duration>[];
    var at = Duration.zero;
    for (var i = 0;; i++) {
      at += baseDelayFor(i);
      if (at >= giveUpAfter) break;
      out.add(at);
    }
    return out;
  }
}
