/// The four canonical product types, mirroring the engine taxonomy. The [wire]
/// value is the exact string the engine expects in the `type` field of the
/// token route (or derives, for calls).
///
/// One `app_id` and one server-side token endpoint work for every type the
/// project enabled; the type is chosen per session, never per credential.
enum UTDStreamType {
  /// 1:1 audio call. Session: `UTDCallSession`.
  audioCall('audio_call'),

  /// 1:1 audio + video call. Session: `UTDCallSession`.
  videoCall('video_call'),

  /// One host, unlimited viewers, engine-uncapped co-publishers. Session:
  /// `UTDLiveStreamSession`.
  liveStream('live_stream'),

  /// Seat-based speakers + listeners. Session: `UTDAudioRoomSession`.
  audioRoom('audio_room');

  const UTDStreamType(this.wire);

  /// The exact string the engine expects on the wire (e.g. `'audio_room'`).
  final String wire;

  /// Whether this is a 1:1 call type (`audioCall` or `videoCall`).
  bool get isCall => this == UTDStreamType.audioCall || this == UTDStreamType.videoCall;

  /// Whether this type carries video (`videoCall` or `liveStream`).
  bool get hasVideo => this == UTDStreamType.videoCall || this == UTDStreamType.liveStream;
}
