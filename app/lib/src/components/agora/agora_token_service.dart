// Tahap 2 (jalur jembatan): mengambil kredensial Agora dari server.
// Endpoint: POST /api/agora/token (auth:sanctum), dipanggil lewat baseURL
// app yang sudah berakhiran /api sehingga path-nya cukup '/agora/token'.
// Dibalas datar
// {appId, channel, uid, role, token, expiresIn}. App memakai appId dari
// balasan itu, bukan yang ditanam di APK, jadi ganti App ID atau sertifikat
// di panel /admin/agora langsung berlaku tanpa build ulang.
//
// uid sengaja tidak dikirim: server mengisinya dari user yang login, jadi app
// tidak perlu tahu id user di sini.
import 'package:general/src/core/network/dio_factory.dart';

import 'room_adapter.dart';

class AgoraTokenService {
  AgoraTokenService({DioFactory? dio}) : _dio = dio ?? DioFactory();

  final DioFactory _dio;

  /// null berarti Agora belum diaktifkan di panel atau token gagal dibuat,
  /// sehingga room harus jatuh kembali ke UTD.
  Future<AgoraCredentials?> fetch({required String channel}) async {
    try {
      final res = await _dio.post(
        '/agora/token',
        data: {'channel': channel},
      );
      final body = res.data;
      if (body is! Map) return null;
      final appId = body['appId'];
      final token = body['token'];
      final uid = body['uid'];
      if (appId == null || token == null || uid is! num) return null;
      return AgoraCredentials(
        appId: appId.toString(),
        token: token.toString(),
        channel: (body['channel'] ?? channel).toString(),
        uid: uid.toInt(),
      );
    } catch (_) {
      return null;
    }
  }
}
