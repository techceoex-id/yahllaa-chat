// Jalur jembatan: kursi, peserta, dan signaling tetap di kit UTD (tampilan
// asli UTD Stream), hanya suara yang dipindah ke Agora.
//
// Semua penghuni room sudah masuk kanal Agora sebagai pendengar lewat
// AgoraRoomAudio.enter() saat room dibuka, jadi saat mic dinyalakan di UI UTD
// cukup Agora yang mulai memancarkan mikrofon; capture UTD dilepas supaya
// tidak ada dua mesin yang berebut mikrofon Android (penyebab echo/AEC rusak).
import 'package:general/src/features/room/agora/agora_room_audio.dart';
import 'package:utd_audio_room_kit/utd_audio_room_kit.dart';

class AgoraMicBridge {
  AgoraMicBridge._privateConstructor();

  static final AgoraMicBridge instance = AgoraMicBridge._privateConstructor();

  UTDMediaController? _media;
  bool _unavailable = false;

  /// True berarti suara mic sedang dikirim lewat Agora.
  bool get active => AgoraRoomAudio.instance.publishing;

  /// Dipanggil setelah kit menyalakan mic. Mengembalikan true bila Agora yang
  /// memegang mikrofon sekarang.
  Future<bool> handOver(UTDMediaController media) async {
    if (!identical(_media, media)) {
      _media?.isMicEnabled.removeListener(_onKitMicChanged);
      _media = media;
      media.isMicEnabled.addListener(_onKitMicChanged);
    }
    if (_unavailable) return false;

    final audio = AgoraRoomAudio.instance;
    if (!audio.entered) {
      _unavailable = true;
      return false;
    }

    // UTD berhenti memegang mikrofon; status kursi tetap "mic hidup" karena
    // izin server sudah diberikan di langkah sebelumnya.
    try {
      await media.releaseMicrophoneCapture();
    } catch (_) {
      // kalau kit menolak (room belum siap), biarkan Agora tetap mencoba
    }
    media.isMicEnabled.value = true;
    await audio.setPublishing(true);
    await audio.setMuted(false);
    return true;
  }

  /// Mic dimatikan dari tombol room.
  Future<void> mute() async {
    await AgoraRoomAudio.instance.setPublishing(false);
  }

  /// Kit mematikan mic sendiri (admin mute, keluar room, atau recovery).
  void _onKitMicChanged() {
    final media = _media;
    if (media == null) return;
    if (!media.isMicEnabled.value) {
      AgoraRoomAudio.instance.setPublishing(false);
    }
  }

  /// Dipanggil saat meninggalkan room.
  Future<void> stop() async {
    _media?.isMicEnabled.removeListener(_onKitMicChanged);
    _media = null;
    await AgoraRoomAudio.instance.setPublishing(false);
  }
}
