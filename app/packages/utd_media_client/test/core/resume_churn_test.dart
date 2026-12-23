import 'package:flutter_test/flutter_test.dart';
import 'package:utd_media_client/src/core/resume_churn.dart';

/// The bug this guards against, measured on a live room (2026-09-22):
///
/// A subscriber peer connection failed and never came back. Every `resume` the
/// client sent SUCCEEDED at the signalling layer, so the engine called
/// `clearPendingReconnect()` and zeroed `reconnectAttempts` — and
/// `defaultRetryDelaysInMs[0]` is 0 ms. The next failure therefore retried
/// instantly, from a zeroed counter, so the backoff never grew and the escalation
/// to a full reconnect was unreachable. The server logged **263 successful resumes
/// in four minutes, one every 0.88 s**, all `RR_SUBSCRIBER_FAILED`, until the user
/// closed the room. Audio dropped on every cycle.
///
/// The invariant these tests hold: a resume only counts as recovery if it HOLDS.
void main() {
  late DateTime clock;
  ResumeChurnTracker tracker() => ResumeChurnTracker(now: () => clock);

  setUp(() => clock = DateTime.utc(2026, 9, 22, 4, 27));

  void advance(Duration d) => clock = clock.add(d);

  test('a failure with no prior resume is not churn', () {
    final t = tracker();
    expect(t.failedAgain(), isFalse);
    expect(t.churn, 0);
  });

  test('the field case: resumes failing ~0.9s apart force a full reconnect', () {
    final t = tracker();
    var forced = false;
    // Replay the observed cadence. Without the tracker this ran 263 times.
    for (var i = 0; i < 10 && !forced; i++) {
      t.resumed();
      advance(const Duration(milliseconds: 880));
      forced = t.failedAgain();
    }
    expect(forced, isTrue, reason: 'the loop must terminate, not run forever');
    expect(t.churn, 0, reason: 'forcing a reconnect clears the streak it answered');
  });

  test('it takes exactly maxChurn non-holding resumes — not fewer', () {
    final t = tracker();
    for (var i = 1; i < ResumeChurnTracker.maxChurn; i++) {
      t.resumed();
      advance(const Duration(seconds: 1));
      expect(t.failedAgain(), isFalse, reason: 'must tolerate a transient blip');
    }
    t.resumed();
    advance(const Duration(seconds: 1));
    expect(t.failedAgain(), isTrue);
  });

  test('a resume that HOLDS resets the streak — a later drop is unrelated', () {
    final t = tracker();
    // Two bad ones, then one that survives well past the window.
    for (var i = 0; i < 2; i++) {
      t.resumed();
      advance(const Duration(seconds: 1));
      t.failedAgain();
    }
    expect(t.churn, 2);

    t.resumed();
    advance(ResumeChurnTracker.churnWindow + const Duration(seconds: 1));
    expect(t.failedAgain(), isFalse);
    expect(t.churn, 0, reason: 'the session recovered; history must not carry over');
  });

  test('a full reconnect clears the history that forced it', () {
    final t = tracker();
    t.resumed();
    advance(const Duration(seconds: 1));
    t.failedAgain();
    expect(t.churn, 1);

    t.reset();
    expect(t.churn, 0);
    // The rebuilt connection is judged from scratch: one failure is not a streak.
    advance(const Duration(seconds: 1));
    expect(t.failedAgain(), isFalse);
  });

  test('failures with no resume in between never accumulate churn', () {
    final t = tracker();
    // Repeated failures while nothing is resuming (e.g. full reconnects failing)
    // must not be mistaken for resume churn.
    for (var i = 0; i < 20; i++) {
      advance(const Duration(milliseconds: 500));
      expect(t.failedAgain(), isFalse);
    }
    expect(t.churn, 0);
  });
}
