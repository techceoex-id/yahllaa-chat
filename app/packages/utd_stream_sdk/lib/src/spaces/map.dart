import 'dart:convert';
import 'dart:math' as math;

/// The map of a city, `city.map.v1` (`city/map.v1.schema.json` of the engine), as the app's server stores it with `PUT /api/v1/city/{id}/map`. This
/// loader reads the file the app gives its clients and checks it the way the schema says (unknown fields, limits, ids, counts), and answers the
/// questions a client asks while it walks (inside the bounds? blocked? which building? near which entrance?). The shard is the authority on
/// movement; this is for the client's own prediction and for drawing.
///
/// A shape is an AABB `{"min":[x,y],"max":[x,y]}` or a polygon `{"polygon":[[x,y],...]}` (3 to 64 points). A point is `[x, y]` in a 2D map and `[x, y, z]`
/// in a 3D one; the kit keeps x and y. Anything the schema does not allow is a [CityMapException] with the path of the field, never a guess.
class CityMapException implements FormatException {
  CityMapException(this.path, this.message);
  final String path;
  @override
  final String message;
  @override
  int? get offset => null;
  @override
  dynamic get source => null;
  @override
  String toString() => 'CityMapException: $path: $message';
}

abstract class CityShape {
  const CityShape();

  bool contains(double x, double y);

  /// The smallest AABB around the shape: (minX, minY, maxX, maxY).
  (double, double, double, double) get bbox;

  /// True when the segment from (x1, y1) to (x2, y2) touches the shape (its border counts).
  bool intersectsSegment(double x1, double y1, double x2, double y2);

  /// The corners of the shape in order (an AABB has four).
  List<(double, double)> get outline;

  /// 0 when the point is inside the shape or on its border (the border BELONGS to the shape, for a box and a polygon), else the distance to it.
  double distanceTo(double x, double y) {
    if (contains(x, y)) return 0;
    final o = outline;
    var best = double.infinity;
    for (var i = 0, j = o.length - 1; i < o.length; j = i++) {
      best = math.min(best, _distToSegment(x, y, o[j].$1, o[j].$2, o[i].$1, o[i].$2));
    }
    return best;
  }

  /// True when the two shapes share a point (one inside the other, or their borders touch).
  bool overlaps(CityShape other) {
    final a = outline, b = other.outline;
    for (var i = 0, j = a.length - 1; i < a.length; j = i++) {
      for (var k = 0, l = b.length - 1; k < b.length; l = k++) {
        if (_segmentsTouch(a[j].$1, a[j].$2, a[i].$1, a[i].$2, b[l].$1, b[l].$2, b[k].$1, b[k].$2)) return true;
      }
    }
    return contains(b.first.$1, b.first.$2) || other.contains(a.first.$1, a.first.$2);
  }

  static CityShape fromJson(Object? j, String path, [int dims = 2]) {
    if (j is! Map<String, dynamic>) throw CityMapException(path, 'a shape is an object');
    final keys = j.keys.toSet();
    if (!(keys.length == 1 && keys.contains('polygon')) && !(keys.length == 2 && keys.containsAll(['min', 'max']))) {
      throw CityMapException(path, 'a shape is {"min","max"} or {"polygon"} and nothing else (got ${keys.join(', ')})');
    }
    if (j.containsKey('polygon')) {
      final p = j['polygon'];
      if (p is! List || p.length < 3 || p.length > 64) throw CityMapException('$path.polygon', 'a polygon has 3 to 64 points');
      // a polygon point is always [x, y]: the zone is the footprint over every height
      return CityPolygon([for (var i = 0; i < p.length; i++) _point(p[i], '$path.polygon[$i]', 2)]);
    }
    if (j.containsKey('min') && j.containsKey('max')) {
      final a = _point(j['min'], '$path.min', dims), b = _point(j['max'], '$path.max', dims);
      if (b.$1 <= a.$1 || b.$2 <= a.$2) throw CityMapException(path, 'every component of min must be smaller than max');
      return CityAabb(a.$1, a.$2, b.$1, b.$2);
    }
    throw CityMapException(path, 'unknown shape (expected {"min","max"} or {"polygon"})');
  }
}

class CityAabb extends CityShape {
  const CityAabb(this.minX, this.minY, this.maxX, this.maxY);
  final double minX, minY, maxX, maxY;

  @override
  bool contains(double x, double y) => x >= minX && x <= maxX && y >= minY && y <= maxY;

  @override
  (double, double, double, double) get bbox => (minX, minY, maxX, maxY);

  @override
  List<(double, double)> get outline => [(minX, minY), (maxX, minY), (maxX, maxY), (minX, maxY)];

  @override
  bool intersectsSegment(double x1, double y1, double x2, double y2) {
    // Liang-Barsky, inclusive
    var t0 = 0.0, t1 = 1.0;
    final dx = x2 - x1, dy = y2 - y1;
    bool clip(double p, double q) {
      if (p == 0) return q >= 0;
      final t = q / p;
      if (p < 0) {
        if (t > t1) return false;
        if (t > t0) t0 = t;
      } else {
        if (t < t0) return false;
        if (t < t1) t1 = t;
      }
      return true;
    }

    return clip(-dx, x1 - minX) && clip(dx, maxX - x1) && clip(-dy, y1 - minY) && clip(dy, maxY - y1);
  }
}

class CityPolygon extends CityShape {
  const CityPolygon(this.points);
  final List<(double, double)> points;

  @override
  bool contains(double x, double y) {
    // the border belongs to the polygon, as it does to a box
    for (var i = 0, j = points.length - 1; i < points.length; j = i++) {
      if (_distToSegment(x, y, points[j].$1, points[j].$2, points[i].$1, points[i].$2) < 1e-9) return true;
    }
    var inside = false;
    for (var i = 0, j = points.length - 1; i < points.length; j = i++) {
      final (xi, yi) = points[i];
      final (xj, yj) = points[j];
      if ((yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) inside = !inside;
    }
    return inside;
  }

  @override
  (double, double, double, double) get bbox {
    var a = double.infinity, b = double.infinity, c = -double.infinity, d = -double.infinity;
    for (final (x, y) in points) {
      a = math.min(a, x);
      b = math.min(b, y);
      c = math.max(c, x);
      d = math.max(d, y);
    }
    return (a, b, c, d);
  }

  @override
  List<(double, double)> get outline => points;

  @override
  bool intersectsSegment(double x1, double y1, double x2, double y2) {
    if (contains(x1, y1) || contains(x2, y2)) return true;
    for (var i = 0, j = points.length - 1; i < points.length; j = i++) {
      if (_segmentsTouch(x1, y1, x2, y2, points[j].$1, points[j].$2, points[i].$1, points[i].$2)) return true;
    }
    return false;
  }
}

double _distToSegment(double px, double py, double ax, double ay, double bx, double by) {
  final dx = bx - ax, dy = by - ay;
  final len2 = dx * dx + dy * dy;
  final t = len2 == 0 ? 0.0 : (((px - ax) * dx + (py - ay) * dy) / len2).clamp(0.0, 1.0);
  return math.sqrt(math.pow(px - (ax + t * dx), 2) + math.pow(py - (ay + t * dy), 2));
}

double _cross(double ax, double ay, double bx, double by, double cx, double cy) => (bx - ax) * (cy - ay) - (by - ay) * (cx - ax);

bool _onSegment(double ax, double ay, double bx, double by, double px, double py) =>
    px >= math.min(ax, bx) && px <= math.max(ax, bx) && py >= math.min(ay, by) && py <= math.max(ay, by);

/// Whether the segments AB and CD touch (an endpoint on the other segment counts).
bool _segmentsTouch(double ax, double ay, double bx, double by, double cx, double cy, double dx, double dy) {
  final d1 = _cross(cx, cy, dx, dy, ax, ay), d2 = _cross(cx, cy, dx, dy, bx, by);
  final d3 = _cross(ax, ay, bx, by, cx, cy), d4 = _cross(ax, ay, bx, by, dx, dy);
  if (((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) && ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0))) return true;
  if (d1 == 0 && _onSegment(cx, cy, dx, dy, ax, ay)) return true;
  if (d2 == 0 && _onSegment(cx, cy, dx, dy, bx, by)) return true;
  if (d3 == 0 && _onSegment(ax, ay, bx, by, cx, cy)) return true;
  if (d4 == 0 && _onSegment(ax, ay, bx, by, dx, dy)) return true;
  return false;
}

/// A point is [x, y] in a 2D map and [x, y, z] in a 3D one (the same length as `dims`); the kit keeps x and y.
(double, double) _point(Object? j, String path, int dims) {
  if (j is! List || j.length != dims || j.any((e) => e is! num)) throw CityMapException(path, 'a point is ${dims == 2 ? '[x, y]' : '[x, y, z]'} (numbers)');
  if (j.any((e) => !(e as num).isFinite || e.abs() > 100000)) throw CityMapException(path, 'a coordinate is a finite number of at most 100000 m');
  return ((j[0] as num).toDouble(), (j[1] as num).toDouble());
}

/// An optional field: absent is fine, `null` is not (the schema has no null: leave the field out).
Object? _opt(Map<String, dynamic> m, String key, String path) {
  final v = m[key];
  if (v == null && m.containsKey(key)) throw CityMapException(path.isEmpty ? key : '$path.$key', 'null is not a value (leave the field out)');
  return v;
}

final _idRe = RegExp(r'^[A-Za-z0-9_-]{1,40}$');
String _id(Object? j, String path) {
  if (j is! String || !_idRe.hasMatch(j)) throw CityMapException(path, 'an id is 1 to 40 of A-Z a-z 0-9 - _');
  return j;
}

double _num(Object? j, String path) {
  if (j is! num) throw CityMapException(path, 'a number is required');
  final v = j.toDouble();
  if (!v.isFinite) throw CityMapException(path, 'out of range');
  return v;
}

/// An entrance of a building: where a user may ask to enter, and where he stands inside and outside after it.
class CityEntrance {
  const CityEntrance({required this.x, required this.y, required this.radius, required this.spawnInside, required this.spawnOutside});
  final double x, y, radius;

  /// Where the player stands after ENTER_OK (inside the zone) and after leaving by this entrance (outside).
  final (double, double) spawnInside, spawnOutside;
}

/// A place on the street where a player who walks into the circle is moved to [targetX], [targetY] (a lift, a door between two areas).
class CityPortal {
  const CityPortal({required this.id, required this.x, required this.y, required this.radius, required this.targetX, required this.targetY});
  final String id;
  final double x, y, radius, targetX, targetY;
}

/// Who may enter a building. `public` anybody, `callback` the app's server decides, `deny` nobody.
class CityBuildingAccess {
  const CityBuildingAccess({required this.mode, this.capacity = 50, this.callbackTtlSeconds});
  final String mode;

  /// At most this many people inside at once (default 50).
  final int capacity;

  /// `callback` only: how long an answer is remembered for the same person and building (default 10).
  final int? callbackTtlSeconds;
}

/// The `audio_room` of a building (all optional): the title shown when the owner's server gives none (at most 80 bytes of UTF-8), and how many people
/// may speak at once (default 20, at most 20 and not above the capacity; the rest of the people in the building listen).
class CityAudioRoomSettings {
  const CityAudioRoomSettings({this.title, this.maxPublishers = 20});
  final String? title;
  final int maxPublishers;
}

class CityBuilding {
  const CityBuilding({required this.id, required this.shape, required this.entrances, required this.access, this.audioRoom = const CityAudioRoomSettings()});
  final String id;
  final CityShape shape;
  final List<CityEntrance> entrances;
  final CityBuildingAccess access;
  final CityAudioRoomSettings audioRoom;
}

class CityMode {
  const CityMode({required this.name, required this.speedMps, this.allowedZones = const []});
  final String name;
  final double speedMps;
  final List<String> allowedZones;
}

class CityMap {
  CityMap._({
    required this.cityId,
    required this.version,
    required this.dims,
    required this.view,
    required this.minX,
    required this.minY,
    required this.maxX,
    required this.maxY,
    required this.spawn,
    required this.limits,
    required this.modes,
    required this.buildings,
    required this.portals,
    required this.blocked,
    required this.animIds,
  });

  final String cityId;

  /// Assigned by the engine on upload (null in a file that has not been uploaded yet).
  final int? version;

  /// 2 or 3: whether the world has a z.
  final int dims;

  /// Informative only (`iso`, `top`, `side`, `free`): how the app draws the city.
  final String? view;
  final double minX, minY, maxX, maxY;

  /// Where a new player starts.
  final (double, double) spawn;

  /// `walk_mps` (always there), `run_mps`, `vehicle_mps`, ...
  final Map<String, double> limits;
  final List<CityMode> modes;
  final List<CityBuilding> buildings;
  final List<CityPortal> portals;
  final List<CityShape> blocked;
  final List<int> animIds;

  double get width => maxX - minX;
  double get height => maxY - minY;

  /// The engine refuses a map larger than 2 MB: so does the loader (in bytes).
  static const int maxBytes = 2 * 1024 * 1024;

  factory CityMap.parse(String json) {
    if (utf8.encode(json).length > maxBytes) throw CityMapException(r'$', 'the map is larger than 2 MB');
    final Object? j;
    try {
      j = jsonDecode(json);
    } on FormatException catch (e) {
      throw CityMapException(r'$', 'not JSON: ${e.message}');
    }
    return CityMap.fromJson(j);
  }

  factory CityMap.fromJson(Object? j) {
    try {
      return _fromJson(j);
    } on CityMapException {
      rethrow;
    } on TypeError catch (e) {
      throw CityMapException(r'$', 'a field has the wrong type ($e)');
    } on UnsupportedError catch (e) {
      throw CityMapException(r'$', 'a field has an unsupported value (${e.message})');
    } on RangeError catch (e) {
      throw CityMapException(r'$', 'a field is out of range (${e.message})');
    }
  }

  static CityMap _fromJson(Object? j) {
    if (j is! Map<String, dynamic>) throw CityMapException(r'$', 'the map is an object');
    const top = {'city_id', 'version', 'units', 'dims', 'view', 'bounds', 'spawn', 'limits', 'modes', 'zones', 'portals', 'blocked', 'anim_ids'};
    for (final k in j.keys) {
      if (!top.contains(k)) throw CityMapException(k, 'unknown field (map.v1 allows only ${top.join(', ')})');
    }
    for (final k in const ['city_id', 'units', 'dims', 'bounds', 'spawn', 'limits']) {
      if (!j.containsKey(k)) throw CityMapException(k, 'required');
    }
    if (j['units'] != 'm') throw CityMapException('units', 'only metres are supported (got ${j['units']})');
    final dims = j['dims'];
    if (dims is! int || (dims != 2 && dims != 3)) throw CityMapException('dims', 'dims is the integer 2 or 3');
    final d = dims;
    final cityId = _id(j['city_id'], 'city_id');
    final version = _opt(j, 'version', '');
    if (version != null && (version is! int || version < 1)) throw CityMapException('version', 'version is an integer from 1 (assigned by the engine)');
    final view = _opt(j, 'view', '');
    if (view != null && (view is! String || !const ['iso', 'top', 'side', 'free'].contains(view))) throw CityMapException('view', 'iso, top, side or free');

    final b = j['bounds'];
    if (b is! Map<String, dynamic> || b.length != 2 || !b.containsKey('min') || !b.containsKey('max')) {
      throw CityMapException('bounds', 'bounds is {"min":[...],"max":[...]} and nothing else');
    }
    final bmin = _point(b['min'], 'bounds.min', d), bmax = _point(b['max'], 'bounds.max', d);
    if (bmax.$1 <= bmin.$1 || bmax.$2 <= bmin.$2) throw CityMapException('bounds', 'every component of min must be smaller than max');
    bool inB(double x, double y) => x >= bmin.$1 && x <= bmax.$1 && y >= bmin.$2 && y <= bmax.$2;

    final spawn = _point(j['spawn'], 'spawn', d);
    if (!inB(spawn.$1, spawn.$2)) throw CityMapException('spawn', 'outside the bounds');

    final limitsRaw = j['limits'];
    if (limitsRaw is! Map<String, dynamic>) throw CityMapException('limits', 'limits is an object');
    const maxima = {'walk_mps': 1.5, 'run_mps': 4.5, 'vehicle_mps': 20.0, 'max_climb_mps': 20.0, 'max_fall_mps': 50.0};
    final limits = <String, double>{};
    for (final e in limitsRaw.entries) {
      final cap = maxima[e.key];
      if (cap == null) throw CityMapException('limits.${e.key}', 'unknown limit');
      final v = _num(e.value, 'limits.${e.key}');
      if (v <= 0 || v > cap) throw CityMapException('limits.${e.key}', 'must be above 0 and at most $cap (what the engine allows)');
      limits[e.key] = v;
    }
    if (!limits.containsKey('walk_mps')) throw CityMapException('limits.walk_mps', 'required');

    final modesRaw = _opt(j, 'modes', '') ?? const [];
    if (modesRaw is! List || modesRaw.length > 8) throw CityMapException('modes', 'a list of at most 8');
    final modes = <CityMode>[];
    for (var i = 0; i < modesRaw.length; i++) {
      final m = modesRaw[i];
      if (m is! Map<String, dynamic>) throw CityMapException('modes[$i]', 'a mode is an object');
      if (!const ['walk', 'run', 'vehicle'].contains(m['name'])) throw CityMapException('modes[$i].name', 'walk, run or vehicle');
      for (final k in m.keys) {
        if (!const {'name', 'speed_mps', 'allowed_zones'}.contains(k)) throw CityMapException('modes[$i].$k', 'unknown field');
      }
      final zones = _opt(m, 'allowed_zones', 'modes[$i]') ?? const [];
      if (zones is! List || zones.length > 1000 || zones.toSet().length != zones.length) throw CityMapException('modes[$i].allowed_zones', 'a list of unique zone ids or "*"');
      for (var k = 0; k < zones.length; k++) {
        if (zones[k] != '*') _id(zones[k], 'modes[$i].allowed_zones[$k]');
      }
      final speed = _num(m['speed_mps'], 'modes[$i].speed_mps');
      if (speed <= 0 || speed > 20) throw CityMapException('modes[$i].speed_mps', 'above 0 and at most 20');
      modes.add(CityMode(name: m['name'] as String, speedMps: speed, allowedZones: List<String>.from(zones)));
    }

    final zonesRaw = _opt(j, 'zones', '') ?? const [];
    if (zonesRaw is! List || zonesRaw.length > 1000) throw CityMapException('zones', 'a list of at most 1000');
    final buildings = <CityBuilding>[];
    final seen = <String>{};
    for (var i = 0; i < zonesRaw.length; i++) {
      final p = 'zones[$i]';
      final z = zonesRaw[i];
      if (z is! Map<String, dynamic>) throw CityMapException(p, 'a zone is an object');
      for (final k in z.keys) {
        if (!const {'id', 'bounds', 'entrances', 'access', 'audio_room'}.contains(k)) throw CityMapException('$p.$k', 'unknown field');
      }
      for (final k in const ['id', 'bounds', 'entrances', 'access']) {
        if (!z.containsKey(k)) throw CityMapException('$p.$k', 'required');
      }
      final id = _id(z['id'], '$p.id');
      if (!seen.add(id)) throw CityMapException('$p.id', 'duplicate building id $id');
      final shape = CityShape.fromJson(z['bounds'], '$p.bounds', d);
      final entrancesRaw = z['entrances'];
      if (entrancesRaw is! List || entrancesRaw.isEmpty || entrancesRaw.length > 16) throw CityMapException('$p.entrances', 'a list of 1 to 16 entrances');
      final entrances = <CityEntrance>[];
      for (var k = 0; k < entrancesRaw.length; k++) {
        final e = entrancesRaw[k];
        final ep = '$p.entrances[$k]';
        if (e is! Map<String, dynamic>) throw CityMapException(ep, 'an entrance is an object');
        for (final key in const ['pos', 'radius', 'spawn_inside', 'spawn_outside']) {
          if (!e.containsKey(key)) throw CityMapException('$ep.$key', 'required');
        }
        for (final key in e.keys) {
          if (!const {'pos', 'radius', 'spawn_inside', 'spawn_outside'}.contains(key)) throw CityMapException('$ep.$key', 'unknown field');
        }
        final pos = _point(e['pos'], '$ep.pos', d);
        final radius = _num(e['radius'], '$ep.radius');
        if (radius <= 0 || radius > 20) throw CityMapException('$ep.radius', 'above 0 and at most 20');
        entrances.add(CityEntrance(
          x: pos.$1,
          y: pos.$2,
          radius: radius,
          spawnInside: _point(e['spawn_inside'], '$ep.spawn_inside', d),
          spawnOutside: _point(e['spawn_outside'], '$ep.spawn_outside', d),
        ));
      }
      final a = z['access'];
      if (a is! Map<String, dynamic>) throw CityMapException('$p.access', 'access is an object');
      final mode = a['mode'];
      if (mode != 'public' && mode != 'callback' && mode != 'deny') throw CityMapException('$p.access.mode', 'public, callback or deny');
      for (final k in a.keys) {
        if (!const {'mode', 'capacity', 'callback_ttl_s'}.contains(k)) throw CityMapException('$p.access.$k', 'unknown field');
      }
      final capacity = _opt(a, 'capacity', '$p.access');
      if (capacity != null && (capacity is! int || capacity < 1 || capacity > 100)) throw CityMapException('$p.access.capacity', 'an integer from 1 to 100');
      final ttl = _opt(a, 'callback_ttl_s', '$p.access');
      if (ttl != null) {
        if (mode != 'callback') throw CityMapException('$p.access.callback_ttl_s', 'only for mode callback');
        if (ttl is! int || ttl < 1 || ttl > 300) throw CityMapException('$p.access.callback_ttl_s', 'an integer from 1 to 300');
      }
      final ar = _opt(z, 'audio_room', p) ?? const <String, dynamic>{};
      if (ar is! Map<String, dynamic>) throw CityMapException('$p.audio_room', 'audio_room is an object');
      for (final k in ar.keys) {
        if (!const {'title', 'max_publishers'}.contains(k)) throw CityMapException('$p.audio_room.$k', 'unknown field');
      }
      final title = _opt(ar, 'title', '$p.audio_room');
      if (title != null && (title is! String || utf8.encode(title).length > 80)) throw CityMapException('$p.audio_room.title', 'text of at most 80 bytes of UTF-8');
      final maxPub = _opt(ar, 'max_publishers', '$p.audio_room');
      final cap = (capacity as int?) ?? 50;
      if (maxPub != null && (maxPub is! int || maxPub < 1 || maxPub > 20 || maxPub > cap)) {
        throw CityMapException('$p.audio_room.max_publishers', 'an integer from 1 to 20, not above the capacity ($cap)');
      }
      buildings.add(CityBuilding(
        id: id,
        shape: shape,
        entrances: entrances,
        access: CityBuildingAccess(mode: mode as String, capacity: capacity ?? 50, callbackTtlSeconds: (ttl as int?) ?? (mode == 'callback' ? 10 : null)),
        audioRoom: CityAudioRoomSettings(title: title as String?, maxPublishers: (maxPub as int?) ?? 20),
      ));
    }

    final portalsRaw = _opt(j, 'portals', '') ?? const [];
    if (portalsRaw is! List || portalsRaw.length > 1000) throw CityMapException('portals', 'a list of at most 1000');
    final portals = <CityPortal>[];
    for (var i = 0; i < portalsRaw.length; i++) {
      final p = portalsRaw[i];
      final pp = 'portals[$i]';
      if (p is! Map<String, dynamic>) throw CityMapException(pp, 'a portal is an object');
      for (final k in const ['id', 'pos', 'radius', 'target']) {
        if (!p.containsKey(k)) throw CityMapException('$pp.$k', 'required');
      }
      for (final k in p.keys) {
        if (!const {'id', 'pos', 'radius', 'target'}.contains(k)) throw CityMapException('$pp.$k', 'unknown field');
      }
      final pos = _point(p['pos'], '$pp.pos', d), target = _point(p['target'], '$pp.target', d);
      final radius = _num(p['radius'], '$pp.radius');
      if (radius <= 0 || radius > 50) throw CityMapException('$pp.radius', 'above 0 and at most 50');
      portals.add(CityPortal(id: _id(p['id'], '$pp.id'), x: pos.$1, y: pos.$2, radius: radius, targetX: target.$1, targetY: target.$2));
    }
    final blockedRaw = _opt(j, 'blocked', '') ?? const [];
    if (blockedRaw is! List || blockedRaw.length > 5000) throw CityMapException('blocked', 'a list of at most 5000 shapes');
    final blocked = [for (var i = 0; i < blockedRaw.length; i++) CityShape.fromJson(blockedRaw[i], 'blocked[$i]', d)];
    final anim = _opt(j, 'anim_ids', '') ?? const [];
    if (anim is! List || anim.length > 252 || anim.toSet().length != anim.length || anim.any((e) => e is! int || e < 4 || e > 255)) {
      throw CityMapException('anim_ids', 'up to 252 unique integers from 4 to 255 (0 to 3 are not listed)');
    }

    for (var bi = 0; bi < buildings.length; bi++) {
      final bd = buildings[bi];
      final (zx0, zy0, zx1, zy1) = bd.shape.bbox;
      if (zx0 < bmin.$1 || zy0 < bmin.$2 || zx1 > bmax.$1 || zy1 > bmax.$2) throw CityMapException('zones[$bi].bounds', 'must lie inside the map bounds');
      if (bd.shape.contains(spawn.$1, spawn.$2)) throw CityMapException('spawn', 'must be outside every zone (it is inside ${bd.id})');
      for (var bj = 0; bj < bi; bj++) {
        final other = buildings[bj];
        final (ox0, oy0, ox1, oy1) = other.shape.bbox;
        if (ox1 < zx0 || ox0 > zx1 || oy1 < zy0 || oy0 > zy1) continue;
        if (bd.shape.overlaps(other.shape)) throw CityMapException('zones[$bi].bounds', 'overlaps the building ${other.id} (zones[$bj])');
      }
      for (var k = 0; k < bd.entrances.length; k++) {
        final e = bd.entrances[k];
        final ep = 'zones[$bi].entrances[$k]';
        if (bd.shape.contains(e.x, e.y)) throw CityMapException('$ep.pos', 'the door is on the street, outside the zone bounds');
        if (bd.shape.distanceTo(e.x, e.y) > 5) throw CityMapException('$ep.pos', 'the door must be within 5 m of the zone bounds');
        if (!bd.shape.contains(e.spawnInside.$1, e.spawnInside.$2)) throw CityMapException('$ep.spawn_inside', 'must be inside the zone bounds');
        if (bd.shape.contains(e.spawnOutside.$1, e.spawnOutside.$2) || blocked.any((sh) => sh.contains(e.spawnOutside.$1, e.spawnOutside.$2))) {
          throw CityMapException('$ep.spawn_outside', 'must be outside the zone bounds and outside every blocked shape');
        }
      }
    }
    if (blocked.any((sh) => sh.contains(spawn.$1, spawn.$2))) throw CityMapException('spawn', 'must be outside every blocked shape');

    return CityMap._(
      cityId: cityId,
      version: version as int?,
      dims: d,
      view: view as String?,
      minX: bmin.$1,
      minY: bmin.$2,
      maxX: bmax.$1,
      maxY: bmax.$2,
      spawn: spawn,
      limits: limits,
      modes: modes,
      buildings: buildings,
      portals: portals,
      blocked: blocked,
      animIds: List<int>.from(anim),
    );
  }

  bool inBounds(double x, double y) => x >= minX && x <= maxX && y >= minY && y <= maxY;

  /// True when the point is inside a blocked area (the boxes of the shapes are checked first: a map has up to 5000).
  bool isBlocked(double x, double y) {
    for (var i = 0; i < blocked.length; i++) {
      final b = _blockedBoxes[i];
      if (x < b.$1 || x > b.$3 || y < b.$2 || y > b.$4) continue;
      if (blocked[i].contains(x, y)) return true;
    }
    return false;
  }

  /// True when the straight path from ([x1], [y1]) to ([x2], [y2]) touches a blocked shape (a thin wall is not stepped over). A shape that contains the
  /// START of the path is ignored (the user is in it and may walk out of it); every other shape counts.
  bool pathBlocked(double x1, double y1, double x2, double y2) {
    final minX = math.min(x1, x2), minY = math.min(y1, y2), maxX = math.max(x1, x2), maxY = math.max(y1, y2);
    for (var i = 0; i < blocked.length; i++) {
      final b = _blockedBoxes[i];
      if (maxX < b.$1 || minX > b.$3 || maxY < b.$2 || minY > b.$4) continue;
      if (x1 >= b.$1 && x1 <= b.$3 && y1 >= b.$2 && y1 <= b.$4 && blocked[i].contains(x1, y1)) continue;
      if (blocked[i].intersectsSegment(x1, y1, x2, y2)) return true;
    }
    return false;
  }

  late final List<(double, double, double, double)> _blockedBoxes = [for (final sh in blocked) sh.bbox];

  /// A point the user may stand on as far as the map says: inside the bounds and not blocked. (A building the user is not inside is not
  /// checked here: the shard decides who may be in a private building.)
  bool isWalkable(double x, double y) => inBounds(x, y) && !isBlocked(x, y);

  /// The building whose bounds contain the point, or null.
  CityBuilding? buildingAt(double x, double y) {
    for (final b in buildings) {
      if (b.shape.contains(x, y)) return b;
    }
    return null;
  }

  /// The nearest entrance (of any building) within its own radius of the point, or null.
  ({CityBuilding building, CityEntrance entrance})? entranceNear(double x, double y) {
    ({CityBuilding building, CityEntrance entrance})? best;
    var bestD = double.infinity;
    for (final b in buildings) {
      for (final e in b.entrances) {
        final d = math.sqrt(math.pow(e.x - x, 2) + math.pow(e.y - y, 2));
        if (d <= e.radius && d < bestD) {
          bestD = d;
          best = (building: b, entrance: e);
        }
      }
    }
    return best;
  }

  CityBuilding? building(String id) {
    for (final b in buildings) {
      if (b.id == id) return b;
    }
    return null;
  }

  /// Moves from ([x], [y]) toward ([toX], [toY]) as far as the map allows: the whole step if the PATH is clear (a thin wall is not stepped over) and it
  /// stays inside the bounds, else one axis at a time (sliding along a wall), else it stays. A user who stands inside a blocked shape (a map that changed
  /// under him) may walk out of it: only the shape he is in is ignored, every other wall is checked as usual. For the client's own prediction; the shard decides.
  (double, double) slide(double x, double y, double toX, double toY) {
    bool clear(double tx, double ty) => inBounds(tx, ty) && !pathBlocked(x, y, tx, ty);
    if (clear(toX, toY)) return (toX, toY);
    if (clear(toX, y)) return (toX, y);
    if (clear(x, toY)) return (x, toY);
    return (x, y);
  }
}
