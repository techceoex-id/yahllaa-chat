import 'dart:typed_data';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';

/// Pembungkus tipis mesin Agora untuk room suara saja.
/// Dipisah dari layar supaya layar UTD dan layar Agora bisa hidup
/// berdampingan selama masa peralihan.
class AgoraRoomEngine {
  RtcEngine? _engine;
  int? _dataStreamId;

  bool get ready => _engine != null;

  /// [onUserJoined] dan [onUserOffline] dipakai layar untuk memperbarui
  /// indikator bicara; [onStreamMessage] membawa frame khasbck.
  Future<void> start({
    required String appId,
    required String channel,
    required String token,
    required int uid,
    required bool publish,
    void Function(int uid)? onUserJoined,
    void Function(int uid)? onUserOffline,
    void Function(int uid, Uint8List payload)? onStreamMessage,
  }) async {
    await leave();

    final engine = createAgoraRtcEngine();
    _engine = engine;

    await engine.initialize(RtcEngineContext(appId: appId));
    await engine.setChannelProfile(
        ChannelProfileType.channelProfileLiveBroadcasting);
    await engine.setClientRole(
        role: publish
            ? ClientRoleType.clientRoleBroadcaster
            : ClientRoleType.clientRoleAudience);
    await engine.enableAudio();

    engine.registerEventHandler(RtcEngineEventHandler(
      onJoinChannelSuccess: (connection, elapsed) {},
      onUserJoined: (connection, remoteUid, elapsed) =>
          onUserJoined?.call(remoteUid),
      onUserOffline: (connection, remoteUid, reason) =>
          onUserOffline?.call(remoteUid),
      onStreamMessage: (connection, remoteUid, streamId, data, length, sentTs) {
        if (data != null) onStreamMessage?.call(remoteUid, data);
      },
    ));

    await engine.joinChannel(
      token: token,
      channelId: channel,
      uid: uid,
      options: ChannelMediaOptions(
        channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
        clientRoleType: publish
            ? ClientRoleType.clientRoleBroadcaster
            : ClientRoleType.clientRoleAudience,
        publishMicrophoneTrack: publish,
        autoSubscribeAudio: true,
      ),
    );
  }

  Future<void> setPublishing(bool publish) async {
    final engine = _engine;
    if (engine == null) return;
    await engine.setClientRole(
        role: publish
            ? ClientRoleType.clientRoleBroadcaster
            : ClientRoleType.clientRoleAudience);
    await engine.muteLocalAudioStream(!publish);
  }

  Future<void> setMuted(bool muted) async {
    await _engine?.muteLocalAudioStream(muted);
  }

  /// Frame khasbck lewat data stream RTC (batas 1024 byte per paket).
  /// Frame khasbck menyusul setelah kanal RTC terbukti stabil; jalur data
  /// stream dibuat di versi berikutnya agar build ini tidak bergantung pada
  /// tanda tangan createDataStream yang berbeda antar versi SDK.
  Future<void> sendFrame(Uint8List payload) async {}

  Future<void> leave() async {
    final engine = _engine;
    _engine = null;
    _dataStreamId = null;
    if (engine == null) return;
    await engine.leaveChannel();
    await engine.release();
  }
}
