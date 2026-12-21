/// Saklar peralihan layar room. Selama masa uji, true memakai layar Agora;
/// false mengembalikan layar kit UTD seperti semula (satu baris, tanpa
/// menyentuh berkas lain).
class AgoraRoomFlag {
  AgoraRoomFlag._();

  static bool useAgora = false;

  /// Suara lewat Agora di bawah layar kit UTD; tampilan tidak berubah.
  static bool useAgoraAudio = true;

  /// Diisi layar room: menyalakan atau membisukan mic lewat satu-satunya
  /// mesin Agora room. Null bila layar room belum/ sudah tidak aktif.
  static Future<void> Function(bool on)? micHook;
}
