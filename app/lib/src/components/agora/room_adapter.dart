// Jembatan antara room UI dan mesin audio Agora (suara saja, tanpa SDK RTM).
// Room UI cukup memakai antarmuka ini, jadi saat kit UTD Stream dicabut
// yang berubah hanya isi adapter, bukan 18 berkas pemanggil kit.
import 'agora_room_client.dart';

/// Kredensial dari server: POST /api/agora/token.
class AgoraCredentials {
  const AgoraCredentials({
    required this.appId,
    required this.token,
    required this.channel,
    required this.uid,
  });

  final String appId;
  final String token;
  final String channel;
  final int uid;
}

abstract class RoomAudioAdapter {
  Stream<Map<String, dynamic>> get frames;
  Future<void> enter(AgoraCredentials credentials);
  Future<void> setMuted(bool muted);
  Future<void> publishFrame(Map<String, dynamic> frame);
  Future<void> exit();
}

class AgoraRoomAdapter implements RoomAudioAdapter {
  AgoraRoomAdapter();

  AgoraRoomClient? _client;

  @override
  Stream<Map<String, dynamic>> get frames =>
      _client?.frames ?? const Stream<Map<String, dynamic>>.empty();

  @override
  Future<void> enter(AgoraCredentials c) async {
    _client = AgoraRoomClient(
      appId: c.appId,
      token: c.token,
      channel: c.channel,
      uid: c.uid,
    );
    await _client!.join();
  }

  @override
  Future<void> setMuted(bool muted) async => _client?.setMuted(muted);

  @override
  Future<void> publishFrame(Map<String, dynamic> frame) async =>
      _client?.publishFrame(frame);

  @override
  Future<void> exit() async {
    await _client?.leave();
    _client = null;
  }
}
