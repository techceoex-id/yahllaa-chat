// Tahap 1 (kerangka): jembatan antara room UI dan mesin audio.
// Room UI memanggil antarmuka ini saja, jadi saat kit UTD dicabut (tahap 4)
// yang berubah hanya isi adapter, bukan 18 berkas pemanggil.
import 'agora_frame_channel.dart';
import 'agora_room_client.dart';

/// Token yang diterima app dari server.
class AgoraCredentials {
  const AgoraCredentials({
    required this.appId,
    required this.rtcToken,
    required this.rtmToken,
    required this.channel,
    required this.uid,
    required this.account,
  });

  final String appId;
  final String rtcToken;
  final String rtmToken;
  final String channel;
  final int uid;
  final String account;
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

  AgoraRoomClient? _rtc;
  AgoraFrameChannel? _rtm;

  @override
  Stream<Map<String, dynamic>> get frames =>
      _rtm?.frames ?? const Stream<Map<String, dynamic>>.empty();

  @override
  Future<void> enter(AgoraCredentials c) async {
    _rtc = AgoraRoomClient(
      appId: c.appId,
      token: c.rtcToken,
      channel: c.channel,
      uid: c.uid,
    );
    await _rtc!.join();

    _rtm = AgoraFrameChannel(appId: c.appId, userId: c.account);
    await _rtm!.login(c.rtmToken);
    await _rtm!.joinRoom(c.channel);
  }

  @override
  Future<void> setMuted(bool muted) async => _rtc?.setMuted(muted);

  @override
  Future<void> publishFrame(Map<String, dynamic> frame) async =>
      _rtm?.publish(frame);

  @override
  Future<void> exit() async {
    await _rtm?.dispose();
    _rtm = null;
    await _rtc?.leave();
    _rtc = null;
  }
}
