/// Saklar peralihan layar room. Selama masa uji, true memakai layar Agora;
/// false mengembalikan layar kit UTD seperti semula (satu baris, tanpa
/// menyentuh berkas lain).
class AgoraRoomFlag {
  AgoraRoomFlag._();

  static bool useAgora = false;
}
