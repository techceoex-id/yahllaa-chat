import 'dart:async';

import '../models.dart';

/// What happened to a token renewal. Delivered on [UTDTokenRenewal.events].
enum UTDTokenRenewalKind {
  /// A fresh token was minted and applied.
  renewed,

  /// A renewal attempt failed and another one is scheduled.
  retrying,

  /// The renewal chain gave up for now (a final refusal, or every retry
  /// failed). Raised once per chain. Unless the refusal was final the SDK keeps
  /// trying once a minute until the token expires, and again whenever the app
  /// returns to the foreground.
  failed,

  /// 30 seconds (or less, for a very short token) before the token expires and
  /// no fresh one is in hand.
  expiringSoon,

  /// The engine did not say how long the token lives, so the SDK renews on a
  /// conservative fallback ([UTDTokenRenewal.fallbackLifetime]). Have your
  /// backend pass `user_token_expires_in` through.
  lifetimeUnknown,
}

/// One renewal event: always says when the token in use expires.
class UTDTokenRenewalEvent {
  const UTDTokenRenewalEvent({
    required this.kind,
    this.attempt = 0,
    this.expiresAt,
    this.remaining,
    this.error,
  });

  final UTDTokenRenewalKind kind;

  /// Consecutive failed attempts so far (0 for [UTDTokenRenewalKind.renewed]).
  final int attempt;

  /// When the token that is in use expires, or null if its lifetime is unknown.
  final DateTime? expiresAt;

  /// Time left on it when the event was raised, or null if unknown.
  final Duration? remaining;

  /// The failure behind a [UTDTokenRenewalKind.retrying] / [UTDTokenRenewalKind.failed].
  final Object? error;

  @override
  String toString() => 'UTDTokenRenewalEvent($kind, attempt: $attempt, remaining: $remaining)';
}

/// How long before expiry the renewal starts for a token that lives
/// [lifetimeSeconds].
///
/// Normal tokens (2 minutes and longer): at 80% of the life, but never later
/// than 45 seconds before expiry, so a first failed attempt (the mint call
/// times out at 15 s) is reported with at least 30 seconds left. A token under
/// 2 minutes starts halfway; the 30-second warning is not promised for those.
Duration utdRenewalLead(int lifetimeSeconds) {
  if (lifetimeSeconds < 120) {
    return Duration(milliseconds: (lifetimeSeconds * 500).round());
  }
  final byFraction = (lifetimeSeconds * 200).round();
  return Duration(milliseconds: byFraction > 45000 ? byFraction : 45000);
}

/// Keeps the user token (the bearer of every privileged call) alive: renews it
/// ahead of expiry, retries a failed renewal with a backoff, and says out loud
/// when it cannot.
///
/// The mint it calls must be the LIGHT one (`/api/v1/auth/session`), never a
/// room join: a join claims the identity's single active session and can evict
/// another device.
///
/// Single-flight: concurrent [refreshNow] calls share one mint.
class UTDTokenRenewal {
  UTDTokenRenewal({
    required Future<UTDTokenResponse> Function() mint,
    required void Function(UTDTokenResponse token) onToken,
    this.retryInitialDelay = const Duration(seconds: 5),
    this.retryMaxDelay = const Duration(seconds: 60),
    this.maxRetries = 5,
    this.warnBefore = const Duration(seconds: 30),
    this.fallbackLifetime = const Duration(hours: 1),
    this.isTerminal,
    this.keepTrying = true,
    DateTime Function()? now,
  })  : _mint = mint,
        _onToken = onToken,
        _now = now ?? DateTime.now;

  final Future<UTDTokenResponse> Function() _mint;
  final void Function(UTDTokenResponse token) _onToken;
  /// What happens after more than [maxRetries] failures in a row. True (the SDK's default): `failed` is raised once
  /// and the renewal still tries once per [retryMaxDelay] until the token is gone. False: `failed` is raised once and
  /// the renewal stops; the next explicit [refreshNow] (a refused call) starts a new chain. The UIKit uses false.
  final bool keepTrying;

  /// Extra rule for a failure that waiting cannot fix (a host that owns its own errors, the UIKit). It is
  /// checked after the built-in ones (ban, forbidden, validation); true ends the chain at once.
  final bool Function(Object error)? isTerminal;

  final DateTime Function() _now;

  /// First retry wait; doubles per consecutive failure up to [retryMaxDelay].
  final Duration retryInitialDelay;
  final Duration retryMaxDelay;

  /// Consecutive failed renewals after which the chain reports
  /// [UTDTokenRenewalKind.failed] (and then keeps trying once per
  /// [retryMaxDelay]).
  final int maxRetries;

  /// How long before expiry [UTDTokenRenewalKind.expiringSoon] is raised.
  final Duration warnBefore;

  /// Lifetime assumed when the engine did not send one.
  final Duration fallbackLifetime;

  final StreamController<UTDTokenRenewalEvent> _events = StreamController<UTDTokenRenewalEvent>.broadcast();

  /// Renewal events. A broadcast stream; it is closed by [dispose].
  Stream<UTDTokenRenewalEvent> get events => _events.stream;

  Timer? _renewTimer;
  Timer? _retryTimer;
  Timer? _warnTimer;
  Future<UTDTokenResponse?>? _inFlight;
  DateTime? _expiresAt;
  Duration? _lifetime;
  int _failures = 0;
  bool _failedRaised = false;
  bool _terminal = false;
  bool _disposed = false;
  Object? _lastError;

  /// How many times the mint actually ran (the single-flight contract).
  int mintCount = 0;

  /// When the token in use expires, or null when unknown.
  DateTime? get expiresAt => _expiresAt;

  /// Whether this renewal was stopped for good.
  bool get isDisposed => _disposed;

  /// Whether a retry after a failed renewal is waiting to fire.
  bool get hasPendingRetry => _retryTimer?.isActive ?? false;

  /// Cancels every timer (the scheduled renewal, the retry, the expiry warning) without disposing: [refreshNow]
  /// still works. For a token whose lifetime the engine did not say, where nothing should be scheduled.
  void stop() => _cancelTimers();

  /// Arms the renewal for a token that was just obtained and lives
  /// [lifetimeSeconds]. Replaces any earlier schedule. A null or non-positive
  /// lifetime falls back to [fallbackLifetime] and raises
  /// [UTDTokenRenewalKind.lifetimeUnknown].
  void start(int? lifetimeSeconds) {
    _cancelTimers();
    _failures = 0;
    _failedRaised = false;
    _terminal = false;
    if (_disposed) return;
    var seconds = lifetimeSeconds;
    final unknown = seconds == null || seconds <= 0;
    if (unknown) seconds = fallbackLifetime.inSeconds;
    final life = Duration(seconds: seconds);
    _lifetime = life;
    _expiresAt = _now().add(life);
    if (unknown) _emit(UTDTokenRenewalKind.lifetimeUnknown);
    final lead = utdRenewalLead(seconds);
    _renewTimer = Timer(life - lead, () => unawaited(refreshNow()));
    final warnAt = life - warnBefore;
    if (warnAt > Duration.zero && !unknown) {
      _warnTimer = Timer(warnAt, _warn);
    }
  }

  void _warn() {
    if (_disposed) return;
    _emit(UTDTokenRenewalKind.expiringSoon, error: _lastError);
  }

  /// The app came back to the foreground. A Dart timer does not run while the
  /// process is suspended, so compare the wall clock: renew now when the token
  /// is inside its renewal window or a renewal was failing.
  void onResumed() {
    if (_disposed || _terminal) return;
    final at = _expiresAt;
    final life = _lifetime;
    if (at == null || life == null) return;
    final due = at.subtract(utdRenewalLead(life.inSeconds));
    if (!_now().isBefore(due) || _failures > 0) unawaited(refreshNow());
  }

  /// Renews now. Never throws: a failure is an event, not a second exception on
  /// top of whatever made the caller ask.
  Future<UTDTokenResponse?> refreshNow() {
    if (_disposed) return Future.value(null);
    return _inFlight ??= _run();
  }

  Future<UTDTokenResponse?> _run() async {
    try {
      mintCount++;
      final token = await Future.sync(_mint);
      if (_disposed) return null;
      _lastError = null;
      _onToken(token);
      start(token.userTokenExpiresIn);
      _emit(UTDTokenRenewalKind.renewed);
      return token;
    } catch (e) {
      _lastError = e;
      _onFailure(e);
      return null;
    } finally {
      _inFlight = null;
    }
  }

  void _onFailure(Object error) {
    if (_disposed) return;
    _failures++;
    final terminal = error is UTDBannedException ||
        (error is UTDStreamException &&
            (error.code == UTDErrorCode.forbidden || error.code == UTDErrorCode.validation)) ||
        (isTerminal?.call(error) ?? false);
    if (terminal) {
      _terminal = true;
      _retryTimer?.cancel();
      _raiseFailed(error);
      return;
    }
    if (_failures > maxRetries) {
      _raiseFailed(error);
      // Not final: keep trying once per retryMaxDelay until the token is gone.
      _retryTimer?.cancel();
      _retryTimer = null;
      if (keepTrying) _retryTimer = Timer(retryMaxDelay, () => unawaited(refreshNow()));
      return;
    }
    _emit(UTDTokenRenewalKind.retrying, error: error);
    final ms = retryInitialDelay.inMilliseconds * (1 << (_failures - 1));
    final wait = ms >= retryMaxDelay.inMilliseconds ? retryMaxDelay : Duration(milliseconds: ms);
    _retryTimer?.cancel();
    _retryTimer = Timer(wait, () => unawaited(refreshNow()));
  }

  void _raiseFailed(Object error) {
    if (_failedRaised) return;
    _failedRaised = true;
    _emit(UTDTokenRenewalKind.failed, error: error);
  }

  void _emit(UTDTokenRenewalKind kind, {Object? error}) {
    if (_events.isClosed) return;
    final at = _expiresAt;
    _events.add(
      UTDTokenRenewalEvent(
        kind: kind,
        attempt: kind == UTDTokenRenewalKind.renewed ? 0 : _failures,
        expiresAt: at,
        remaining: at?.difference(_now()),
        error: error,
      ),
    );
  }

  void _cancelTimers() {
    _renewTimer?.cancel();
    _retryTimer?.cancel();
    _warnTimer?.cancel();
    _renewTimer = _retryTimer = _warnTimer = null;
  }

  /// Stops for good: no timer survives, no mint runs again. Called when the
  /// session ends (leave, force-exit, dispose): a stopped session must never
  /// mint, a mint from a removed device can evict the user's live one.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _cancelTimers();
    unawaited(_events.close());
  }
}
