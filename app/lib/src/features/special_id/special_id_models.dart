import 'package:general/src/components/id_look/id_look_entity.dart';
import 'package:general/src/features/mall/mall.dart';

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
String _str(Object? v) => '${v ?? ''}';

/// The animated plate (SVGA) that sits beside the number, per plate level.
class SpecialIdPlate {
  const SpecialIdPlate({required this.level, required this.url, this.type = 'svga'});

  final int level;
  final String url;
  final String type;

  static SpecialIdPlate? fromJson(Object? json) {
    if (json is! Map) return null;
    final url = _str(json['url']).trim();
    if (url.isEmpty) return null;
    return SpecialIdPlate(level: _int(json['level']), url: url, type: _str(json['type']).isEmpty ? 'svga' : _str(json['type']));
  }
}

/// One ID of the store: what the server sends in `data.wares` of `GET /v2/special-ids`.
class SpecialIdWare {
  const SpecialIdWare({
    required this.id,
    required this.value,
    this.categoryId = 0,
    this.price = 0,
    this.days = 0,
    this.vipLevel = 0,
    this.colors = const <String>[],
    this.effect = '',
    this.plate,
    this.capsuleColors = const <String>[],
    this.capsuleRadius = 20,
    this.capsuleHeight = 22,
    this.numberSize = 15,
    this.shineStyle = '',
    this.shineColor = '#FFFFFF',
    this.shineSeconds = 3,
    this.taken = false,
    this.takenUntil,
  });

  final int id;
  final String value;
  final int categoryId;
  final int price;
  final int days;
  final int vipLevel;

  /// `#RRGGBB` strings, 1 to 4, the running colours of the number.
  final List<String> colors;
  final String effect;
  final SpecialIdPlate? plate;

  /// The capsule the number sits in: 0-2 colours (a gradient with two), the radius the panel asks for, the height of the column
  /// and the size of the number. All four come from the panel, so the look is changed there, not in the app.
  final List<String> capsuleColors;
  final int capsuleRadius;
  final int capsuleHeight;
  final int numberSize;

  /// The shine the panel asks for: `sweep` (a light passing over the number) or `orbit` (a light turning around it),
  /// its colour and how many seconds one turn takes.
  final String shineStyle;
  final String shineColor;
  final int shineSeconds;

  /// Someone holds it right now; [takenUntil] (ISO 8601) is when it frees up.
  final bool taken;
  final String? takenUntil;

  factory SpecialIdWare.fromJson(Map<String, dynamic> json) => SpecialIdWare(
        id: _int(json['id']),
        value: _str(json['value']),
        categoryId: _int(json['category_id']),
        price: _int(json['price']),
        days: _int(json['days']),
        vipLevel: _int(json['vip_level']),
        colors: [
          if (json['colors'] is List)
            for (final c in json['colors'] as List)
              if (_str(c).trim().isNotEmpty) _str(c).trim(),
        ],
        effect: _str(json['effect']),
        plate: SpecialIdPlate.fromJson(json['plate']),
        capsuleColors: [
          for (final c in _capsuleList(json, 'colors'))
            if (_str(c).trim().isNotEmpty) _str(c).trim(),
        ],
        capsuleRadius: _capsuleInt(json, 'radius', 20),
        capsuleHeight: _capsuleInt(json, 'height', 22),
        numberSize: _capsuleInt(json, 'number_size', 15),
        shineStyle: _shine(json, 'style'),
        shineColor: _shine(json, 'color').isEmpty ? '#FFFFFF' : _shine(json, 'color'),
        shineSeconds: int.tryParse('${_shine(json, 'seconds')}') ?? 3,
        taken: json['taken'] == true,
        takenUntil: json['taken_until'] == null ? null : _str(json['taken_until']),
      );

  /// The look the app draws an ID with everywhere else (`id_style`): the first colour and the effect.
  ImageColorEntity get style => ImageColorEntity(color: colors.isEmpty ? '' : colors.first, animation: effect);

  /// The store's own item for this ID: the number is the title, the price and the days are the store's.
  MallEntity toMall() => MallModel(
        id: '$id',
        name: value,
        title: value,
        price: price,
        expire: days,
        imageType: 'svga',
        categoryId: categoryId,
        idStyle: style,
        owned: taken,
        availableAt: _availableAt(),
        vipLevel: vipLevel,
      );

  int? _availableAt() {
    if (!taken || takenUntil == null) return null;
    final at = DateTime.tryParse(takenUntil!);
    return at == null ? null : at.millisecondsSinceEpoch ~/ 1000;
  }
}

class SpecialIdCategory {
  const SpecialIdCategory({required this.id, required this.name});
  final int id;
  final String name;
  factory SpecialIdCategory.fromJson(Map<String, dynamic> json) =>
      SpecialIdCategory(id: _int(json['id']), name: _str(json['name']));
}

class SpecialIdData {
  const SpecialIdData({this.categories = const [], this.wares = const []});

  final List<SpecialIdCategory> categories;
  final List<SpecialIdWare> wares;

  factory SpecialIdData.fromJson(Map<String, dynamic> json) => SpecialIdData(
        categories: [
          if (json['categories'] is List)
            for (final row in json['categories'] as List)
              if (row is Map) SpecialIdCategory.fromJson(Map<String, dynamic>.from(row)),
        ],
        wares: [
          if (json['wares'] is List)
            for (final row in json['wares'] as List)
              if (row is Map) SpecialIdWare.fromJson(Map<String, dynamic>.from(row)),
        ],
      );
}

/// The panel sends the capsule as one object (`capsule: {colors, radius, height, number_size}`); older replies sent the fields flat.
Map<String, dynamic> _capsule(Map<String, dynamic> json) {
  final raw = json['capsule'];
  return raw is Map ? Map<String, dynamic>.from(raw) : const <String, dynamic>{};
}

List<dynamic> _capsuleList(Map<String, dynamic> json, String key) {
  final nested = _capsule(json)[key];
  if (nested is List) return nested;
  final flat = json['capsule_$key'];
  return flat is List ? flat : const [];
}

int _capsuleInt(Map<String, dynamic> json, String key, int fallback) {
  final nested = _int(_capsule(json)[key]);
  if (nested > 0) return nested;
  final flat = _int(json['capsule_$key']);
  return flat > 0 ? flat : fallback;
}

/// `shine: {style, color, seconds}` from the panel; empty when the reply has none.
String _shine(Map<String, dynamic> json, String key) {
  final raw = json['shine'];
  if (raw is! Map) return '';
  final v = raw[key];
  return v == null ? '' : '$v';
}
