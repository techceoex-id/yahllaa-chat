import 'dart:async';

import '../models.dart';
import 'reconnect_schedule.dart';

/// How a recovery ended.
enum UTDRejoinOutcome {
  /// The session is back.
  rejoined,

  /// Recovery was cancelled (the user left, the object was disposed).
  stopped,

  /// The engine gave a final answer (ban, forbidden, room gone, the credentials
  /// refused twice): retrying cannot change it, so the loop ended at once.
  refused,

  /// [UTDReconnectSchedule.giveUpAfter] passed since the first drop.
  gaveUp,
}

/// One step of a recovery, for UI and for tests.
class UTDRejoinProgress {
  const UTDRejoinProgress({required this.attempt, required this.waiting, required this.elapsed});

  /// Redial number, 1-based.
  final int attempt;

  /// How long the SDK waits before this redial.
  final Duration waiting;

  /// Time since the first drop.
  final Duration elapsed;
}

/// Whether an error from the mint is the engine's FINAL answer: waiting and
/// asking again cannot turn it into a session. (A 401 is final only the second
/// time in a row; the coordinator counts that.)
bool utdIsTerminalRejoinError(Object error) {
  if (error is UTDBannedException) return true;
  if (error is UTDStreamException) {
    final code = error.code;
    return code == UTDErrorCode.banned ||
        code == UTDErrorCode.forbidden ||
        code == UTDErrorCode.notFound ||
        code == UTDErrorCode.roomNotActive ||
        code == UTDErrorCode.validation;
  }
  return false;
}

/// An answer that says "the engine is loaded, ask later": 429, a 5xx, a timeout
/// or no network. The next wait doubles after each of these in a row.
bool utdIsTransientMintError(Object error) {
  if (error is UTDRateLimitedException) return true;
  if (error is UTDStreamException) {
    final status = error.statusCode;
    if (status != null && status >= 500) return true;
    return error.code == UTDErrorCode.timeout ||
        error.code == UTDErrorCode.network ||
        error.code == UTDErrorCode.server ||
        error.code == UTDErrorCode.rateLimited;
  }
  return false;
}

/// The redial loop, with nothing platform-specific in it: it mints a fresh
/// token, dials, and waits on the [UTDReconnectSchedule] between tries.
///
/// A fresh token per attempt matters: the engine places a room on a media node
/// and can move it, and a token minted before the drop may have expired.
///
/// One loop at a time is the owner's job ([UTDRoom] keeps a single instance in
/// flight): two loops would open two sessions and the engine evicts one of them
/// (`DUPLICATE_IDENTITY`).
class UTDRejoinCoordinator {
  UTDRejoinCoordinator({
    required this.mint,
    required this.dial,
    this.schedule = const UTDReconnectSchedule(),
    this.shouldStop,
    this.onProgress,
    this.onSessionCooldown,
    this.minFirstWait = Duration.zero,
    this.maxAttempts,
    this.widenAfterTransient = true,
    this.networkBack = false,
    DateTime Function()? now,
    Future<void> Function(Duration)? wait,
  })  : _now = now ?? DateTime.now,
        _wait = wait ?? ((d) => Future<void>.delayed(d));

  /// Produces a fresh token. Throwing a terminal error (see
  /// [utdIsTerminalRejoinError]) ends the loop; any other error is retried.
  final Future<UTDTokenResponse> Function() mint;

  /// Opens the session with [mint]'s answer. Throwing means "not back yet".
  final Future<void> Function(UTDTokenResponse token) dial;

  final UTDReconnectSchedule schedule;

  /// Checked before every step; true cancels the loop.
  final bool Function()? shouldStop;

  final void Function(UTDRejoinProgress progress)? onProgress;

  /// Called when the engine refuses a mint because another session of this
  /// identity is active (`session_cooldown`): the owner counts it as a
  /// DUPLICATE_IDENTITY. Returning true ends the loop.
  final bool Function()? onSessionCooldown;

  /// The first wait is never shorter than this (used after DUPLICATE_IDENTITY).
  final Duration minFirstWait;

  /// A hard cap on redials (used when there is no way to mint a fresh token).
  final int? maxAttempts;

  /// True (the SDK's table): after a transient failure of the mint (network, 5xx, 429) the NEXT wait doubles, up to
  /// the schedule's `maxWait`. False: the waits are exactly the schedule's, whatever failed (the UIKit, until 4.0,
  /// keeps its published 3.x table).
  final bool widenAfterTransient;

  /// True when the loop starts because the network came back (0.5.3): the first redial is immediate and the next two wait
  /// [networkBackWaits] (a network that just came up is often not usable for a second or two: DNS, the radio), instead of
  /// the table's 4 s with jitter and then 10 s. From the fourth redial on the table carries on from its second step.
  final bool networkBack;

  /// The waits of the first redials when [networkBack] is true.
  static const List<Duration> networkBackWaits = [Duration.zero, Duration(seconds: 2), Duration(seconds: 4)];

  final DateTime Function() _now;
  final Future<void> Function(Duration) _wait;

  final Completer<void> _cancelled = Completer<void>();
  Completer<void> _kick = Completer<void>();

  /// The last error a redial hit, for the app to show after
  /// [UTDRejoinOutcome.refused] or [UTDRejoinOutcome.gaveUp].
  Object? lastError;

  /// Cuts a wait short and ends the loop with [UTDRejoinOutcome.stopped].
  void cancel() {
    if (!_cancelled.isCompleted) _cancelled.complete();
  }

  /// Ends the CURRENT wait now, so the next redial happens immediately (the app
  /// came back to the foreground). The schedule carries on from there.
  ///
  /// A kick that arrives while a dial or a mint is IN FLIGHT (not waiting) is kept: the next wait is skipped. Before 0.5.3 it was
  /// lost, so a network that came back during a dial that then failed still paid the table's next wait.
  void kick() {
    if (!_kick.isCompleted) _kick.complete();
    if (!_sleeping) _kickedWhileBusy = true;
  }

  bool _sleeping = false;
  bool _kickedWhileBusy = false;

  bool get _stop => _cancelled.isCompleted || (shouldStop?.call() ?? false);

  Future<void> _sleep(Duration d) async {
    if (_kickedWhileBusy) {
      _kickedWhileBusy = false;
      return;
    }
    _kick = Completer<void>();
    _sleeping = true;
    try {
      await Future.any<void>([_wait(d), _cancelled.future, _kick.future]);
    } finally {
      _sleeping = false;
    }
  }

  /// Runs until the session is back, the loop is cancelled, the engine refuses,
  /// or the schedule's give-up time (counted from [droppedAt]) passes.
  Future<UTDRejoinOutcome> run({required DateTime droppedAt}) async {
    var penalty = 0;
    var unauthorized = 0;
    for (var attempt = 0;; attempt++) {
      if (_stop) return UTDRejoinOutcome.stopped;
      if (maxAttempts != null && attempt >= maxAttempts!) return UTDRejoinOutcome.gaveUp;
      var elapsed = _now().difference(droppedAt);
      if (elapsed >= schedule.giveUpAfter) return UTDRejoinOutcome.gaveUp;

      var delay = networkBack
          ? (attempt < networkBackWaits.length
              ? networkBackWaits[attempt]
              : schedule.delayBefore(attempt - networkBackWaits.length + 1, penalty: penalty))
          : schedule.delayBefore(attempt, penalty: penalty);
      if (attempt == 0 && delay < minFirstWait) delay = minFirstWait;
      final left = schedule.giveUpAfter - elapsed;
      if (delay > left) delay = left;
      onProgress?.call(UTDRejoinProgress(attempt: attempt + 1, waiting: delay, elapsed: elapsed));
      await _sleep(delay);
      if (_stop) return UTDRejoinOutcome.stopped;

      elapsed = _now().difference(droppedAt);
      if (elapsed >= schedule.giveUpAfter) return UTDRejoinOutcome.gaveUp;

      final UTDTokenResponse token;
      try {
        token = await Future.sync(mint);
        unauthorized = 0;
        penalty = 0;
      } catch (e) {
        lastError = e;
        if (e is UTDStreamException && e.statusCode == 401) {
          // The first 401 may be a credential that was just replaced; the
          // second in a row is the engine's answer.
          if (++unauthorized >= 2) return UTDRejoinOutcome.refused;
        } else {
          unauthorized = 0;
        }
        if (utdIsTerminalRejoinError(e)) return UTDRejoinOutcome.refused;
        if (e is UTDRateLimitedException && e.isTakeoverCooldown) {
          if (onSessionCooldown?.call() ?? false) return UTDRejoinOutcome.stopped;
        }
        if (widenAfterTransient && utdIsTransientMintError(e)) penalty++;
        if (e is UTDRateLimitedException && e.retryAfter != null) {
          await _sleep(e.retryAfter!);
        }
        continue;
      }
      if (_stop) return UTDRejoinOutcome.stopped;

      try {
        await dial(token);
        if (_stop) return UTDRejoinOutcome.stopped;
        return UTDRejoinOutcome.rejoined;
      } catch (e) {
        lastError = e;
      }
    }
  }
}

/// Why the SDK dialed the room itself instead of waiting for the media engine (0.5.3).
enum UTDTakeoverReason {
  /// The network came back, and the engine's resume had not brought the session back within `UTDRoom.networkResumeGrace`
  /// (and its signal was not connected: a resume that is waiting for ICE is not cut).
  networkBack,

  /// The engine's signal was connected but the room stayed `reconnecting` for `UTDRoom.engineStuckAfter`.
  engineStuck,
}

/// One takeover, on `UTDRoom.takeovers`.
class UTDRecoveryTakeover {
  const UTDRecoveryTakeover({
    required this.reason,
    required this.engineWasResuming,
    required this.engineSignalConnected,
    this.sinceDrop,
    this.sinceNetworkBack,
  });

  final UTDTakeoverReason reason;

  /// The engine had announced a resume of this session (and not finished it).
  final bool engineWasResuming;

  /// The engine's signal was connected at that moment.
  final bool engineSignalConnected;

  /// Time since the outage began, and since the last "online" event (null when there was none).
  final Duration? sinceDrop;
  final Duration? sinceNetworkBack;

  @override
  String toString() =>
      'UTDRecoveryTakeover($reason, engineWasResuming: $engineWasResuming, engineSignalConnected: $engineSignalConnected, '
      'sinceDrop: $sinceDrop, sinceNetworkBack: $sinceNetworkBack)';
}
