import 'dart:convert';
import 'dart:io';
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
    await _diag('start');

    // Android mematikan proses bila Agora memakai mikrofon tanpa izin.
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) {
      throw StateError(
          'Izin mikrofon belum diberikan. Aktifkan izin Mic untuk aplikasi ini lalu coba lagi.');
    }
    // Agora memeriksa perangkat Bluetooth saat initialize. Bila izinnya
    // dideklarasikan di manifest tetapi belum diminta, Android melempar
    // SecurityException dan proses mati. Hasilnya tidak memblokir room.
    try {
      await [
        Permission.bluetoothConnect,
        Permission.bluetoothScan,
      ].request();
    } catch (_) {}
    await _diag('bluetooth_ok');
    await _diag('permission_ok');
    if (appId.trim().isEmpty || token.trim().isEmpty) {
      throw StateError('Kredensial Agora kosong dari server.');
    }

    final engine = createAgoraRtcEngine();
    _engine = engine;
    await _diag('engine_created');

    await engine.initialize(RtcEngineContext(appId: appId));
    await _diag('initialized');
    await engine.setChannelProfile(
        ChannelProfileType.channelProfileLiveBroadcasting);
    await _diag('profile');
    await engine.enableAudio();
    await _diag('audio_enabled');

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

    // Masuk sebagai pendengar dulu: peran ini paling ringan dan aman.
    // Peran penyiar baru diambil setelah benar-benar duduk.
    await engine.setClientRole(role: ClientRoleType.clientRoleAudience);
    await _diag('role_audience');
    await engine.muteLocalAudioStream(true);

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
    await _diag('joined');

    if (publish) {
      await engine.setClientRole(role: ClientRoleType.clientRoleBroadcaster);
      await engine.muteLocalAudioStream(false);
      await _diag('published');
    }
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

  /// Penanda langkah ke server: bila aplikasi mati di tengah jalan, catatan
  /// terakhir menunjukkan panggilan mana penyebabnya.
  static Future<void> _diag(String step) async {
    try {
      final client = HttpClient();
      final req = await client
          .postUrl(Uri.parse('https://api.yahllaachat.my.id/api/agora-diag'));
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({'step': step}));
      final res = await req.close();
      await res.drain<void>();
      client.close();
    } catch (_) {}
  }
}
