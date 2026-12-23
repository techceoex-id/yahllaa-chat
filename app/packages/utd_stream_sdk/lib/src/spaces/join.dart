/// What the app tells the kit to ask its OWN server for. The kit holds no key and mints nothing: your server calls
/// `POST /api/v1/city/join` of the engine (with the user's token, or the project secret in legacy mode) and hands the answer back.
class CityJoinRequest {
  const CityJoinRequest({required this.cityId, this.deviceId, this.rejoin = false, this.profileRef = 0, this.supportsInstances = false, this.instance = 0});
  final String cityId;
  final String? deviceId;

  /// The avatar of this player in YOUR avatar catalogue (1 is your first avatar, 2 the second...): an INDEX into a small catalogue of yours, 0 to 65535, NOT a user id; it means
  /// nothing to the city, which carries it to everybody who sees the player ([CityEntity.profileRef]). 0 (the default) = none: the default avatar. Sent only when it is not 0.
  /// Do not make it unique per user, and never rely on it for any permission: everybody around the player sees it, and a number that is fixed for one user ties that user's
  /// sessions together.
  final int profileRef;

  /// True for a reconnect (a new token is needed each time: the one of the dropped connection is spent).
  final bool rejoin;

  /// The app says it knows instances (a copy of the city): send `supports_instances` to `city/join`. Without it the player is only ever put in instance 1. The kit asks with it by default.
  final bool supportsInstances;

  /// The instance to join (1 to the city's `max_instances`), or 0 = let the city place the player. The kit sets it after a `429 instance_full` (the one the answer names, or 0), and for a reconnect after the user chose an instance with `switchInstance`; sent as `instance` only when it is not 0.
  final int instance;

  /// The body of `city/join`. A [profileRef] outside 0 to 65535 is an [ArgumentError] (a real check, not an `assert`: it is not removed in a release build).
  Map<String, dynamic> toJson() => {
        'city_id': cityId,
        if (deviceId != null) 'device_id': deviceId,
        if (checkProfileRef(profileRef) != 0) 'profile_ref': profileRef,
        if (supportsInstances) 'supports_instances': true,
        if (instance > 0) 'instance': instance,
      };

  /// [v] if it is a valid `profile_ref` of the join (0 to 65535), else an [ArgumentError].
  static int checkProfileRef(int v) {
    if (v < 0 || v > 65535) throw ArgumentError.value(v, 'profileRef', 'profile_ref is 0 to 65535 (an index into your avatar catalogue)');
    return v;
  }
}

/// The answer of `POST /api/v1/city/join`: `{ city_token, ws_url, tick_hz, map_version, expires_in }`. The token is valid 45 s and is handed to the
/// shard in the first message.
class CityJoin {
  const CityJoin({required this.cityToken, required this.wsUrl, this.tickHz = 10, this.mapVersion = 0, this.expiresIn = 45, this.instance = 0});

  factory CityJoin.fromJson(Map<String, dynamic> j) {
    final token = j['city_token'];
    final url = j['ws_url'];
    if (token is! String || token.isEmpty || url is! String || url.isEmpty) {
      throw const FormatException('city/join answer without city_token or ws_url');
    }
    int i(Object? v, int d) => v is num ? v.toInt() : d;
    return CityJoin(cityToken: token, wsUrl: url, tickHz: i(j['tick_hz'], 10), mapVersion: i(j['map_version'], 0), expiresIn: i(j['expires_in'], 45), instance: i(j['instance'], 0));
  }

  final String cityToken;
  final String wsUrl;
  final int tickHz, mapVersion, expiresIn;

  /// The instance the engine put the player in (the answer of `city/join` has it; 0: not told).
  final int instance;

  /// Without the token: a log line or a crash report must not carry it.
  @override
  String toString() => 'CityJoin(wsUrl: $wsUrl, cityToken: <hidden>)';
}

/// Your token provider returns the join (ask your server). Throw a [CityJoinException] to tell the kit what the engine answered.
typedef CityTokenProvider = Future<CityJoin> Function(CityJoinRequest request);

/// The engine refused the join. 403 (`city_disabled`, `banned`) is final: the kit stops. 429 (`rate_limited`: 10 joins a minute per user,
/// `city_full`) and 503 (`city_unavailable`) are retried with back-off. Any other exception from the provider counts as a transient failure.
class CityJoinException implements Exception {
  const CityJoinException(this.statusCode, {this.code, this.message, this.auto});
  final int statusCode;
  final String? code;
  final String? message;

  /// The `auto` field of a `429 instance_full`: an instance that has room (null when the answer has none).
  final int? auto;

  bool get isFinal => statusCode == 403 || statusCode == 401;
  bool get isBanned => statusCode == 403 && code == 'banned';
  /// `429 instance_full`: the instance asked for is at its cap. Not a rate limit: ask again at once, in the instance named by [auto] (or let the city place the player).
  bool get isInstanceFull => statusCode == 429 && code == 'instance_full';
  bool get isRateLimited => statusCode == 429 && code != 'city_full' && code != 'instance_full';

  @override
  String toString() => 'CityJoinException($statusCode${code == null ? '' : ' $code'}${message == null ? '' : ': $message'})';
}
