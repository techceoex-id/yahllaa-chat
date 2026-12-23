import 'dart:async';

import 'package:flutter/foundation.dart';

/// Tiered reconnection policy: on a transport drop, a short outage (< 15s) only
/// needs a light state re-sync; a longer one needs a full re-sync. The session
/// is abandoned via [onForceExit] only after [giveUpAfter] (default: the end of
/// the published reconnection table, 20 minutes; see [UTDReconnectSchedule]).
/// Until 0.4.0 this was 60 seconds.
///
/// Headless: the callbacks are supplied by the owning session, which knows how
/// to re-read its own state (seats vs stage).
class UTDReconnectionHandler {
  UTDReconnectionHandler({
    required this.onLightSync,
    required this.onFullSync,
    required this.onForceExit,
    DateTime Function()? now,
    this.giveUpAfter = const Duration(minutes: 20),
  }) : _now = now ?? DateTime.now;

  /// How long an outage may last before [onForceExit] fires.
  /// Replaceable while the room lives (the host app may change its schedule); read when an outage opens.
  Duration giveUpAfter;

  /// Clock source (injectable for deterministic tests).
  final DateTime Function() _now;

  /// Re-read just the cheap, high-churn state (e.g. the seat map).
  final Future<void> Function() onLightSync;

  /// Re-read the full room state (metadata + REST fallback).
  final Future<void> Function() onFullSync;

  /// Give up — the outage exceeded the recovery window.
  final VoidCallback onForceExit;

  DateTime? _disconnectedAt;
  Timer? _exitTimer;

  static const Duration _lightThreshold = Duration(seconds: 15);

  /// Call when the transport drops / starts reconnecting. A flap
  /// (reconnecting -> dropped -> reconnecting) does NOT restart the clock: the
  /// give-up time counts from the FIRST drop of this outage, so a flapping link
  /// cannot keep a dead session alive forever.
  void onDisconnected() {
    if (_disconnectedAt != null) return;
    _exitTimer?.cancel();
    _disconnectedAt = _now();
    _exitTimer = Timer(giveUpAfter, () {
      onForceExit();
      _reset();
    });
  }

  /// Call when the transport reconnects. Chooses light vs full sync by how long
  /// the outage lasted; past the full window it force-exits instead.
  Future<void> onReconnected() async {
    _exitTimer?.cancel();
    _exitTimer = null;
    final at = _disconnectedAt;
    if (at == null) return;
    _disconnectedAt = null;

    final elapsed = _now().difference(at);
    if (elapsed < _lightThreshold) {
      await onLightSync();
    } else if (elapsed < giveUpAfter) {
      await onFullSync();
    } else {
      onForceExit();
    }
  }

  /// Ends the outage being timed WITHOUT a sync (a blip too short to have lost anything).
  void clearOutage() => _reset();

  /// Whether an outage is being timed.
  bool get isOutageOpen => _disconnectedAt != null;

  /// When the current outage began, or null.
  DateTime? get disconnectedAt => _disconnectedAt;

  void _reset() {
    _disconnectedAt = null;
    _exitTimer?.cancel();
    _exitTimer = null;
  }

  /// Cancel any pending force-exit timer.
  void dispose() => _reset();
}
