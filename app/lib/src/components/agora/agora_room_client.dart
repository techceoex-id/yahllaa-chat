// Kanal suara Agora + kanal frame khasbck lewat data stream RTC.
// Data stream sudah ada di dalam SDK suara, jadi tidak perlu SDK RTM:
// APK tetap ringan. Pengirim tidak menerima data stream-nya sendiri, jadi
// frame yang dikirim langsung dipancarkan ke stream lokal (single source),
// supaya banner tetap terlihat di perangkat pengirim.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';

class AgoraRoomClient {
  AgoraRoomClient({
    required this.appId,
    required this.token,
    required this.channel,
    required this.uid,
  });

  static const int frameStreamId = 1;

  /// Batas satu pesan data stream Agora.
  static const int maxFrameBytes = 1024;

  final String appId;
  final String token;
  final String channel;
  final int uid;

  RtcEngine? _engine;
  bool _joined = false;
  final StreamController<Map<String, dynamic>> _frames =
      StreamController<Map<String, dynamic>>.broadcast();

  bool get joined => _joined;

  /// Frame khasbck dan gift masuk.
  Stream<Map<String, dynamic>> get frames => _frames.stream;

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
      onStreamMessage:
          (connection, remoteUid, streamId, data, length, sentTs) {
        if (streamId != frameStreamId) return;
        _dispatch(data);
      },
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

  /// Kirim frame ke semua peserta kanal, lalu tampilkan juga di perangkat ini.
  Future<void> publishFrame(Map<String, dynamic> frame) async {
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(frame)));
    if (bytes.length > maxFrameBytes) return;
    await _engine?.sendStreamMessage(
      streamId: frameStreamId,
      data: bytes,
      length: bytes.length,
    );
    _frames.add(frame);
  }

  void _dispatch(Uint8List data) {
    try {
      final decoded = jsonDecode(utf8.decode(data));
      if (decoded is Map<String, dynamic>) _frames.add(decoded);
    } catch (_) {
      // frame rusak diabaikan, jangan sampai menjatuhkan room
    }
  }

  Future<void> leave() async {
    final engine = _engine;
    if (engine == null) return;
    await engine.leaveChannel();
    await engine.release();
    _engine = null;
    _joined = false;
    await _frames.close();
  }
}
