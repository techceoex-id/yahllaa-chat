// Tahap 1 (kerangka): klien kanal suara Agora.
// Belum dipakai room mana pun. Tujuannya menyiapkan permukaan API yang sama
// dengan yang nanti dipakai room_adapter, supaya 18 berkas pemanggil kit UTD
// tidak perlu diubah satu per satu saat migrasi.
import 'package:agora_rtc_engine/agora_rtc_engine.dart';

class AgoraRoomClient {
  AgoraRoomClient({
    required this.appId,
    required this.token,
    required this.channel,
    required this.uid,
  });

  final String appId;
  final String token;
  final String channel;
  final int uid;

  RtcEngine? _engine;
  bool _joined = false;

  bool get joined => _joined;

  /// Masuk kanal suara. Dipanggil setelah app menerima token dari
  /// POST /api/agora/token.
  Future<void> join() async {
    if (_joined) return;

    final engine = createAgoraRtcEngine();
    await engine.initialize(RtcEngineContext(
      appId: appId,
      channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
    ));

    engine.registerEventHandler(RtcEngineEventHandler(
      onJoinChannelSuccess: (connection, elapsed) => _joined = true,
      onLeaveChannel: (connection, stats) => _joined = false,
      onUserJoined: (connection, remoteUid, elapsed) {},
      onUserOffline: (connection, remoteUid, reason) {},
      onError: (code, message) {},
    ));

    await engine.enableAudio();
    await engine.setClientRole(role: ClientRoleType.clientRoleBroadcaster);
    await engine.joinChannel(
      token: token,
      channelId: channel,
      uid: uid,
      options: const ChannelMediaOptions(
        autoSubscribeAudio: true,
        publishMicrophoneTrack: true,
        clientRoleType: ClientRoleType.clientRoleBroadcaster,
      ),
    );
    _engine = engine;
  }

  Future<void> setMuted(bool muted) async {
    await _engine?.muteLocalAudioStream(muted);
  }

  Future<void> setSpeakerphone(bool on) async {
    await _engine?.setEnableSpeakerphone(on);
  }

  Future<void> leave() async {
    final engine = _engine;
    if (engine == null) return;
    await engine.leaveChannel();
    await engine.release();
    _engine = null;
    _joined = false;
  }
}
