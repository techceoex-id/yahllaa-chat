import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/connection_state.dart';
import '../core/utd_room.dart';

/// How a call to [UTDJoinFlow.join] ended.
enum UTDJoinOutcome {
  /// The user left (or the owner was disposed) before or during the join: nothing was opened, or what the dial opened was closed by
  /// [UTDRoom] itself. The caller installs nothing.
  cancelled,

  /// The session already in hand is the room asked for and came back: no join was made, nothing was evicted.
  resumed,

  /// The room was dialed and is connected.
  joined,
}

/// The order of an app-initiated join on a [UTDRoom], with the cases that used to be re-written by every UI:
///
/// 1. A leave that lands while the token is still being minted cancels the join (dialing then would open a session nobody owns).
/// 2. Asking for the room we are already in is a RESUME, not a join: a fresh join evicts the session in hand (the engine keeps one per
///    identity) and the audio drops for as long as a new one takes. The session in hand gets a bounded chance to come back first.
/// 3. The previous room's teardown (started early with [prepare]) and the teardown of our own live session are bounded, so a slow
///    close never eats the join budget.
/// 4. A leave that lands during the dial cancels the result.
///
/// The UI-only steps (what to reset, what to wire) are hooks; this class knows nothing about seats, chat or widgets.
class UTDJoinFlow {
  UTDJoinFlow({
    required this.room,
    this.resumeTimeout = const Duration(seconds: 8),
    this.teardownBound = const Duration(seconds: 2),
    bool Function()? isDisposed,
  }) : _isDisposed = isDisposed ?? (() => false);

  /// The room this flow joins.
  final UTDRoom room;

  /// How long the session in hand may take to come back before a fresh join is made.
  final Duration resumeTimeout;

  /// The longest a teardown (the previous room, or our own live session) may hold the join.
  final Duration teardownBound;

  final bool Function() _isDisposed;

  bool _prepared = false;
  bool _leftSincePrepare = false;
  int _leaveEpoch = 0;
  Future<void>? _pendingCleanup;

  /// A join starts (the token round trip follows). Starts [cleanupPrevious] now, so it overlaps the token request instead of running
  /// ahead of the dial. A [noteLeave] before [join] cancels that join. Idempotent: a second call keeps the cleanup already running.
  void prepare({Future<void> Function()? cleanupPrevious}) {
    _prepared = true;
    _leftSincePrepare = false;
    if (cleanupPrevious != null) _pendingCleanup ??= cleanupPrevious();
  }

  /// The user left. Cancels a prepared join, and a join in flight.
  void noteLeave() {
    _leaveEpoch++;
    if (_prepared) _leftSincePrepare = true;
  }

  /// Joins [roomName] at [url] with [token].
  ///
  /// [dial] does the actual connect (the caller's own, so its seams and its failure state stay its own). [currentRoomName] is the room
  /// the owner believes it is in. [onJoining] runs once the join is certain (not resumed, not cancelled); [cleanupPrevious] is the
  /// teardown of a previous owner, used when [prepare] did not start it; [beforeSelfDisconnect] runs before our own live session is
  /// closed (drain what would touch its tracks); [beforeDial] runs last, just before [dial].
  Future<UTDJoinOutcome> join({
    required String url,
    required String token,
    required Future<void> Function() dial,
    String? roomName,
    String? currentRoomName,
    void Function()? onJoining,
    Future<void> Function()? cleanupPrevious,
    Future<void> Function()? beforeSelfDisconnect,
    void Function()? beforeDial,
  }) async {
    final cancelledBeforeStart = _prepared && _leftSincePrepare;
    _prepared = false;
    _leftSincePrepare = false;
    if (cancelledBeforeStart) return UTDJoinOutcome.cancelled;
    final epoch = _leaveEpoch;
    bool cancelled() => _isDisposed() || epoch != _leaveEpoch;

    if (roomName != null &&
        _canResume(current: currentRoomName ?? room.room?.name, target: roomName, state: room.connectionState.value)) {
      final resumed = await _awaitResumed();
      if (cancelled()) return UTDJoinOutcome.cancelled;
      if (resumed) return UTDJoinOutcome.resumed;
    }

    onJoining?.call();
    if (cancelled()) return UTDJoinOutcome.cancelled;

    final pending = _pendingCleanup;
    _pendingCleanup = null;
    final previous = pending ?? cleanupPrevious?.call();
    if (previous != null) await previous.timeout(teardownBound, onTimeout: () {});
    if (cancelled()) return UTDJoinOutcome.cancelled;

    // Our own still-live session (a room switch on one owner) would be orphaned and keep playing the old room.
    if (room.room != null) {
      await beforeSelfDisconnect?.call();
      await room.disconnect().timeout(teardownBound, onTimeout: () {});
    }
    if (cancelled()) return UTDJoinOutcome.cancelled;

    beforeDial?.call();
    await dial();
    // A leave during the dial: [UTDRoom] already closed what the dial opened; do not install anything.
    return cancelled() ? UTDJoinOutcome.cancelled : UTDJoinOutcome.joined;
  }

  static bool _canResume({required String? current, required String target, required UTDConnectionState state}) {
    if (current == null || current.isEmpty || current != target) return false;
    return state == UTDConnectionState.connected || state == UTDConnectionState.reconnecting;
  }

  Future<bool> _awaitResumed() {
    final state = room.connectionState;
    if (state.value == UTDConnectionState.connected) return Future.value(true);
    if (_terminal(state.value)) return Future.value(false);
    final done = Completer<bool>();
    Timer? timer;
    late VoidCallback listener;
    void finish(bool v) {
      if (done.isCompleted) return;
      timer?.cancel();
      state.removeListener(listener);
      done.complete(v);
    }

    listener = () {
      if (state.value == UTDConnectionState.connected) {
        finish(true);
      } else if (_terminal(state.value)) {
        finish(false);
      }
    };
    state.addListener(listener);
    timer = Timer(resumeTimeout, () => finish(false));
    return done.future;
  }

  static bool _terminal(UTDConnectionState s) => s == UTDConnectionState.disconnected || s == UTDConnectionState.forceExit;
}
