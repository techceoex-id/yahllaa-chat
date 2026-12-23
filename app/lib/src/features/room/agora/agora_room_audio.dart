import 'package:general/src/core/network/dio_factory.dart';
import 'package:general/src/features/room/agora/agora_room_engine.dart';

/// Sesi audio Agora untuk room gaya UTD: semua penghuni room ikut masuk kanal
/// (sebagai pendengar) supaya bisa mendengar suara Agora, dan mikrofon baru
/// dipancarkan saat pengguna duduk di kursi dan mic-nya hidup.
///
/// Satu mesin saja per aplikasi (Agora hanya mengizinkan satu RtcEngine),
/// jadi bridge mic dan pendengar memakai sesi yang sama di sini.
class AgoraRoomAudio {
  AgoraRoomAudio._();
  static final AgoraRoomAudio instance = AgoraRoomAudio._();

  final AgoraRoomEngine _engine = AgoraRoomEngine();
  final DioFactory _dio = DioFactory();
  int? _roomId;
  bool _entered = false;
  bool _publishing = false;

  bool get entered => _entered;
  bool get publishing => _publishing;

  /// Masuk kanal Agora room ini sebagai pendengar. Kredensial diambil dari
  /// POST /agora-room/{id}/join (berisi rtc: app_id, channel, token, uid).
  /// Mengembalikan true bila mesin berhasil menyala.
  Future<bool> enter(int roomId) async {
    if (_entered && _roomId == roomId) return true;
    if (_entered) await leave();
    try {
      final res = await _dio.post('agora-room/$roomId/join');
      final body = res.data;
      if (body is! Map || body['data'] is! Map) return false;
      final data = Map<String, dynamic>.from(body['data'] as Map);
      final rtc = data['rtc'];
      if (rtc is! Map) return false;
      final appId = '${rtc['app_id']}';
      final channel = '${rtc['channel']}';
      final token = '${rtc['token']}';
      final uid = (rtc['uid'] as num?)?.toInt() ?? 0;
      if (appId.isEmpty || channel.isEmpty || token.isEmpty) return false;
      await _engine.start(
        appId: appId,
        channel: channel,
        token: token,
        uid: uid,
        publish: false,
        askMicPermission: false,
      );
      _roomId = roomId;
      _entered = true;
      _publishing = false;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Nyalakan/matikan pancaran mikrofon Agora.
  Future<void> setPublishing(bool publish) async {
    if (!_entered) return;
    try {
      await _engine.setPublishing(publish);
      _publishing = publish;
    } catch (_) {}
  }

  Future<void> setMuted(bool muted) async {
    if (!_entered) return;
    try {
      await _engine.setMuted(muted);
    } catch (_) {}
  }

  Future<void> leave() async {
    _entered = false;
    _publishing = false;
    _roomId = null;
    try {
      await _engine.leave();
    } catch (_) {}
  }
}
