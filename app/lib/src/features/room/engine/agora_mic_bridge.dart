// Jalur suara room sekarang sepenuhnya lewat LiveKit (kit UTD Stream).
// Jembatan Agora dimatikan: sebelumnya tombol mic menyerahkan mikrofon ke
// Agora (melepas capture LiveKit), sehingga menyalakan mic dari tombol tidak
// menghasilkan suara. Ambil kursi tetap jalan karena kit memakai jalurnya
// sendiri.
import 'package:general/src/features/room/agora/agora_room_audio.dart';
import 'package:utd_audio_room_kit/utd_audio_room_kit.dart';

class AgoraMicBridge {
  AgoraMicBridge._privateConstructor();

  static final AgoraMicBridge instance = AgoraMicBridge._privateConstructor();

  /// Selalu false: mikrofon tidak pernah dipindahkan ke Agora.
  bool get active => false;

  /// Tidak melakukan apa-apa; biarkan kit/LiveKit yang memegang mikrofon.
  Future<bool> handOver(UTDMediaController media) async => false;

  /// Tidak melakukan apa-apa.
  Future<void> mute() async {}

  /// Tidak melakukan apa-apa.
  Future<void> stop() async {
    await AgoraRoomAudio.instance.leave();
  }
}
