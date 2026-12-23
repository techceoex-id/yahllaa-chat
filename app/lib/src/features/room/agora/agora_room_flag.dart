/// Saklar peralihan layar room. false memakai layar room asli UTD Stream
/// (modul voice room dari kit utd_audio_room_kit) dengan suara lewat Agora.
/// true memakai layar Agora sederhana (cadangan).
class AgoraRoomFlag {
  AgoraRoomFlag._();

  static bool useAgora = false;
}
