// Jalur jembatan: kursi, peserta, dan signaling tetap di kit UTD, hanya suara
// mic yang dipindah ke Agora (saldo UTD Stream tidak dipakai).
//
// Urutannya sengaja begini: kit tetap menyalakan mic lebih dulu supaya status
// kursi, izin server, dan admin mute tetap berjalan seperti biasa. Setelah itu
// capture UTD dilepas agar tidak ada dua mesin yang berebut mikrofon Android
// (penyebab echo dan AEC rusak), lalu Agora yang mengirim suara.
//
// Kalau token Agora tidak tersedia (Agora dimatikan di panel atau gagal), bridge
// menyerah dan room kembali ke perilaku UTD apa adanya.
import 'package:general/src/components/agora/agora_room_client.dart';
import 'package:general/src/components/agora/agora_token_service.dart';
import 'package:general/src/features/room/presentation/room_controller.dart'
    show RoomData;
import 'package:utd_audio_room_kit/utd_audio_room_kit.dart';

class AgoraMicBridge {
  AgoraMicBridge._privateConstructor();

  static final AgoraMicBridge instance = AgoraMicBridge._privateConstructor();

  AgoraRoomClient? _client;
  UTDMediaController? _media;
  bool _unavailable = false;

  /// True berarti suara mic sedang dikirim lewat Agora.
  bool get active => _client != null;

  /// Dipanggil setelah kit menyalakan mic. Mengembalikan true bila Agora yang
  /// memegang mikrofon sekarang.
  Future<bool> handOver(UTDMediaController media) async {
    if (!identical(_media, media)) {
      _media?.isMicEnabled.removeListener(_onKitMicChanged);
      _media = media;
      media.isMicEnabled.addListener(_onKitMicChanged);
    }
    if (_unavailable) return false;

    final Object? roomId = RoomData.instance.room.id;
    if (roomId == null) return false;
    final channel = 'room_$roomId';

    if (_client == null) {
      final credentials = await AgoraTokenService().fetch(channel: channel);
      if (credentials == null) {
        _unavailable = true;
        return false;
      }
      final client = AgoraRoomClient(
        appId: credentials.appId,
        token: credentials.token,
        channel: credentials.channel,
        uid: credentials.uid,
      );
      try {
        await client.join();
      } catch (_) {
        _unavailable = true;
        await client.leave();
        return false;
      }
      _client = client;
    }

    // UTD berhenti memegang mikrofon; status kursi tetap "mic hidup" karena
    // izin server sudah diberikan di langkah sebelumnya.
    try {
      await media.releaseMicrophoneCapture();
    } catch (_) {
      // kalau kit menolak (room belum siap), biarkan Agora tetap mencoba
    }
    media.isMicEnabled.value = true;
    await _client!.setMuted(false);
    return true;
  }

  /// Mic dimatikan dari tombol room.
  Future<void> mute() async {
    await _client?.setMuted(true);
  }

  /// Kit mematikan mic sendiri (admin mute, keluar room, atau recovery).
  void _onKitMicChanged() {
    final media = _media;
    final client = _client;
    if (media == null || client == null) return;
    if (!media.isMicEnabled.value) {
      client.setMuted(true);
    }
  }

  /// Dipanggil saat meninggalkan room.
  Future<void> stop() async {
    final client = _client;
    _client = null;
    _media?.isMicEnabled.removeListener(_onKitMicChanged);
    _media = null;
    await client?.leave();
  }
}
