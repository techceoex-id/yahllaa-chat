// Tahap 2: mengambil kredensial Agora dari server.
// Endpoint: POST /api/agora/token (auth:sanctum), dibalas datar
// {appId, channel, uid, role, token, expiresIn}. App memakai appId dari
// balasan itu, bukan yang ditanam di APK, jadi ganti App ID atau sertifikat
// di panel /admin/agora langsung berlaku tanpa build ulang.
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'room_adapter.dart';

class AgoraTokenService {
  AgoraTokenService({
    required this.baseUrl,
    required this.bearerToken,
    http.Client? client,
  }) : _client = client ?? http.Client();

  /// Host saja tanpa /api, mis. https://api.yahllaachat.my.id
  final String baseUrl;
  final String bearerToken;
  final http.Client _client;

  /// null berarti Agora belum diaktifkan di panel atau token gagal dibuat,
  /// sehingga room harus jatuh kembali ke UTD.
  Future<AgoraCredentials?> fetch({
    required String channel,
    required int uid,
  }) async {
    try {
      final res = await _client.post(
        Uri.parse('$baseUrl/api/agora/token'),
        headers: {
          'Authorization': 'Bearer $bearerToken',
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'channel': channel, 'uid': uid}),
      );
      if (res.statusCode != 200) return null;
      final body = jsonDecode(res.body);
      if (body is! Map) return null;
      final appId = body['appId'];
      final token = body['token'];
      if (appId == null || token == null) return null;
      return AgoraCredentials(
        appId: appId.toString(),
        token: token.toString(),
        channel: (body['channel'] ?? channel).toString(),
        uid: (body['uid'] as num?)?.toInt() ?? uid,
      );
    } catch (_) {
      return null;
    }
  }
}
