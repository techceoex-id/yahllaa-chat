import 'package:flutter/foundation.dart';

/// Kotak Lucky Box yang sedang tampil di tiap voice room: diisi dari payload extra-data room
/// (`data.boxes`) dan dari frame room (`showluckybox`, `winnerLuckyBox`, `hideluckybox`, `bannerSuperBox`).
class LuckyBoxRoomState {
  LuckyBoxRoomState._();

  static final LuckyBoxRoomState instance = LuckyBoxRoomState._();

  /// room id -> daftar kotak aktif di room itu.
  final ValueNotifier<Map<String, List<Map<String, dynamic>>>> rooms =
      ValueNotifier<Map<String, List<Map<String, dynamic>>>>(<String, List<Map<String, dynamic>>>{});

  /// Room yang sedang dibuka; frame room tidak membawa room id sehingga handler memakai ini.
  String? activeRoomId;

  static int asInt(dynamic value, [int fallback = 0]) {
    if (value is num) return value.toInt();
    if (value == null) return fallback;
    return int.tryParse(value.toString()) ?? fallback;
  }

  static int? venueIdOf(Map<String, dynamic> box) {
    final raw = box['venue_id'];
    if (raw == null) return null;
    if (raw is num) return raw.toInt();
    final text = raw.toString();
    if (text.isEmpty) return null;
    return int.tryParse(text);
  }

  /// Kotak bisa diklaim langsung sejak dikirim (tidak ada hitung mundur tunggu).
  static int claimAtOf(Map<String, dynamic> box) {
    final raw = asInt(box['start_at']);
    return raw > 0 ? raw : asInt(box['claim_at']);
  }

  static bool isClaimable(Map<String, dynamic> box, int nowSeconds) {
    if (!isActive(box, nowSeconds)) return false;
    if (box['is_owner'] == true || box['is_joined'] == true) return false;
    if (asInt(box['not_used_num'], 1) <= 0) return false;
    return true;
  }

  static int senderIdOf(Map<String, dynamic> box) {
    final sender = box['sender'] is Map ? Map<String, dynamic>.from(box['sender'] as Map) : const <String, dynamic>{};
    return asInt(sender['id']);
  }

  /// Kotak masih tampil di room sampai masa 5 menitnya habis, meskipun semua bagian sudah diklaim.
  static bool isActive(Map<String, dynamic> box, int nowSeconds) {
    if (box['is_closed'] == true) return false;
    final endAt = asInt(box['end_at']);
    if (endAt > 0 && endAt <= nowSeconds) return false;
    return true;
  }

  void setActiveRoom(String roomId) => activeRoomId = roomId;

  void clearActiveRoom(String roomId) {
    if (activeRoomId == roomId) activeRoomId = null;
  }

  List<Map<String, dynamic>> boxesFor(String roomId) => rooms.value[roomId] ?? const <Map<String, dynamic>>[];

  /// Ganti daftar kotak room dari extra-data/refresh. Kotak global (venue_id null) yang masuk lewat frame
  /// dipertahankan karena extra-data room hanya berisi kotak milik room itu sendiri.
  void setRoomBoxes(String roomId, Iterable<Map> boxes) {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final map = Map<String, List<Map<String, dynamic>>>.from(rooms.value);
    final byId = <int, Map<String, dynamic>>{};

    for (final existing in map[roomId] ?? const <Map<String, dynamic>>[]) {
      if (venueIdOf(existing) == null && isActive(existing, now)) {
        byId[asInt(existing['id'])] = existing;
      }
    }
    for (final raw in boxes) {
      final box = Map<String, dynamic>.from(raw);
      final id = asInt(box['id']);
      if (id > 0 && isActive(box, now)) byId[id] = box;
    }

    map[roomId] = byId.values.toList();
    rooms.value = map;
  }

  void upsertBox(String roomId, Map box) {
    final data = Map<String, dynamic>.from(box);
    final id = asInt(data['id']);
    if (id <= 0) return;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final map = Map<String, List<Map<String, dynamic>>>.from(rooms.value);
    final list = List<Map<String, dynamic>>.from(map[roomId] ?? const <Map<String, dynamic>>[])
      ..removeWhere((e) => asInt(e['id']) == id);
    if (isActive(data, now)) list.add(data);
    map[roomId] = list;
    rooms.value = map;
  }

  void removeBox(String roomId, int boxId) {
    final map = Map<String, List<Map<String, dynamic>>>.from(rooms.value);
    final current = map[roomId];
    if (current == null) return;
    map[roomId] = current.where((e) => asInt(e['id']) != boxId).toList();
    rooms.value = map;
  }

  void clearRoom(String roomId) {
    if (!rooms.value.containsKey(roomId)) return;
    final map = Map<String, List<Map<String, dynamic>>>.from(rooms.value)..remove(roomId);
    rooms.value = map;
  }
}
