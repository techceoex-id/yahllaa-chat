import 'dart:convert';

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

  // Developer settings dari panel (Lucky Box settings): banner terbang.
  static bool bannerEnabled = true;
  static int bannerEnterMs = 1200;
  static int bannerHoldMs = 3000;
  static int bannerExitMs = 1200;
  static String bannerSvgaUrl = '';
  static Map<String, dynamic> bannerExtra = <String, dynamic>{};

  static int get bannerTotalMs => bannerEnterMs + bannerHoldMs + bannerExitMs;

  /// Angka dari extra data panel; nilai key/value disimpan sebagai teks, jadi "326" juga dibaca sebagai angka.
  static double? bannerExtraNumber(String key) {
    final raw = bannerExtra[key];
    if (raw is num) return raw.toDouble();
    if (raw is String) return double.tryParse(raw.trim());
    return null;
  }

  static void applySettings(Map<String, dynamic>? settings) {
    if (settings == null) return;
    if (settings['banner_enabled'] != null) {
      final value = settings['banner_enabled'];
      bannerEnabled = value == true || (value is num && value.toInt() == 1) || value.toString() == '1';
    }
    bannerEnterMs = _intInRange(settings['banner_enter_ms'], bannerEnterMs, 200, 5000);
    bannerHoldMs = _intInRange(settings['banner_hold_ms'], bannerHoldMs, 0, 15000);
    bannerExitMs = _intInRange(settings['banner_exit_ms'], bannerExitMs, 200, 5000);
    final rawExtra = settings['banner_extra'];
    if (rawExtra is Map) {
      bannerExtra = Map<String, dynamic>.from(rawExtra);
    } else if (rawExtra is String && rawExtra.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawExtra);
        if (decoded is Map) bannerExtra = Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    final rawUrl = settings['banner_svga_url'];
    final rawPath = settings['banner_svga'];
    if (rawUrl is String && rawUrl.trim().isNotEmpty) {
      bannerSvgaUrl = rawUrl.trim();
    } else if (rawPath is String && rawPath.trim().isNotEmpty) {
      bannerSvgaUrl = rawPath.trim();
    } else if (settings.containsKey('banner_svga_url') || settings.containsKey('banner_svga')) {
      bannerSvgaUrl = '';
    }
  }

  static int _intInRange(dynamic raw, int fallback, int min, int max) {
    final value = raw is num ? raw.toInt() : int.tryParse('${raw ?? ''}');
    if (value == null) return fallback;
    return value < min ? min : (value > max ? max : value);
  }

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
