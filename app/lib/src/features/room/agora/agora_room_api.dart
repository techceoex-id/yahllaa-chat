import 'package:dio/dio.dart';

/// Klien untuk endpoint room Agora milik kita sendiri (Modules/AgoraRoom).
/// Semua jawaban server berbentuk {success, data}. Path dasar app sudah
/// berakhir dengan /api, jadi cukup "agora-room/...".
class AgoraRoomApi {
  AgoraRoomApi(this._dio);

  final Dio _dio;

  String _base(int roomId) => 'agora-room/$roomId';

  Map<String, dynamic> _unwrap(Response<dynamic> res) {
    final body = res.data;
    if (body is Map && body['data'] is Map) {
      return Map<String, dynamic>.from(body['data'] as Map);
    }
    return <String, dynamic>{};
  }

  Future<Map<String, dynamic>> state(int roomId) async =>
      _unwrap(await _dio.get('${_base(roomId)}/state'));

  /// Mengembalikan state room sekaligus kredensial Agora:
  /// data.rtc = {app_id, channel, uid, token, role, expires_in}
  Future<Map<String, dynamic>> join(int roomId) async =>
      _unwrap(await _dio.post('${_base(roomId)}/join'));

  Future<Map<String, dynamic>> takeSeat(int roomId, int position) async =>
      _unwrap(await _dio.post('${_base(roomId)}/seat/take',
          data: {'position': position}));

  Future<Map<String, dynamic>> leaveSeat(int roomId) async =>
      _unwrap(await _dio.post('${_base(roomId)}/seat/leave'));

  Future<Map<String, dynamic>> moveSeat(int roomId, int position) async =>
      _unwrap(await _dio.post('${_base(roomId)}/seat/move',
          data: {'position': position}));

  Future<Map<String, dynamic>> muteUser(int roomId, int userId,
          {bool muted = true}) async =>
      _unwrap(await _dio.post('${_base(roomId)}/seat/mute',
          data: {'user_id': userId, 'muted': muted}));

  Future<Map<String, dynamic>> kickUser(int roomId, int userId,
          {int seconds = 600}) async =>
      _unwrap(await _dio.post('${_base(roomId)}/member/kick',
          data: {'user_id': userId, 'seconds': seconds}));

  Future<Map<String, dynamic>> addAdmin(int roomId, int userId) async =>
      _unwrap(await _dio.post('${_base(roomId)}/admin/add',
          data: {'user_id': userId}));

  Future<Map<String, dynamic>> removeAdmin(int roomId, int userId) async =>
      _unwrap(await _dio.post('${_base(roomId)}/admin/remove',
          data: {'user_id': userId}));
}
