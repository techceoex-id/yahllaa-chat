import 'dart:convert';

import 'direction.dart';

class CitySpriteException implements FormatException {
  CitySpriteException(this.path, this.message);
  final String path;
  @override
  final String message;
  @override
  int? get offset => null;
  @override
  dynamic get source => null;
  @override
  String toString() => 'CitySpriteException: $path: $message';
}

/// One animation of a sprite sheet: the columns it plays in order (all in the avatar's row), the frames per second, and whether it loops.
class CitySpriteAnimation {
  const CitySpriteAnimation({required this.columns, required this.fps, required this.loop});
  final List<int> columns;
  final double fps;
  final bool loop;
}

/// `sprites.json` of the avatar sheets: every sheet has the same layout, [columns] frames across and [rows] directions down, each frame [frameWidth] by
/// [frameHeight] pixels, with the feet at ([anchorX], [anchorY]) inside a frame and an avatar [avatarHeightPx] tall. The rows are the 8 directions in the
/// order of [CityDirection.rows8]; the animations name the columns to play. The sheets are the image files by name.
class CitySpriteSheetInfo {
  CitySpriteSheetInfo._({
    required this.frameWidth,
    required this.frameHeight,
    required this.columns,
    required this.rows,
    required this.anchorX,
    required this.anchorY,
    required this.avatarHeightPx,
    required this.animations,
    required this.sheets,
  });

  final int frameWidth, frameHeight, columns, rows;

  /// The feet, in pixels inside a frame.
  final double anchorX, anchorY;
  final double avatarHeightPx;
  final Map<String, CitySpriteAnimation> animations;

  /// Sheet name to image file.
  final Map<String, String> sheets;

  List<String> get sheetNames => sheets.keys.toList();

  factory CitySpriteSheetInfo.parse(String json) {
    final Object? j;
    try {
      j = jsonDecode(json);
    } on FormatException catch (e) {
      throw CitySpriteException(r'$', 'not JSON: ${e.message}');
    }
    return CitySpriteSheetInfo.fromJson(j);
  }

  factory CitySpriteSheetInfo.fromJson(Object? j) {
    if (j is! Map<String, dynamic>) throw CitySpriteException(r'$', 'the file is an object');
    int posInt(Object? v, String path) {
      if (v is! int || v < 1) throw CitySpriteException(path, 'a positive integer');
      return v;
    }

    double posNum(Object? v, String path) {
      if (v is! num || !v.isFinite || v <= 0) throw CitySpriteException(path, 'a positive number');
      return v.toDouble();
    }

    final frame = j['frame'];
    if (frame is! Map<String, dynamic>) throw CitySpriteException('frame', 'frame is {"w","h"}');
    final fw = posInt(frame['w'], 'frame.w'), fh = posInt(frame['h'], 'frame.h');
    final columns = posInt(j['columns'], 'columns'), rows = posInt(j['rows'], 'rows');
    final anchor = j['anchor'];
    if (anchor is! Map<String, dynamic> || anchor['x'] is! num || anchor['y'] is! num) throw CitySpriteException('anchor', 'anchor is {"x","y"}: the feet in pixels');
    final ax = (anchor['x'] as num).toDouble(), ay = (anchor['y'] as num).toDouble();
    if (ax < 0 || ax > fw || ay < 0 || ay > fh) throw CitySpriteException('anchor', 'the feet must be inside the frame');
    final height = posNum(j['avatar_height_px'], 'avatar_height_px');
    final dirs = j['directions'];
    if (dirs is! List || dirs.length != rows || !_sameList(dirs, CityDirection.rows8)) {
      throw CitySpriteException('directions', 'the rows must be ${CityDirection.rows8.join(', ')} in that order (8 rows)');
    }
    final animsRaw = j['animations'];
    if (animsRaw is! Map<String, dynamic> || animsRaw.isEmpty) throw CitySpriteException('animations', 'a non-empty object');
    final anims = <String, CitySpriteAnimation>{};
    for (final e in animsRaw.entries) {
      final a = e.value;
      final p = 'animations.${e.key}';
      if (a is! Map<String, dynamic>) throw CitySpriteException(p, 'an animation is an object');
      final cols = a['columns'];
      if (cols is! List || cols.isEmpty || cols.any((c) => c is! int || c < 0 || c >= columns)) throw CitySpriteException('$p.columns', 'frame columns from 0 to ${columns - 1}');
      final loop = a['loop'] ?? true;
      if (loop is! bool) throw CitySpriteException('$p.loop', 'true or false');
      anims[e.key] = CitySpriteAnimation(columns: List<int>.from(cols), fps: posNum(a['fps'], '$p.fps'), loop: loop);
    }
    if (!anims.containsKey('idle')) throw CitySpriteException('animations.idle', 'an idle animation is required');
    final sheetsRaw = j['sheets'];
    if (sheetsRaw is! Map<String, dynamic> || sheetsRaw.isEmpty || sheetsRaw.values.any((v) => v is! String || v.isEmpty)) {
      throw CitySpriteException('sheets', 'a non-empty object of sheet name to file');
    }
    return CitySpriteSheetInfo._(
      frameWidth: fw,
      frameHeight: fh,
      columns: columns,
      rows: rows,
      anchorX: ax,
      anchorY: ay,
      avatarHeightPx: height,
      animations: anims,
      sheets: Map<String, String>.from(sheetsRaw),
    );
  }

  static bool _sameList(List<Object?> a, List<Object?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// The source rectangle (left, top, width, height) of the frame at [row] and [column] in a sheet.
  (double, double, double, double) frameRect(int row, int column) {
    if (row < 0 || row >= rows || column < 0 || column >= columns) throw RangeError('frame ($row, $column) is outside the sheet');
    return ((column * frameWidth).toDouble(), (row * frameHeight).toDouble(), frameWidth.toDouble(), frameHeight.toDouble());
  }

  /// The animation that plays for an `anim` number of the protocol: 0 idle, 1 walk, 2 run, 3 sit; a sheet without that animation falls back (run to walk,
  /// sit and everything else to idle).
  CitySpriteAnimation animationFor(int anim) => animations[animationNameFor(anim)]!;

  String animationNameFor(int anim) {
    final want = switch (anim) {
      CityAnim.walk => 'walk',
      CityAnim.run => 'run',
      CityAnim.sit => 'sit',
      _ => 'idle',
    };
    if (animations.containsKey(want)) return want;
    if (anim == CityAnim.run && animations.containsKey('walk')) return 'walk';
    return 'idle';
  }

  /// The column to draw [seconds] into [animation]: it loops, or stops on its last frame.
  int columnAt(CitySpriteAnimation animation, double seconds) {
    final n = animation.columns.length;
    final i = (seconds * animation.fps).floor();
    return animation.columns[animation.loop ? i % n : (i >= n ? n - 1 : i)];
  }

  /// The frame to draw for an avatar that faces compass [dir], plays protocol animation [anim], [seconds] into it, with the view turned by [cameraRotation].
  (double, double, double, double) frameFor({required int dir, required int anim, required double seconds, num cameraRotation = 0}) =>
      frameRect(CityDirection.spriteRow8(dir, cameraRotation: cameraRotation), columnAt(animationFor(anim), seconds));
}
