import 'dart:math' as math;

/// `INPUT.dir` / `SPAWN.dir`: compass degrees 0 to 359, 0 is NORTH (+y of the map), 90 is east (+x), clockwise. The shard carries the number and does not
/// interpret it; this is the definition the kit and the app's avatars share.
class CityDirection {
  CityDirection._();

  /// The rows of an 8-direction sprite sheet, in order: south (facing the camera), south-west, west, north-west, north, north-east, east, south-east.
  static const List<String> rows8 = ['s', 'sw', 'w', 'nw', 'n', 'ne', 'e', 'se'];

  /// [degrees] as 0 to 359. A value that is not a number (NaN or infinite) is 0: it never throws.
  static int normalize(num degrees) {
    if (!degrees.isFinite) return 0;
    final d = degrees.round() % 360;
    return d < 0 ? d + 360 : d;
  }

  /// The compass direction of a step ([dx] east, [dy] north) in MAP coordinates (x east, y north). A step of zero has no direction: [fallback].
  static int fromMapStep(double dx, double dy, {int fallback = 0}) {
    if (!dx.isFinite || !dy.isFinite || (dx == 0 && dy == 0)) return fallback;
    return normalize(math.atan2(dx, dy) * 180 / math.pi);
  }

  /// The row of an 8-direction sprite sheet (0 s, 1 sw, 2 w, 3 nw, 4 n, 5 ne, 6 e, 7 se) for an avatar that faces compass [dir]: `(round(dir / 45) + 4) % 8`.
  ///
  /// [cameraRotation] is how far the VIEW is turned clockwise from north-up, in degrees (0 for a top view with north up; an isometric view is usually
  /// turned by 45): an avatar that faces [dir] in the world faces `dir - cameraRotation` on the screen, and the row is chosen for that.
  static int spriteRow8(int dir, {num cameraRotation = 0}) => (((normalize(dir - cameraRotation) / 45).round()) + 4) % 8;

  /// The name of a row of [rows8].
  static String rowName(int row) => rows8[row];
}

/// `INPUT.anim`: 0 standing, 1 walking, 2 running, 3 sitting; 4 to 255 are the client's own animations (the map's `anim_ids` say which are used).
class CityAnim {
  CityAnim._();
  static const int stand = 0;
  static const int walk = 1;
  static const int run = 2;
  static const int sit = 3;
  static const int firstCustom = 4;
}
