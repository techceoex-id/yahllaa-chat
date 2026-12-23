import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../api/utd_api.dart';
import '../core/connection_state.dart';
import '../models.dart';

/// The numbers behind seat actions. Every default is a published figure
/// (the "limits" page of the integration guide); change one only in a test.
class UTDSeatPolicy {
  const UTDSeatPolicy({
    this.connectWait = const Duration(seconds: 8),
    this.retryDelays = const [Duration(milliseconds: 400), Duration(milliseconds: 1200)],
    this.retryBudget = const Duration(seconds: 14),
    this.firstSendTimeout = const Duration(seconds: 5),
    this.publishGrace = const Duration(seconds: 2),
    this.reassertWait = const Duration(seconds: 2),
    this.reassertMaxAttempts = 3,
    this.publishLateGrace = const Duration(seconds: 30),
    this.publishPoll = const Duration(milliseconds: 250),
  });

  /// How long take / move wait for a connecting or reconnecting session
  /// before failing with `connecting`.
  final Duration connectWait;

  /// Waits between the repeats of a take / leave / move that got no answer
  /// or a transient 5xx: two repeats, three sends in all, all with the SAME
  /// `Idempotency-Key`. Empty = no repeat.
  final List<Duration> retryDelays;

  /// How long the FIRST send may take (connect + answer) before it counts as "no answer". Without it the first
  /// send would run the HTTP client's own timeout (15 s), and the 14 s budget would leave no room for a repeat.
  /// A repeat gets the same figure, cut to the budget left (at least one second). With the defaults, three
  /// sends that all time out end at about 11 s.
  final Duration firstSendTimeout;

  /// No repeat starts once an action has been running this long, and a repeat's
  /// network timeout is cut to what is left (at least one second).
  final Duration retryBudget;

  /// After a take: how long to wait for the media server to confirm the user
  /// may publish before asking the engine to write it again.
  final Duration publishGrace;

  /// How long to wait for the permission after each re-assert request.
  final Duration reassertWait;

  /// Re-assert requests before `permissions_pending` is published.
  final int reassertMaxAttempts;

  /// After `permissions_pending` is published: how long the SDK keeps
  /// watching, so the error clears by itself when the permission lands.
  final Duration publishLateGrace;

  /// Poll interval of the permission watcher.
  final Duration publishPoll;
}

/// A fresh random key for ONE seat action: repeated on every repeat of that
/// action and never reused for another. 32 hex characters, inside the engine's
/// 1-128 printable-ASCII limit.
String utdNewIdempotencyKey([Random? random]) {
  final r = random ?? Random.secure();
  final b = StringBuffer();
  for (var i = 0; i < 32; i++) {
    b.write(r.nextInt(16).toRadixString(16));
  }
  return b.toString();
}

/// Whether sending the same request again (same `Idempotency-Key`) is worth it:
/// no answer at all, or the engine's own "try again" statuses. Never a 4xx and
/// never a 429: backing off is the answer to a rate limit, not hammering.
bool utdSeatRetryable(UTDStreamException e) {
  final status = e.statusCode;
  if (status == null) return e.code == UTDErrorCode.timeout || e.code == UTDErrorCode.network;
  return status == 408 || status == 500 || status == 502 || status == 503 || status == 504;
}

/// The four calls [UTDSeatActions] sends itself (the rest go through [UTDSeatActions.run]). [UTDApi] has one
/// ([UTDApiSeatTransport]); a host with its own HTTP stack (the UIKit) writes another. A transport throws
/// [UTDStreamException] on failure (`utdStreamExceptionFromDio` turns a `DioException` into one).
abstract class UTDSeatTransport {
  Future<Map<String, dynamic>> takeSeat(int index, {String? idempotencyKey, Duration? timeout});
  Future<Map<String, dynamic>> leaveSeat({String? idempotencyKey, Duration? timeout});
  Future<Map<String, dynamic>> moveSeat(int target, {String? idempotencyKey, Duration? timeout});
  Future<Map<String, dynamic>> reassertSeat();
}

/// The SDK's own transport: [UTDApi] for one room.
class UTDApiSeatTransport implements UTDSeatTransport {
  UTDApiSeatTransport(this._api, this.roomName);
  final UTDApi _api;
  final String roomName;

  @override
  Future<Map<String, dynamic>> takeSeat(int index, {String? idempotencyKey, Duration? timeout}) =>
      _api.takeSeat(roomName, index, idempotencyKey: idempotencyKey, timeout: timeout);
  @override
  Future<Map<String, dynamic>> leaveSeat({String? idempotencyKey, Duration? timeout}) =>
      _api.leaveSeat(roomName, idempotencyKey: idempotencyKey, timeout: timeout);
  @override
  Future<Map<String, dynamic>> moveSeat(int target, {String? idempotencyKey, Duration? timeout}) =>
      _api.moveSeat(roomName, target, idempotencyKey: idempotencyKey, timeout: timeout);
  @override
  Future<Map<String, dynamic>> reassertSeat() => _api.reassertSeat(roomName);
}

/// Every seat action of an audio room, with the reasons, repeats and checks the
/// engine contract asks of a client. The UIKit uses this class too (S-12), so
/// the logic lives once.
///
/// What it does, in order, for take / leave / move:
/// 1. take / move wait for a connecting session (see [UTDSeatPolicy.connectWait]);
/// 2. send with an `Idempotency-Key`; on no answer or a transient 5xx send the
///    same request again inside the budget;
/// 3. on failure publish the reason on [error] and throw the SDK exception (its
///    `seatError` getter gives the same [UTDSeatError]); after an unanswered
///    request also refresh the seats, since the result is unknown;
/// 4. after a take, make sure the user may really publish (re-assert, then
///    `permissions_pending`).
///
/// Every other action (request, invite, lock, remove, mute, ...) is one send:
/// the reason is published and the exception thrown, no repeat.
class UTDSeatActions {
  UTDSeatActions({
    UTDApi? api,
    String? roomName,
    UTDSeatTransport? transport,
    required ValueListenable<UTDConnectionState> connection,
    required Future<void> Function() syncSeats,
    required bool Function() isSeated,
    bool? Function()? canPublish,
    bool Function()? mutedOnPurpose,
    this.policy = const UTDSeatPolicy(),
    DateTime Function()? now,
    Random? random,
  }) : assert(transport != null || (api != null && roomName != null), 'pass a transport, or api and roomName'),
       _transport = transport ?? UTDApiSeatTransport(api!, roomName!),
       _connection = connection,
       _syncSeats = syncSeats,
       _isSeated = isSeated,
       _canPublish = canPublish,
       _mutedOnPurpose = mutedOnPurpose,
       _now = now ?? DateTime.now,
       _random = random;

  final UTDSeatTransport _transport;
  final ValueListenable<UTDConnectionState> _connection;
  final Future<void> Function() _syncSeats;
  final bool Function() _isSeated;

  /// Null result = no media session to ask (the publish check is skipped).
  final bool? Function()? _canPublish;
  final bool Function()? _mutedOnPurpose;
  final DateTime Function() _now;
  final Random? _random;

  /// Timing and counts; replaceable (tests).
  UTDSeatPolicy policy;

  /// Why the last action failed, or `permissions_pending` while a seated user
  /// cannot publish yet. Null otherwise. Cleared at the start of every action.
  final ValueNotifier<UTDSeatError?> error = ValueNotifier<UTDSeatError?>(null);

  bool _disposed = false;
  bool _reassertUnsupported = false;
  int _watchEpoch = 0;
  final Map<String, Future<Object?>> _inFlight = {};

  /// Stops the publish check of the last take (the user changed room). A new take / move / leave does it too.
  void cancelPublishWatch() => _watchEpoch++;

  void dispose() {
    _disposed = true;
    _watchEpoch++;
    error.dispose();
  }

  void _set(UTDSeatError? e) {
    if (!_disposed) error.value = e;
  }

  // ── take / leave / move ──

  /// Takes seat [index]. Returns the engine's answer (the synced `state`, and
  /// `permissions_pending` when the grant failed). Throws with a reason.
  ///
  /// [beforeSend] runs after the connection gate and before the request (the UIKit raises its permission
  /// dialogs there); returning false aborts quietly: no request, no error, and `take` returns null.
  Future<Map<String, dynamic>?> take(int index, {Future<bool> Function()? beforeSend}) {
    final asked = _leaveEpoch; // at the CALL: a leave made while this one waits for its turn cancels it
    return _single('take:$index', () => _take(index, beforeSend, asked)).then((v) => v as Map<String, dynamic>?);
  }

  Future<Map<String, dynamic>?> _take(int index, Future<bool> Function()? beforeSend, int asked) async {
    if (asked != _leaveEpoch) return null;
    _watchEpoch++;
    _set(null);
    try {
      await _awaitConnected();
      if (asked != _leaveEpoch) return null;
      if (beforeSend != null && (!await beforeSend() || _disposed || asked != _leaveEpoch)) return null;
      final key = utdNewIdempotencyKey(_random);
      final res = await _withRetry(
        (timeout) => _transport.takeSeat(index, idempotencyKey: key, timeout: timeout),
        // A repeat that meets "Already seated" means the FIRST send ran and its answer was lost, and an
        // engine without Idempotency-Key support now refuses the same take. The goal state is reached:
        // confirm it from the list before calling it a success.
        acceptAfterRepeat: (e) async {
          if (!_isAlreadySeatedRefusal(e)) return null;
          await _syncSeats();
          return _isSeated() ? <String, dynamic>{} : null;
        },
      );
      unawaited(_watchPublishPermission(engineSaysPending: res['permissions_pending'] == true));
      return res;
    } on UTDStreamException catch (e) {
      throw _fail(e);
    }
  }

  /// Leaves the seat. "Not seated" is the goal state, not a failure.
  ///
  /// Leaving is NOT queued behind a take / move: it goes at once and cancels one that is still waiting (for the
  /// connection, for the UIKit's permission dialog, or for its turn), so the user is never seated after asking to
  /// leave. A take / move already on the wire is not recalled; the leave that follows removes it.
  Future<void> leave() {
    _leaveEpoch++;
    return _leave();
  }

  /// Bumped by [leave]; a take / move that finds it changed gives up quietly.
  int _leaveEpoch = 0;

  Future<void> _leave() async {
    _watchEpoch++;
    _set(null);
    try {
      final key = utdNewIdempotencyKey(_random);
      await _withRetry((timeout) => _transport.leaveSeat(idempotencyKey: key, timeout: timeout));
    } on UTDStreamException catch (e) {
      // The server already has this user off the seats (a reconnect freed it, the reconciler, a second
      // tap). Resync so the grid catches up instead of failing a user who is already where they asked.
      if (e.statusCode == 404 && e.seatError.code == UTDSeatErrorCode.notSeated) {
        unawaited(_syncSeats());
        return;
      }
      throw _fail(e);
    }
  }

  /// Moves to [target] in one engine operation.
  Future<Map<String, dynamic>> move(int target) {
    final asked = _leaveEpoch;
    return _single('move:$target', () => _move(target, asked))
        .then((v) => (v ?? const <String, dynamic>{}) as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> _move(int target, int asked) async {
    if (asked != _leaveEpoch) return <String, dynamic>{};
    _watchEpoch++;
    _set(null);
    try {
      await _awaitConnected();
      if (asked != _leaveEpoch) return <String, dynamic>{};
      final key = utdNewIdempotencyKey(_random);
      return await _withRetry((timeout) => _transport.moveSeat(target, idempotencyKey: key, timeout: timeout));
    } on UTDStreamException catch (e) {
      // 409 "Already on this seat" is the goal state (a double tap, or a broadcast not applied yet);
      // "Seat is locked" / "Target seat was taken" are real refusals. The message tells them apart.
      // 404 "Not seated" is the same drift leave handles. Both no-ops resync.
      final isNoOp =
          (e.statusCode == 409 && e.message.toLowerCase().contains('already on this seat')) ||
          (e.statusCode == 404 && e.seatError.code == UTDSeatErrorCode.notSeated);
      if (isNoOp) {
        unawaited(_syncSeats());
        return <String, dynamic>{};
      }
      throw _fail(e);
    }
  }

  // ── one-send actions ──

  /// Runs a single-send action: publishes the reason on failure and rethrows.
  Future<T> run<T>(Future<T> Function() call) async {
    _set(null);
    try {
      return await call();
    } on UTDStreamException catch (e) {
      throw _fail(e);
    }
  }

  // ── internals ──

  /// The failure is published; the exception is returned for `throw`, so the
  /// caller's stack stays its own. An unanswered request leaves the seats in an
  /// unknown state: refresh them.
  UTDStreamException _fail(UTDStreamException e) {
    final reason = e.seatError;
    _set(reason);
    if (reason.code == UTDSeatErrorCode.timeout) unawaited(_syncSeats());
    return e;
  }

  Future<void> _tail = Future<void>.value();

  /// One identical action in flight is one request (a double tap). DIFFERENT seat actions never overlap: take 3
  /// and move 5 from one user would otherwise race on the engine; the second waits for the first to finish.
  Future<Object?> _single(String key, Future<Object?> Function() run) {
    final existing = _inFlight[key];
    if (existing != null) return existing;
    final before = _tail;
    final f = before.catchError((Object _) {}).then((_) => _disposed ? Future<Object?>.value(null) : run());
    _tail = f.catchError((Object _) => null);
    _inFlight[key] = f;
    f.whenComplete(() => _inFlight.remove(key)).ignore();
    return f;
  }

  /// The pre-connect gate for take / move. A seat taken before the media
  /// connection exists is a ghost: the engine seats the user but the grant to
  /// publish no-ops, and if the connect then fails nothing ever frees it.
  Future<void> _awaitConnected() async {
    final c = _connection;
    if (c.value == UTDConnectionState.connected) return;
    final transient = c.value == UTDConnectionState.connecting || c.value == UTDConnectionState.reconnecting;
    if (transient) {
      final done = Completer<void>();
      void on() {
        if ((c.value == UTDConnectionState.connected || c.value == UTDConnectionState.forceExit) && !done.isCompleted) {
          done.complete();
        }
      }

      c.addListener(on);
      try {
        await done.future.timeout(policy.connectWait);
        if (c.value == UTDConnectionState.connected) return;
      } on TimeoutException {
        // fall through to the reason
      } finally {
        c.removeListener(on);
      }
    }
    if (c.value == UTDConnectionState.connected) return;
    final stillTransient = c.value == UTDConnectionState.connecting || c.value == UTDConnectionState.reconnecting;
    throw UTDStreamException(
      stillTransient ? 'Still connecting to the room' : 'Not connected to the room',
      code: stillTransient ? UTDErrorCode.connecting : UTDErrorCode.notConnected,
    );
  }

  /// Sends [call] and, when it got no answer or a transient 5xx, sends it again
  /// (same closure, so the same key) after the policy's delays, inside the
  /// budget. A repeat's network timeout is cut to the time left. Any other
  /// error, or the last one, is rethrown.
  Future<Map<String, dynamic>> _withRetry(
    Future<Map<String, dynamic>> Function(Duration? timeout) call, {
    Future<Map<String, dynamic>?> Function(UTDStreamException e)? acceptAfterRepeat,
  }) async {
    final started = _now();
    var attempt = 0;
    while (true) {
      try {
        var timeout = policy.firstSendTimeout;
        if (attempt > 0) {
          var left = policy.retryBudget - _now().difference(started);
          if (left < const Duration(seconds: 1)) left = const Duration(seconds: 1);
          if (left < timeout) timeout = left;
        }
        return await call(timeout);
      } on UTDStreamException catch (e) {
        if (attempt > 0 && acceptAfterRepeat != null) {
          final accepted = await acceptAfterRepeat(e);
          if (accepted != null) return accepted;
        }
        final more = attempt < policy.retryDelays.length;
        final nextDelay = more ? policy.retryDelays[attempt] : Duration.zero;
        final inBudget = _now().difference(started) + nextDelay < policy.retryBudget;
        if (!more || !inBudget || !utdSeatRetryable(e) || _disposed) rethrow;
        attempt++;
        await Future<void>.delayed(nextDelay);
        if (_disposed) rethrow;
      }
    }
  }

  static bool _isAlreadySeatedRefusal(UTDStreamException e) {
    if (e.statusCode != 409) return false;
    if (e.engineCode == UTDSeatErrorCode.alreadySeated) return true;
    return e.message.trim().toLowerCase() == 'already seated';
  }

  /// After a take the engine accepted: make sure the media server really lets
  /// the local user publish. The engine writes that permission in a separate
  /// call that can fail (it then answers `permissions_pending: true`), and a
  /// seated user who cannot publish stays silent with nothing saying why.
  ///
  /// 1. wait up to [UTDSeatPolicy.publishGrace] (skipped when the engine already
  ///    said it is pending);
  /// 2. ask the engine to write it again, up to
  ///    [UTDSeatPolicy.reassertMaxAttempts] times, waiting
  ///    [UTDSeatPolicy.reassertWait] after each. An engine without the route is
  ///    remembered and not asked again;
  /// 3. still nothing: publish `permissions_pending` on [error], keep watching
  ///    for [UTDSeatPolicy.publishLateGrace] and clear it if the permission
  ///    arrives.
  ///
  /// A seat the host muted on purpose is granted without publish rights: that
  /// is not a failure and nothing is re-asserted or reported.
  Future<void> _watchPublishPermission({required bool engineSaysPending}) async {
    final epoch = ++_watchEpoch;
    bool stale() => _disposed || epoch != _watchEpoch;
    final probe = _canPublish;
    if (probe == null || probe() == null) return;
    bool muted() => _mutedOnPurpose?.call() ?? false;
    if (muted()) return;

    if (!engineSaysPending && await _waitCanPublish(policy.publishGrace, stale)) return;

    for (var attempt = 1; attempt <= policy.reassertMaxAttempts; attempt++) {
      if (stale()) return;
      if (probe() == true) return;
      if (_reassertUnsupported) break;
      try {
        await _transport.reassertSeat();
      } on UTDStreamException catch (e) {
        final status = e.statusCode;
        if (status == 404 || status == 405 || status == 501) {
          // An engine without the route answers 404/405/501 and nothing more: remember, stop asking. A 404
          // that carries the engine's own code is the route saying "not seated": nothing to repair.
          if (status != 404 || e.engineCode == null) _reassertUnsupported = true;
          break;
        }
      }
      if (await _waitCanPublish(policy.reassertWait, stale)) return;
    }

    if (stale()) return;
    if (probe() == true || muted()) return;
    _set(UTDSeatError.permissionsPending);
    if (await _waitCanPublish(policy.publishLateGrace, stale)) {
      if (!stale() && error.value?.code == UTDSeatErrorCode.permissionsPending) _set(null);
    }
  }

  Future<bool> _waitCanPublish(Duration timeout, bool Function() stale) async {
    final deadline = _now().add(timeout);
    while (true) {
      if (stale()) return false;
      if (_canPublish?.call() == true) return true;
      if (!_now().isBefore(deadline)) return false;
      await Future<void>.delayed(policy.publishPoll);
    }
  }
}
