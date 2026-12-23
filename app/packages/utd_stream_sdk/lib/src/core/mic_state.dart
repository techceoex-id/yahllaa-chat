import 'dart:convert';

/// The reserved data topic of "this participant's microphone is muted although its track is not muted for the server".
///
/// While a host plays a song into the room, the media server is NOT told that the host muted the microphone (a muted track stops the audio
/// of the track, and the song with it): the microphone is silenced inside the audio library instead. Everybody else would then see the
/// host as open, so the host sends this message: `{"muted": true}`, reliable, to the whole room each time the state changes and to each
/// participant that joins while it is true. The receiver believes it only from the participant the SERVER stamped on the packet, and it
/// only ever says something about that participant. The topic never reaches the app's data stream or its events.
class UTDMicState {
  UTDMicState._();

  /// The reserved topic. It carries no engine message id, so it is handled before the duplicate check.
  static const String topic = 'utd.mic_state';

  /// A message longer than this is not a mic-state message.
  static const int maxBytes = 64;

  /// Not more than one message per this time for the same state change burst (the last state is always sent).
  static const Duration minInterval = Duration(milliseconds: 300);

  static List<int> encode(bool muted) => utf8.encode(jsonEncode({'muted': muted}));

  /// The `muted` value of [bytes], or null when it is not a valid message (too long, not JSON, no boolean `muted`).
  static bool? decode(List<int> bytes) {
    if (bytes.isEmpty || bytes.length > maxBytes) return null;
    try {
      final v = jsonDecode(utf8.decode(bytes));
      if (v is! Map) return null;
      final m = v['muted'];
      return m is bool ? m : null;
    } catch (_) {
      return null;
    }
  }
}
