// Tahap 1 (kerangka): kanal frame khasbck dan gift lewat Agora RTM.
// Ini pengganti kanal UTD SendCustomCommand. Pengirim ikut menerima frame
// sendiri (onMessageReceived tetap dipanggil untuk pesan kanal), jadi banner
// tetap terlihat di perangkat pengirim sesuai syarat.
import 'dart:async';
import 'dart:convert';

import 'package:agora_rtm/agora_rtm.dart';

class AgoraFrameChannel {
  AgoraFrameChannel({required this.appId, required this.userId});

  final String appId;
  final String userId;

  AgoraRtmClient? _client;
  AgoraRtmChannel? _channel;
  final StreamController<Map<String, dynamic>> _frames =
      StreamController<Map<String, dynamic>>.broadcast();

  /// Frame masuk: {type, roomId, payload}
  Stream<Map<String, dynamic>> get frames => _frames.stream;

  bool get connected => _channel != null;

  /// Login RTM. Token dari POST /api/agora/rtm-token.
  Future<void> login(String token) async {
    if (_client != null) return;
    final client = await AgoraRtmClient.createInstance(appId);
    client.onMessageReceived = (String remoteUserId, AgoraRtmMessage message) {
      _dispatch(message);
    };
    await client.login(token, userId);
    _client = client;
  }

  Future<void> joinRoom(String roomChannel) async {
    final client = _client;
    if (client == null || _channel != null) return;
    final channel = await client.createChannel(roomChannel);
    channel.onMessageReceived =
        (AgoraRtmChannel channel, AgoraRtmMessage message, AgoraRtmMember member) {
      _dispatch(message);
    };
    await channel.join();
    _channel = channel;
  }

  /// Kirim frame ke semua peserta room, termasuk diri sendiri.
  Future<void> publish(Map<String, dynamic> frame) async {
    final channel = _channel;
    if (channel == null) return;
    await channel.sendMessage(AgoraRtmMessage.fromText(jsonEncode(frame)));
  }

  void _dispatch(AgoraRtmMessage message) {
    final text = message.text;
    if (text == null || text.isEmpty) return;
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) _frames.add(decoded);
    } catch (_) {
      // frame rusak diabaikan, jangan sampai menjatuhkan room
    }
  }

  Future<void> leave() async {
    await _channel?.leave();
    _channel = null;
    await _client?.logout();
    _client = null;
  }

  Future<void> dispose() async {
    await leave();
    await _frames.close();
  }
}
