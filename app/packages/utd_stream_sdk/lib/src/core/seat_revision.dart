/// Decides whether a seat snapshot is newer than what the app already shows.
///
/// The engine stamps every seat snapshot with a monotonic `rev` and, since the engine that added it, with a `room_epoch`: which
/// OPENING of the room it belongs to (it changes when a room is closed and opened again under the same name and is constant for
/// the life of one room). Snapshots do not arrive in order (the token answer, the room metadata read at connect, a REST read,
/// each `_seat_update`), so an older one must not overwrite a newer one. Three rules keep that from turning into "the grid never
/// shows the new room":
///
/// - **A different `room_epoch` is a new room:** the remembered `rev` is forgotten and the snapshot is accepted.
/// - **After a reconnect the first snapshot is accepted whatever its `rev`:** the room may have been closed and opened again
///   while the session was away, and an engine that predates `room_epoch` restarted its counter then. Only that first one: the
///   guard is back on right after it.
/// - **No `rev` (an engine older than the guard) is always accepted;** the guard never makes a client worse against a backend
///   that predates it. Equal revisions are accepted too (two concurrent syncs report the same value).
class UTDSeatRevisionGuard {
  int _rev = -1;
  int? _epoch;
  bool _afterReconnect = false;

  /// The highest `rev` applied so far, or -1.
  int get appliedRev => _rev;

  /// The `room_epoch` of the room being shown, or null while unknown (an engine that does not send it).
  int? get epoch => _epoch;

  /// Whether to apply a snapshot with [rev] and [roomEpoch], and remember it when it is applied.
  bool accept({int? rev, int? roomEpoch}) {
    if (roomEpoch != null && _epoch != null && roomEpoch != _epoch) {
      // A new opening of the room: nothing remembered about the old one applies.
      _rev = -1;
      _afterReconnect = false;
    }
    if (roomEpoch != null) _epoch = roomEpoch;
    if (rev == null) return true;
    if (rev < _rev && !_afterReconnect) return false;
    _afterReconnect = false;
    _rev = rev;
    return true;
  }

  /// The session was reconnected: the next snapshot is accepted as a fresh one.
  void noteReconnect() => _afterReconnect = true;

  /// A different room: forget everything.
  void reset() {
    _rev = -1;
    _epoch = null;
    _afterReconnect = false;
  }
}
