import 'package:flutter/foundation.dart';

/// Variabel global Lucky Box untuk banner yang sedang tampil di room (dipakai slot banner room).
class LuckyBoxVariables {
  const LuckyBoxVariables._();

  /// Daftar banner yang aktif (id banner).
  static final List<String> activeBanners = <String>[];

  /// Posisi tiap banner di daftar.
  static final Map<String, int> bannerIndexMap = <String, int>{};

  /// Data payload tiap banner (box/sender/winners) supaya banner terbang bisa menggambar isinya.
  static final Map<String, Map<String, dynamic>> bannerData = <String, Map<String, dynamic>>{};

  /// Batas waktu banner (detik epoch) agar banner lama tidak tampil lagi saat room dibuka.
  static final Map<String, int> bannerExpiresAt = <String, int>{};

  /// Dinaikkan setiap daftar banner berubah supaya widget banner menggambar ulang.
  static final ValueNotifier<int> activeBannersNotifier = ValueNotifier<int>(0);

  static void showBanner(String id, Map<String, dynamic> data, {int seconds = 10}) {
    bannerData[id] = Map<String, dynamic>.from(data);
    bannerExpiresAt[id] = DateTime.now().millisecondsSinceEpoch ~/ 1000 + seconds;
    if (!activeBanners.contains(id)) activeBanners.add(id);
    bannerIndexMap.clear();
    for (var i = 0; i < activeBanners.length; i++) {
      bannerIndexMap[activeBanners[i]] = i;
    }
    activeBannersNotifier.value = activeBannersNotifier.value + 1;
  }

  static void removeBanner(String id) {
    final changed = activeBanners.remove(id);
    bannerData.remove(id);
    bannerExpiresAt.remove(id);
    if (!changed && !bannerData.containsKey(id)) return;
    bannerIndexMap.clear();
    for (var i = 0; i < activeBanners.length; i++) {
      bannerIndexMap[activeBanners[i]] = i;
    }
    activeBannersNotifier.value = activeBannersNotifier.value + 1;
  }
}
