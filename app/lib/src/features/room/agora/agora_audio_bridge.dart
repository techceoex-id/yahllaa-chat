import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:general/src/core/network/api_client.dart';
import 'package:general/src/core/utils/permission_request.dart';
import 'package:general/src/features/room/agora/agora_room_engine.dart';
import 'package:permission_handler/permission_handler.dart';

/// Menyalakan suara lewat Agora di bawah layar room asli (kit UTD).
/// Tampilan, kursi, dan panel tidak disentuh: data kursi tetap dari API app,
/// hanya jalur audionya yang pindah ke Agora.
class AgoraAudioBridge {
  AgoraAudioBridge({required this.roomId, required this.userId, this.onReady});

  /// Dipanggil setelah kanal Agora benar-benar tersambung: room baru boleh
  /// dianggap siap (efek masuk dan isi room muncul sesudahnya).
  final void Function()? onReady;

  final int roomId;
  final int userId;

  final AgoraRoomEngine _engine = AgoraRoomEngine();
  final ApiClient _client = ApiClient();

  Timer? _poll;
  Map<String, dynamic>? _rtc;
  bool _started = false;
  bool _publishing = false;
  bool _muted = false;
  bool _disposed = false;
  int _retry = 0;

  String get _host => 'https://api.yahllaachat.my.id/api/agora-room/$roomId';

  Future<Map<String, dynamic>> _post(String suffix,
      [Map<String, dynamic>? body]) async {
    final result = await _client.post('$_host$suffix',
        data: body ?? const <String, dynamic>{});
    Map<String, dynamic>? out;
    Object? err;
    result.fold((l) => err = l, (r) {
      final data = r.data;
      if (data is Map && data['data'] is Map) {
        out = Map<String, dynamic>.from(data['data'] as Map);
      } else {
        out = <String, dynamic>{};
      }
    });
    if (out != null) return out!;
    throw Exception('$err');
  }

  Future<void> start() async {
    // DIAGNOSTIK: saat masuk room hanya token yang diambil. Mesin native
    // tidak dibuat sama sekali, supaya jelas apakah mesin yang menjatuhkan app.
    try {
      final data = await _post('/join');
      final rtc = data['rtc'];
      if (rtc is Map) _rtc = Map<String, dynamic>.from(rtc);
      _poll = Timer.periodic(const Duration(seconds: 4), (_) => _sync());
    } catch (_) {}
  }

  /// Mesin dibuat hanya saat benar-benar dibutuhkan (duduk di kursi).
  Future<bool> _ensureEngine({required bool publish}) async {
    if (_started) return true;
    final rtc = _rtc;
    if (rtc == null) return false;
    final mic = await PermissionRequest.ask(Permission.microphone);
    if (!mic.isGranted) return false;
    try {
      await _engine.start(
        appId: '${rtc['app_id']}',
        channel: '${rtc['channel']}',
        token: '${rtc['token']}',
        uid: userId,
        publish: publish,
      );
      _started = true;
      onReady?.call();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Duduk di kursi lewat API app. Mesin Agora baru dibuat di sini, bukan
  /// saat masuk room, karena pembuatan mesin itulah yang menjatuhkan app.
  bool _seatBusy = false;
  bool? _lastMuted;

  Future<void> takeSeat(int position) async {
    // Ketukan beruntun (atau pindah kursi saat polling jalan) tidak boleh
    // menumpuk panggilan ke mesin native: satu per satu saja.
    if (_seatBusy) return;
    _seatBusy = true;
    try {
      final alreadyOn = _publishing && _started;
      await _post('/seat/take', {'position': position});
      if (alreadyOn) {
        // Pindah kursi: kanal dan mic Agora tetap jalan, hanya kursi di API
        // yang berubah. Mesin tidak disentuh sama sekali.
        await _refreshSeatsOnly();
      } else if (await _ensureEngine(publish: true)) {
        _publishing = true;
        await _sync();
      }
    } catch (_) {
    } finally {
      _seatBusy = false;
    }
  }

  /// Muat ulang daftar kursi dari API tanpa menyentuh mesin audio.
  Future<void> _refreshSeatsOnly() async {
    try {
      final data = await _post('/state');
      final raw = data['seats'];
      if (raw is List) {
        seats.value = raw
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList(growable: false);
      }
    } catch (_) {}
  }


  /// Dipakai tombol mic: bisukan atau nyalakan suara sendiri. Hanya bila
  /// sudah duduk di kursi dan mesin sudah jalan; tidak membuat mesin baru.
  bool get canSpeak => _started && _publishing;
  bool get isMicOn => _started && _publishing && !(_muted);

  Future<void> setMicOn(bool on) async {
    if (!_started || !_publishing) return;
    _muted = !on;
    _lastMuted = !on;
    try {
      await _engine.setMuted(!on);
    } catch (_) {}
  }

  Future<void> leaveSeat() async {
    try {
      await _post('/seat/leave');
      if (_started) {
        await _engine.setPublishing(false);
        _publishing = false;
      }
    } catch (_) {}
  }

  /// Kursi room dari API app, untuk digambar kit UTD (pengganti data peserta
  /// server media UTD yang tidak pernah tersambung).
  final ValueNotifier<List<Map<String, dynamic>>?> seats =
      ValueNotifier<List<Map<String, dynamic>>?>(null);

  Future<void> _sync() async {
    if (_disposed) return;
    Map<String, dynamic>? data;
    try {
      data = await _post('/state');
    } catch (_) {
      return;
    }
    final raw = data['seats'];
    if (raw is List) {
      seats.value = raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);
    }
    if (!_started || _seatBusy) return;
    {
      final me = data['me'];
      final seated = me is Map && me['seated'] == true;
      final seatList = data['seats'];
      bool muted = false;
      if (seatList is List) {
        for (final s in seatList) {
          if (s is Map && (s['user_id'] as num?)?.toInt() == userId) {
            muted = s['muted'] == true;
          }
        }
      }
      _muted = muted;
      try {
        if (seated && !_publishing) {
          final mic = await PermissionRequest.ask(Permission.microphone);
          if (!mic.isGranted) return;
          await _engine.setPublishing(true);
          await _engine.setMuted(muted);
          _publishing = true;
        } else if (!seated && _publishing) {
          await _engine.setPublishing(false);
          _publishing = false;
        } else if (seated && _publishing && muted != _lastMuted) {
          // Hanya bila status mute benar-benar berubah, bukan tiap 4 detik.
          await _engine.setMuted(muted);
        }
        _lastMuted = muted;
      } catch (_) {}
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    seats.dispose();
    _poll?.cancel();
    _poll = null;
    try {
      await _engine.leave();
    } catch (_) {}
  }
}
