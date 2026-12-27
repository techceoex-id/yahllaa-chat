import 'package:flutter/foundation.dart';

/// Sinyal dari frame room Lucky Box ke halaman arena: setiap frame masuk menaikkan [tick] sehingga halaman memuat ulang daftar kotak.
class LuckyBoxEvents {
  const LuckyBoxEvents._();

  static final ValueNotifier<int> tick = ValueNotifier<int>(0);

  static void ping() => tick.value = tick.value + 1;
}
