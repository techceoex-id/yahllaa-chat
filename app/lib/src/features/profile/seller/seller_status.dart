import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:general/src/core/index.dart';
import 'package:general/src/core/constants/end_points.dart';

/// Whether the signed-in user is a coin seller, and the stock the panel gave
/// them. The seller row of the profile menu appears only for a seller, so the
/// answer is fetched once and shared: [ensure] is cheap after the first load.
class SellerStatus extends ChangeNotifier {
  SellerStatus._();

  static final SellerStatus instance = SellerStatus._();

  bool _isSeller = false;
  bool _loaded = false;
  bool _loading = false;
  int _stock = 0;
  int _limit = 0;
  int _failures = 0;
  Timer? _retryTimer;

  bool get isSeller => _isSeller;
  bool get loaded => _loaded;
  bool get loading => _loading;
  int get stock => _stock;
  int get limit => _limit;

  /// Fetches the status the first time; later calls do nothing (use [refresh]).
  Future<void> ensure() async {
    if (_loaded || _loading) return;
    await refresh();
  }

  Future<void> refresh() async {
    if (_loading) return;
    _loading = true;
    try {
      final response = await di<DioFactory>().get('${EndPoints.baseURL}/seller/status');
      final data = response.data;
      if (data is Map) {
        final seller = data['seller'];
        _isSeller = seller == 1 || seller == true || seller == '1';
        _stock = int.tryParse('${data['stock'] ?? 0}') ?? 0;
        _limit = int.tryParse('${data['limit'] ?? 0}') ?? 0;
        _loaded = true;
        _failures = 0;
        _retryTimer?.cancel();
        _retryTimer = null;
      } else if (!_loaded) {
        _scheduleRetry();
      }
    } catch (_) {
      // A temporary failure must not mark the status as loaded: otherwise the
      // seller row stays hidden until the app restarts. Keep any previous
      // successful state and retry until the first answer arrives.
      if (!_loaded) _scheduleRetry();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  void _scheduleRetry() {
    _failures++;
    _retryTimer?.cancel();
    final seconds = _failures < 3 ? 3 : 15;
    _retryTimer = Timer(Duration(seconds: seconds), () {
      _retryTimer = null;
      ensure();
    });
  }

  /// Forgets what was loaded (sign out): the next [ensure] asks again.
  void clear() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _failures = 0;
    _loading = false;
    _isSeller = false;
    _loaded = false;
    _stock = 0;
    _limit = 0;
    notifyListeners();
  }
}
