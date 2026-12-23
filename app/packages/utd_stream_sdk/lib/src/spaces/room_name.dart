/// The one reading of a voice room name (`city/PROTOCOL.md`, "Room names"). Every place that reads a name reads it with [RoomName.parse] and by nothing else:
///
/// ```
/// name  = "~c~" city [ "~i~" n ] ( "~t" int "_" int  |  "~b~" id [ "~r~" id ] )
/// city, id = 1 to 40 of A-Z a-z 0-9 - _          (never "~")
/// n     = 2 to 20, decimal, no leading zero      (instance 1 has no "~i~" part)
/// int   = an optional "-" and 1 to 6 digits
/// ```
///
/// The shared test vector is `city/testdata/room-names.golden.json` of the engine (a copy is in `test/spaces/data`, compared by `tool/spaces/check_golden.sh`).
library;

enum RoomKind { tile, building, room }

class RoomName {
  const RoomName._({required this.city, required this.instance, required this.kind, this.tx = 0, this.ty = 0, this.building, this.room});

  final String city;

  /// 1 when the name has no `~i~` part.
  final int instance;
  final RoomKind kind;
  final int tx, ty;
  final String? building, room;

  static bool _idChar(int c) => (c >= 0x41 && c <= 0x5a) || (c >= 0x61 && c <= 0x7a) || (c >= 0x30 && c <= 0x39) || c == 0x2d || c == 0x5f;
  static bool _digit(int c) => c >= 0x30 && c <= 0x39;

  /// The parsed name, or null when the text is not a city room name (as a whole).
  static RoomName? parse(String? s) {
    if (s == null) return null;
    final u = s.codeUnits;
    var p = 0;
    bool lit(String w) {
      if (s.startsWith(w, p)) {
        p += w.length;
        return true;
      }
      return false;
    }

    String? id() {
      final st = p;
      while (p < u.length && _idChar(u[p])) {
        p++;
      }
      final n = p - st;
      return n >= 1 && n <= 40 ? s.substring(st, p) : null;
    }

    int? integer() {
      final st = p;
      if (p < u.length && u[p] == 0x2d) p++;
      final d = p;
      while (p < u.length && _digit(u[p])) {
        p++;
      }
      final nd = p - d;
      if (nd < 1 || nd > 6) return null;
      return int.parse(s.substring(st, p));
    }

    if (!lit('~c~')) return null;
    final city = id();
    if (city == null) return null;
    var instance = 1;
    if (lit('~i~')) {
      final st = p;
      while (p < u.length && _digit(u[p])) {
        p++;
      }
      final n = p - st;
      if (n < 1 || n > 2 || u[st] == 0x30) return null;
      instance = int.parse(s.substring(st, p));
      if (instance < 2 || instance > 20) return null;
    }
    if (lit('~t')) {
      final x = integer();
      if (x == null || !lit('_')) return null;
      final y = integer();
      if (y == null || p != u.length) return null;
      return RoomName._(city: city, instance: instance, kind: RoomKind.tile, tx: x, ty: y);
    }
    if (lit('~b~')) {
      final building = id();
      if (building == null) return null;
      if (lit('~r~')) {
        final room = id();
        if (room == null || p != u.length) return null;
        return RoomName._(city: city, instance: instance, kind: RoomKind.room, building: building, room: room);
      }
      if (p != u.length) return null;
      return RoomName._(city: city, instance: instance, kind: RoomKind.building, building: building);
    }
    return null;
  }
}
