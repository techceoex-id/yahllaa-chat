/// Saklar peralihan layar room.
/// true  = layar room berbasis Agora (tata letak gaya UTD: latar room, kursi
///         mode UTD, bottom bar ikon) — dipakai karena proyek UTD Stream
///         suspended sehingga token UTD tidak bisa dibuat.
/// false = layar room asli kit UTD Stream (butuh token dari engine UTD).
class AgoraRoomFlag {
  AgoraRoomFlag._();

  static bool useAgora = false;
}
