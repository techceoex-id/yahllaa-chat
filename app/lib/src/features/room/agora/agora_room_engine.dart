import 'dart:typed_data';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:permission_handler/permission_handler.dart';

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

    // Android mematikan proses bila Agora memakai mikrofon tanpa izin.
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) {
      throw StateError(
          'Izin mikrofon belum diberikan. Aktifkan izin Mic untuk aplikasi ini lalu coba lagi.');
    }
    if (appId.trim().isEmpty || token.trim().isEmpty) {
      throw StateError('Kredensial Agora kosong dari server.');
    }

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

    _dataStreamId = await engine.createDataStream(
      const DataStreamConfig(syncWithAudio: true, ordered: true),
    );

    if (!publish) {
      await engine.muteLocalAudioStream(true);
    }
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
  Future<void> sendFrame(Uint8List payload) async {
    final engine = _engine;
    final streamId = _dataStreamId;
    if (engine == null || streamId == null) return;
    await engine.sendStreamMessage(streamId: streamId, data: payload, length: payload.length);
  }

  Future<void> leave() async {
    final engine = _engine;
    _engine = null;
    _dataStreamId = null;
    if (engine == null) return;
    await engine.leaveChannel();
    await engine.release();
  }
}
