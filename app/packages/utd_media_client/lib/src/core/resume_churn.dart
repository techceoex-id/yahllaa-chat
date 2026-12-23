/// Decides when a *resume* has stopped being worth attempting and the connection
/// must be rebuilt instead.
///
/// 🔴 Why this exists. A resume can succeed at the signalling layer and still leave
/// the media path dead. On success the engine calls `clearPendingReconnect()`, which
/// zeroes `reconnectAttempts` — and `defaultRetryDelaysInMs[0]` is **0 ms**. So the
/// next peer-connection failure retries instantly, with the counter back at zero, and
/// the escalation to `restartConnection()` is never reached. The loop is unbounded by
/// construction: the backoff cannot grow, because nothing is ever counted as a
/// failure.
///
/// Measured on a live room (2026-09-22, Samsung SM-A175F): **263 successful `resume`
/// round-trips in four minutes — one every 0.88 s** — all carrying
/// `RR_SUBSCRIBER_FAILED`, for four solid minutes, until the user gave up and closed
/// the room by hand. Audio dropped on every cycle. The session recovered the instant a
/// *new* connection replaced it, which is the fix this class forces automatically.
///
/// The rule: a resume is only proof of recovery if it HOLDS. A resume followed by
/// another failure inside [churnWindow] did not hold; [maxChurn] of those in a row
/// mean resuming is not the answer for this session, and the next attempt is a full
/// reconnect.
///
/// Time is injected so the behaviour is testable without waiting on a wall clock.
class ResumeChurnTracker {
  ResumeChurnTracker({DateTime Function()? now}) : _now = now ?? DateTime.timestamp;

  /// A resume that fails again within this window did not recover the session.
  /// Comfortably longer than the ~0.9 s observed cycle, short enough that a genuine
  /// recovery followed by an unrelated drop minutes later is not blamed on it.
  static const churnWindow = Duration(seconds: 10);

  /// Consecutive non-holding resumes tolerated before forcing a full reconnect.
  /// Three costs ~3 s in the bad case and leaves room for a single transient blip
  /// to be resumed away, which is what resume is for.
  static const maxChurn = 3;

  final DateTime Function() _now;

  DateTime? _lastResumeAt;
  int _churn = 0;

  /// Consecutive resumes that failed again inside [churnWindow].
  int get churn => _churn;

  /// Record that a resume just completed. Provisional — [failedAgain] judges it.
  void resumed() => _lastResumeAt = _now();

  /// Forget the history. Call after a full reconnect: a rebuilt connection is a
  /// clean slate and must not be judged against the churn that forced it.
  void reset() {
    _lastResumeAt = null;
    _churn = 0;
  }

  /// Call on every reconnect entry. Returns true when resuming has demonstrably
  /// stopped working and the caller must force a full reconnect.
  ///
  /// Returning true also clears the history: the forced reconnect is the response to
  /// this streak, and the streak must not fire a second time on the next failure.
  bool failedAgain() {
    final last = _lastResumeAt;
    if (last == null || _now().difference(last) >= churnWindow) {
      // Either no resume to judge, or the last one held long enough to count as a
      // real recovery — an unrelated failure later starts from zero.
      _churn = 0;
      return false;
    }
    _churn++;
    if (_churn < maxChurn) return false;
    reset();
    return true;
  }
}
