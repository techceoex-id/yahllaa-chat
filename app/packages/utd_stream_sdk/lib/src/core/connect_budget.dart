/// The time budget of one dial of the media engine, in one place.
///
/// Measured on live joins: a healthy dial finishes each phase in well under a second on a warm edge, so the FIRST attempt
/// gives up its signal phase at 4 s and the retry (which keeps the full budget, for slow-but-alive networks) starts 3 s
/// earlier. Not raced against a second dial: both would carry the same identity, and the engine closes the older
/// participant of an identity when a newer one joins, so a late winner could evict the dial that had already won.
class UTDConnectBudget {
  const UTDConnectBudget._();

  /// Retries after the first attempt (3 attempts in all).
  static const int maxRetries = 2;

  /// Signal budget (WS dial, join response) of the first attempt.
  static const Duration firstSignalTimeout = Duration(seconds: 4);

  /// Signal budget of every retry.
  static const Duration signalTimeout = Duration(seconds: 7);

  /// Signal budget of attempt [attempt] (0-based).
  static Duration signalTimeoutFor(int attempt) => attempt == 0 ? firstSignalTimeout : signalTimeout;

  /// A deadlock BACKSTOP for one attempt, not the failure pacer: it must exceed the worst-case sum of the internal phases
  /// (signal + join + peer-connection, up to about 21 s), or a slow-but-progressing join is aborted mid-ICE.
  static const Duration connectTimeout = Duration(seconds: 25);
}
