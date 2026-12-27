import 'package:flutter/foundation.dart';

/// Variabel global Lucky Box untuk banner Super Box yang sedang tampil di room (dipakai slot banner room).
class LuckyBoxVariables {
  const LuckyBoxVariables._();

  /// Daftar banner yang aktif (id banner).
  static final List<String> activeBanners = <String>[];

  /// Posisi tiap banner di daftar.
  static final Map<String, int> bannerIndexMap = <String, int>{};

  /// Dinaikkan setiap daftar banner berubah supaya widget banner menggambar ulang.
  static final ValueNotifier<int> activeBannersNotifier = ValueNotifier<int>(0);
}
