/// Internal, tolerant JSON-parsing helpers shared by the model `fromJson`
/// factories. NOT part of the public API (not exported from `models.dart`).
///
/// The engine speaks snake_case and occasionally varies a field's wire type —
/// most notably `locked`, which arrives as `0`/`1` over the REST `GET /seats`
/// response but as `false`/`true` over the media engine `_seat_update` data channel.
/// An unguarded cast that throws would bubble past higher-level handling (e.g.
/// the 403 ban path) and be misreported as a transport failure, so every parse
/// here is deliberately forgiving.
library;

/// Coerce a JSON value into a bool, accepting `bool`, `num` (0/1), or the
/// strings `'true'`/`'1'`. Anything else (including null) is `false`.
bool boolFromJson(Object? v) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) return v == 'true' || v == '1';
  return false;
}

/// Coerce a JSON value into an int, accepting `num` or a numeric `String`.
/// Returns null when the value is absent or unparseable.
int? intFromJson(Object? v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v);
  return null;
}

/// Return [v] when it is a non-empty `String`, otherwise null.
String? stringOrNull(Object? v) => (v is String && v.isNotEmpty) ? v : null;
