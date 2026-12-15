import 'dart:ui' show Color;

int _int(Object? v) {
  if (v is num) return v.toInt();
  return int.tryParse('${v ?? ''}') ?? 0;
}

String _str(Object? v) => '${v ?? ''}';

/// One colour of the number, from `#RRGGBB`, `RRGGBB` or a list of either.
List<Color> _colors(Object? raw) {
  final out = <Color>[];
  final parts = raw is List ? raw : _str(raw).split(',');
  for (final part in parts) {
    var text = _str(part).trim().replaceAll('#', '');
    if (text.length == 8) text = text.substring(2);
    if (text.length != 6) continue;
    final value = int.tryParse(text, radix: 16);
    if (value == null) continue;
    out.add(Color(0xFF000000 | value));
  }
  return out;
}

class SpecialIdCategory {
  const SpecialIdCategory({required this.id, required this.name});

  final int id;
  final String name;

  factory SpecialIdCategory.fromJson(Map<String, dynamic> json) => SpecialIdCategory(
        id: _int(json['id']),
        name: _str(json['name']),
      );
}

/// One ID on sale (or one the user holds, in `mine`).
class SpecialIdWare {
  const SpecialIdWare({
    required this.id,
    required this.value,
    this.categoryId = 0,
    this.categoryName = '',
    this.price = 0,
    this.days = 0,
    this.plateLevel = 1,
    this.colors = const <Color>[],
    this.radius = 12,
    this.taken = false,
    this.takenUntil,
    this.expiresAt,
    this.worn = false,
  });

  final int id;
  final String value;
  final int categoryId;
  final String categoryName;
  final int price;
  final int days;
  final int plateLevel;
  final List<Color> colors;
  final double radius;
  final bool taken;
  final String? takenUntil;
  final String? expiresAt;
  final bool worn;

  bool get buyable => !taken;

  factory SpecialIdWare.fromJson(Map<String, dynamic> json) {
    final category = json['category'];
    return SpecialIdWare(
      id: _int(json['id']),
      value: _str(json['value'] ?? json['number'] ?? json['code']),
      categoryId: _int(json['category_id'] ?? (category is Map ? category['id'] : null)),
      categoryName: _str(json['category_name'] ?? (category is Map ? category['name'] : null)),
      price: _int(json['price']),
      days: _int(json['days'] ?? json['duration']),
      plateLevel: _int(json['plate_level'] ?? json['level'] ?? 1),
      colors: _colors(json['colors'] ?? json['color']),
      radius: (_int(json['radius'] ?? 12)).toDouble(),
      taken: json['taken'] == true,
      takenUntil: json['taken_until'] == null ? null : _str(json['taken_until']),
      expiresAt: json['expires_at'] == null ? null : _str(json['expires_at']),
      worn: json['worn'] == true,
    );
  }
}

class SpecialIdData {
  const SpecialIdData({this.categories = const [], this.wares = const [], this.mine = const [], this.worn});

  final List<SpecialIdCategory> categories;
  final List<SpecialIdWare> wares;
  final List<SpecialIdWare> mine;
  final SpecialIdWare? worn;

  factory SpecialIdData.fromJson(Map<String, dynamic> json) {
    List<SpecialIdWare> wares(Object? raw) => [
          if (raw is List)
            for (final row in raw)
              if (row is Map) SpecialIdWare.fromJson(Map<String, dynamic>.from(row)),
        ];
    final worn = json['worn'];
    return SpecialIdData(
      categories: [
        if (json['categories'] is List)
          for (final row in json['categories'] as List)
            if (row is Map) SpecialIdCategory.fromJson(Map<String, dynamic>.from(row)),
      ],
      wares: wares(json['wares']),
      mine: wares(json['mine']),
      worn: worn is Map ? SpecialIdWare.fromJson(Map<String, dynamic>.from(worn)) : null,
    );
  }
}
