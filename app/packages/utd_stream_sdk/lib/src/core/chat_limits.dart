/// Why an incoming chat message was not shown.
enum UTDChatDrop { none, tooLong, rateLimited }

/// The receiving side's chat limits (S-05): a message longer than [maxChars] is dropped, and so is every message a
/// member sends beyond [perSecond] inside any one-second window. The limits are the receiver's because chat travels
/// straight between devices; the engine stores no messages. A sender that is not named (a message from the app's own
/// backend) is judged on length only.
class UTDChatInboundLimits {
  UTDChatInboundLimits({this.maxChars = 500, this.perSecond = 5, this.window = const Duration(seconds: 1), DateTime Function()? now})
      : _now = now ?? _monotonicNow;

  // The wall clock can jump (the user, NTP, a time zone): a stopwatch cannot. Anchored once to the wall clock.
  static final Stopwatch _watch = Stopwatch()..start();
  static final DateTime _anchor = DateTime.now();
  static DateTime _monotonicNow() => _anchor.add(_watch.elapsed);

  final int maxChars;
  final int perSecond;
  final Duration window;
  final DateTime Function() _now;

  final Map<String, List<DateTime>> _seen = {};

  /// Decides on one incoming message. [senderKey] is who the room proved sent it (null: no proof).
  UTDChatDrop check(String? senderKey, String text) {
    if (text.runes.length > maxChars) return UTDChatDrop.tooLong;
    if (senderKey == null) return UTDChatDrop.none;
    final at = _now();
    final list = _seen.putIfAbsent(senderKey, () => <DateTime>[]);
    // An entry from the "future" means the clock went back: it must not hold the member out for that long.
    list.removeWhere((t) => t.isAfter(at) || at.difference(t) >= window);
    if (list.length >= perSecond) return UTDChatDrop.rateLimited;
    list.add(at);
    if (_seen.length > 2000) {
      _seen.removeWhere((_, v) => v.isEmpty || v.last.isAfter(at) || at.difference(v.last) >= window);
    }
    return UTDChatDrop.none;
  }

  /// Forget everything (a new room).
  void reset() => _seen.clear();
}
