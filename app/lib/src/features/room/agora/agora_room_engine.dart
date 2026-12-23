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
    /// Pendengar tidak perlu izin mikrofon: hanya pemancar yang memintanya.
    bool askMicPermission = true,
    void Function(int uid)? onUserJoined,
    void Function(int uid)? onUserOffline,
    void Function(int uid, Uint8List payload)? onStreamMessage,
  }) async {
    await leave();

    if (askMicPermission || publish) {
      final mic = await Permission.microphone.request();
      if (!mic.isGranted) {
        throw StateError('Izin mikrofon belum diberikan. Aktifkan izin Mic untuk aplikasi ini lalu coba lagi.');
      }
    }

    final engine = createAgoraRtcEngine();
    _engine = engine;

    try {
      await engine.initialize(RtcEngineContext(
        appId: appId,
        channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
        audioScenario: AudioScenarioType.audioScenarioGameStreaming,
      ));

      // Pemasang kejadian lebih dulu, supaya galat native tertangkap di sini
      // dan tidak lolos sebagai crash.
      engine.registerEventHandler(RtcEngineEventHandler(
        onError: (err, msg) {},
        onJoinChannelSuccess: (connection, elapsed) {},
        onUserJoined: (connection, remoteUid, elapsed) =>
            onUserJoined?.call(remoteUid),
        onUserOffline: (connection, remoteUid, reason) =>
            onUserOffline?.call(remoteUid),
        onStreamMessage:
            (connection, remoteUid, streamId, data, length, sentTs) {
          if (data != null) onStreamMessage?.call(remoteUid, data);
        },
      ));

      await engine.enableAudio();
      await engine.setAudioProfile(
        profile: AudioProfileType.audioProfileDefault,
        scenario: AudioScenarioType.audioScenarioGameStreaming,
      );
      // Mulai sebagai penonton; naik mic lalu dilakukan setelah kanal
      // benar-benar tersambung, bukan bersamaan dengan join.
      await engine.setClientRole(role: ClientRoleType.clientRoleAudience);

      await engine.joinChannel(
        token: token,
        channelId: channel,
        uid: uid,
        options: const ChannelMediaOptions(
          channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
          clientRoleType: ClientRoleType.clientRoleAudience,
          publishMicrophoneTrack: false,
          autoSubscribeAudio: true,
        ),
      );

      if (publish) {
        await Future<void>.delayed(const Duration(milliseconds: 600));
        await engine.updateChannelMediaOptions(const ChannelMediaOptions(
          clientRoleType: ClientRoleType.clientRoleBroadcaster,
          publishMicrophoneTrack: true,
        ));
        await engine.enableLocalAudio(true);
        await engine.muteLocalAudioStream(false);
      }
    } catch (e) {
      _engine = null;
      try {
        await engine.release();
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> setPublishing(bool publish) async {
    final engine = _engine;
    if (engine == null) return;
    try {
      await engine.updateChannelMediaOptions(ChannelMediaOptions(
        clientRoleType: publish
            ? ClientRoleType.clientRoleBroadcaster
            : ClientRoleType.clientRoleAudience,
        publishMicrophoneTrack: publish,
      ));
      if (publish) {
        await engine.enableLocalAudio(true);
        await engine.muteLocalAudioStream(false);
      }
    } catch (_) {}
  }

  Future<void> setMuted(bool muted) async {
    try {
      await _engine?.muteLocalAudioStream(muted);
    } catch (_) {}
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
