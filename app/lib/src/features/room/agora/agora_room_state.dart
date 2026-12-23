import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:general/src/features/room/agora/agora_room_api.dart';

/// Satu sumber kebenaran untuk room suara berbasis Agora, dipakai oleh UI
/// room (tampilan UTD Stream) supaya tidak lagi membaca state dari kit UTD.
///
/// Data diambil dari modul server `Modules/AgoraRoom`:
///   POST agora-room/{id}/join  -> state + rtc (app_id, channel, uid, token)
///   GET  agora-room/{id}/state -> state terbaru
///
/// Server juga mem-broadcast perubahan kursi/admin ke channel Pusher
/// `private-room.{id}` (event `agora.room`). Bila [onRealtime] diberikan,
/// pemanggil dapat meneruskan payload event itu lewat [applyRealtime];
/// polling berkala tetap berjalan sebagai jaring pengaman.
class AgoraRoomState extends ChangeNotifier {
  AgoraRoomState(this._api, this.roomId, {this.userId = 0});

  final AgoraRoomApi _api;
  final int roomId;
  final int userId;

  /// Jeda polling state (ms). Cukup cepat untuk kursi/mute, cukup jarang
  /// supaya tidak membebani server.
  static const int pollIntervalMs = 3000;

  Map<String, dynamic> _state = <String, dynamic>{};
  List<Map<String, dynamic>> _seats = <Map<String, dynamic>>[];
  List<int> _admins = <int>[];
  Map<String, dynamic>? _rtc;
  bool _connecting = true;
  bool _seated = false;
  bool _owner = false;
  bool _admin = false;
  bool _muted = false;
  int _seatCount = 9;
  String? _error;
  Timer? _poll;
  bool _disposed = false;

  Map<String, dynamic> get state => _state;
  List<Map<String, dynamic>> get seats => _seats;
  List<int> get admins => _admins;
  Map<String, dynamic>? get rtc => _rtc;
  bool get connecting => _connecting;
  bool get seated => _seated;
  bool get owner => _owner;
  bool get admin => _admin;
  bool get muted => _muted;
  int get seatCount => _seatCount;
  String? get error => _error;

  Map<String, dynamic>? seatAt(int position) {
    for (final s in _seats) {
      if ((s['position'] as num?)?.toInt() == position) return s;
    }
    return null;
  }

  /// Masuk room: ambil state + kredensial RTC, lalu mulai polling.
  Future<void> join() async {
    _connecting = true;
    _error = null;
    _notify();
    try {
      final data = await _api.join(roomId);
      final rtc = data['rtc'];
      if (rtc is Map) _rtc = Map<String, dynamic>.from(rtc);
      _apply(data);
      _connecting = false;
      _startPolling();
    } catch (e) {
      _connecting = false;
      _error = 'Gagal menyambung ke room.\n$e';
    }
    _notify();
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(
      const Duration(milliseconds: pollIntervalMs),
      (_) => refresh(),
    );
  }

  /// Ambil state terbaru dari server (dipanggil polling dan setelah aksi).
  Future<void> refresh() async {
    if (_disposed) return;
    try {
      _apply(await _api.state(roomId));
      if (_error != null) {
        _error = null;
        _notify();
      }
    } catch (_) {
      // Gangguan sesaat: biarkan polling berikutnya mencoba lagi.
    }
  }

  /// Terapkan payload event Pusher `agora.room` (bila realtime dipakai).
  /// Payload memuat `seats` dan `admins`; field `me` tidak diikutkan event,
  /// jadi nilai lokal dipertahankan sampai [refresh] berikutnya.
  void applyRealtime(Map<String, dynamic> payload) {
    final seats = payload['seats'];
    final admins = payload['admins'];
    if (seats is! List && admins is! List) return;
    _apply(<String, dynamic>{
      'seats': seats,
      'admins': admins,
    }, keepMe: true);
    unawaited(refresh());
  }

  void _apply(Map<String, dynamic> data, {bool keepMe = false}) {
    if (_disposed || data.isEmpty) return;
    final room = data['room'];
    final me = data['me'];
    final seats = data['seats'];
    final admins = data['admins'];
    _state = <String, dynamic>{..._state, ...data};
    if (room is Map) {
      _seatCount = (room['seats'] as num?)?.toInt() ?? _seatCount;
    }
    if (me is Map && !keepMe) {
      _seated = me['seated'] == true;
      _owner = me['owner'] == true;
      _admin = me['admin'] == true;
    }
    if (seats is List) {
      _seats = seats
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      _seated = _seats.any((s) => (s['user_id'] as num?)?.toInt() == userId);
      for (final s in _seats) {
        if ((s['user_id'] as num?)?.toInt() == userId) {
          _muted = s['muted'] == true;
        }
      }
    }
    if (admins is List) {
      _admins = admins.whereType<num>().map((e) => e.toInt()).toList();
    }
    _notify();
  }

  // ---- Aksi kursi (diteruskan ke server, lalu state diperbarui) ----

  Future<void> takeSeat(int position) async {
    _apply(await _api.takeSeat(roomId, position));
  }

  Future<void> leaveSeat() async {
    _apply(await _api.leaveSeat(roomId));
  }

  Future<void> moveSeat(int position) async {
    _apply(await _api.moveSeat(roomId, position));
  }

  Future<void> muteUser(int targetId, {bool muted = true}) async {
    _apply(await _api.muteUser(roomId, targetId, muted: muted));
  }

  Future<void> kickUser(int targetId, {int seconds = 600}) async {
    _apply(await _api.kickUser(roomId, targetId, seconds: seconds));
  }

  Future<void> addAdmin(int targetId) async {
    _apply(await _api.addAdmin(roomId, targetId));
  }

  Future<void> removeAdmin(int targetId) async {
    _apply(await _api.removeAdmin(roomId, targetId));
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel();
    super.dispose();
  }
}
