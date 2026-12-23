import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// The type of the device's network, in the vocabulary the engine's connection telemetry uses: `wifi`, `cellular`, `ethernet`, `other`,
/// `none`. When several links are up, the one the traffic most likely takes wins (Wi-Fi, then Ethernet, then cellular).
String utdmNetworkTypeOf(List<ConnectivityResult> results) {
  if (results.isEmpty || (results.length == 1 && results.single == ConnectivityResult.none)) return 'none';
  if (results.contains(ConnectivityResult.wifi)) return 'wifi';
  if (results.contains(ConnectivityResult.ethernet)) return 'ethernet';
  if (results.contains(ConnectivityResult.mobile)) return 'cellular';
  return 'other';
}

/// What the device knows about its network, for telemetry: the current type, and whether the type changed recently. It reads the same
/// connectivity events the media engine uses to decide when a reconnect may start; it adds no permission and no polling.
///
/// Call [ensureStarted] once (the SDK does it when a session starts); [type] is null until the first answer.
class UtdmNetwork {
  UtdmNetwork._();

  static String? _type;
  static DateTime? _changedAt;
  static StreamSubscription<List<ConnectivityResult>>? _sub;
  static DateTime Function() _now = DateTime.now;

  /// `wifi` | `cellular` | `ethernet` | `other` | `none`, or null before the first reading (and on a platform without the plugin).
  static String? get type => _type;

  /// Whether the type changed within [window] (the engine's `net_changed` is "in the last 30 s").
  static bool changedWithin([Duration window = const Duration(seconds: 30)]) {
    final at = _changedAt;
    return at != null && _now().difference(at) <= window;
  }

  /// Starts reading. Safe to call any number of times; a failure (no plugin) leaves [type] null.
  static Future<void> ensureStarted() async {
    if (_sub != null) return;
    try {
      _note(await Connectivity().checkConnectivity(), first: true);
      _sub = Connectivity().onConnectivityChanged.listen((r) => _note(r));
    } catch (_) {
      /* no plugin (a unit test, a headless run): the type stays unknown */
    }
  }

  static void _note(List<ConnectivityResult> results, {bool first = false}) {
    final next = utdmNetworkTypeOf(results);
    if (_type != null && _type != next && !first) _changedAt = _now();
    _type = next;
  }

  @visibleForTesting
  static void debugNote(List<ConnectivityResult> results, {DateTime Function()? now}) {
    if (now != null) _now = now;
    _note(results);
  }

  @visibleForTesting
  static void debugReset() {
    unawaited(_sub?.cancel());
    _sub = null;
    _type = null;
    _changedAt = null;
    _now = DateTime.now;
  }
}
