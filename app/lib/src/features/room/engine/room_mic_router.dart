// Satu pintu untuk tombol mic room.
//
// Sebelumnya tiga tempat memanggil media.setMicrophoneEnabled langsung. Sekarang
// semuanya lewat sini supaya kit tetap tahu status mic (kursi, izin server,
// admin mute) dan suara dikirim lewat Agora bila tersedia.
import 'package:general/src/features/room/engine/agora_mic_bridge.dart';
import 'package:general/src/features/room/agora/agora_room_flag.dart';
import 'package:utd_audio_room_kit/utd_audio_room_kit.dart';

abstract final class RoomMicRouter {
  static Future<void> setEnabled({
    required UTDMediaController media,
    required bool on,
  }) async {
    // Mode Agora: suara hanya lewat jembatan room (satu mesin). Kit UTD tidak
    // tersambung dan mesin Agora kedua dulu menjatuhkan app, jadi tidak
    // disentuh sama sekali.
    final hook = AgoraRoomFlag.micHook;
    if (AgoraRoomFlag.useAgoraAudio && hook != null) {
      await hook(on);
      return;
    }

    Object? kitError;
    StackTrace? kitStack;

    // 1. Kit dulu: ini yang mengurus izin server dan status kursi.
    try {
      await media.setMicrophoneEnabled(on);
    } catch (e, s) {
      kitError = e;
      kitStack = s;
    }

    // 2. Suara: serahkan ke Agora bila bisa.
    var agora = false;
    if (on) {
      agora = await AgoraMicBridge.instance.handOver(media);
    } else {
      await AgoraMicBridge.instance.mute();
    }

    // Kalau kit gagal DAN Agora tidak bisa menggantikan, lempar seperti dulu
    // supaya tombol tetap memberi tahu user. Kalau Agora berhasil, kegagalan
    // UTD tidak perlu ditampilkan karena suara tetap jalan.
    if (kitError != null && !agora) {
      Error.throwWithStackTrace(kitError, kitStack ?? StackTrace.current);
    }
  }
}
