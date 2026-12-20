import 'dart:async';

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
    try {
      // Izin mikrofon diminta SEBELUM mesin native dibuat: membuat engine
      // tanpa izin ini yang menjatuhkan app saat room dibuka.
      final mic = await PermissionRequest.ask(Permission.microphone);
      if (!mic.isGranted) return;
      final data = await _post('/join');
      final rtc = data['rtc'];
      if (rtc is Map) {
        _rtc = Map<String, dynamic>.from(rtc);
        await _engine.start(
          appId: '${_rtc!['app_id']}',
          channel: '${_rtc!['channel']}',
          token: '${_rtc!['token']}',
          uid: userId,
          publish: false,
        );
        _started = true;
        onReady?.call();
      }
      _poll = Timer.periodic(const Duration(seconds: 4), (_) => _sync());
      await _sync();
    } catch (_) {
      // Audio gagal disiapkan: room tetap terbuka; coba lagi sampai 3 kali.
      if (!_disposed && _retry < 3) {
        _retry++;
        await Future<void>.delayed(Duration(seconds: 4 * _retry));
        if (!_disposed) await start();
      }
    }
  }

  /// Duduk di kursi lewat API app, lalu mic Agora menyala pada putaran poll
  /// berikutnya. Tampilan kursi tetap milik kit.
  Future<void> takeSeat(int position) async {
    try {
      await _post('/seat/take', {'position': position});
      await _sync();
    } catch (_) {}
  }

  Future<void> leaveSeat() async {
    try {
      await _post('/seat/leave');
      await _sync();
    } catch (_) {}
  }

  Future<void> _sync() async {
    if (_disposed || !_started) return;
    try {
      final data = await _post('/state');
      final me = data['me'];
      final seated = me is Map && me['seated'] == true;
      final seats = data['seats'];
      bool muted = false;
      if (seats is List) {
        for (final s in seats) {
          if (s is Map && (s['user_id'] as num?)?.toInt() == userId) {
            muted = s['muted'] == true;
          }
        }
      }
      _muted = muted;
      if (seated && !_publishing) {
        final mic = await PermissionRequest.ask(Permission.microphone);
        if (!mic.isGranted) return;
        await _engine.setPublishing(true);
        await _engine.setMuted(muted);
        _publishing = true;
      } else if (!seated && _publishing) {
        await _engine.setPublishing(false);
        _publishing = false;
      } else if (seated && _publishing) {
        await _engine.setMuted(muted);
      }
    } catch (_) {}
  }

  Future<void> dispose() async {
    _disposed = true;
    _poll?.cancel();
    _poll = null;
    try {
      await _engine.leave();
    } catch (_) {}
  }
}
