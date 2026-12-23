// Copyright 2026 UTD Software Solutions.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:json_annotation/json_annotation.dart';

import 'room_configuration.dart';
import 'token_source.dart';

part 'jwt.g.dart';

/// Parsed payload for a UTD Media-issued JWT.
class UtdmJwtPayload {
  UtdmJwtPayload._(this._claims);

  factory UtdmJwtPayload.fromClaims(Map<String, dynamic> claims) {
    return UtdmJwtPayload._(Map<String, dynamic>.from(claims));
  }

  static UtdmJwtPayload? fromToken(String token) {
    try {
      final jwt = JWT.decode(token);
      final claims = jwt.payload;
      if (claims is Map<String, dynamic>) {
        return UtdmJwtPayload.fromClaims(claims);
      }
      if (claims is Map) {
        return UtdmJwtPayload.fromClaims(Map<String, dynamic>.from(claims));
      }
    } on JWTException {
      return null;
    }
    return null;
  }

  final Map<String, dynamic> _claims;

  /// A readonly view of the raw JWT claims.
  Map<String, dynamic> get claims => Map.unmodifiable(_claims);

  /// JWT issuer claim.
  String? get issuer => _claims['iss'] as String?;

  /// JWT subject claim (participant identity).
  String? get identity {
    final sub = _claims['sub'] ?? _claims['identity'];
    return sub is String ? sub : null;
  }

  /// Display name for the participant.
  String? get name => _claims['name'] as String?;

  /// Custom metadata associated with the participant.
  String? get metadata => _claims['metadata'] as String?;

  /// Custom participant attributes.
  Map<String, String>? get attributes => _stringMapFor('attributes');

  /// Video-specific grants embedded in the token, if present.
  UtdmVideoGrant? get video {
    final raw = _claims['video'];
    if (raw is Map) {
      return UtdmVideoGrant.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  /// Room configuration embedded in the token, if present.
  RoomConfiguration? get roomConfiguration {
    final raw = _claims['roomConfig'] ?? _claims['room_config'];
    if (raw is Map<String, dynamic>) {
      return RoomConfiguration.fromJson(Map<String, dynamic>.from(raw));
    }
    if (raw is Map) {
      return RoomConfiguration.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  /// Token expiration instant in UTC.
  DateTime? get expiresAt => _dateTimeFor('exp');

  /// Token not-before instant in UTC.
  DateTime? get notBefore => _dateTimeFor('nbf');

  /// Token issued-at instant in UTC.
  DateTime? get issuedAt => _dateTimeFor('iat');

  DateTime? _dateTimeFor(String key) {
    final value = _claims[key];
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value * 1000, isUtc: true);
    }
    if (value is num) {
      return DateTime.fromMillisecondsSinceEpoch((value * 1000).round(), isUtc: true);
    }
    if (value is String) {
      final parsed = int.tryParse(value);
      if (parsed != null) {
        return DateTime.fromMillisecondsSinceEpoch(parsed * 1000, isUtc: true);
      }
    }
    return null;
  }

  Map<String, String>? _stringMapFor(String key) {
    final value = _claims[key];
    if (value is Map) {
      final result = <String, String>{};
      value.forEach((dynamic k, dynamic v) {
        if (k != null && v != null) {
          result[k.toString()] = v.toString();
        }
      });
      return result;
    }
    return null;
  }
}

/// Video grants embedded within a JWT.
@JsonSerializable()
class UtdmVideoGrant {
  final String? room;

  @JsonKey(name: 'room_create')
  final bool? roomCreate;

  @JsonKey(name: 'room_join')
  final bool? roomJoin;

  @JsonKey(name: 'room_list')
  final bool? roomList;

  @JsonKey(name: 'room_record')
  final bool? roomRecord;

  @JsonKey(name: 'room_admin')
  final bool? roomAdmin;

  @JsonKey(name: 'can_publish')
  final bool? canPublish;

  @JsonKey(name: 'can_subscribe')
  final bool? canSubscribe;

  @JsonKey(name: 'can_publish_data')
  final bool? canPublishData;

  @JsonKey(name: 'can_publish_sources')
  final List<String>? canPublishSources;

  final bool? hidden;
  final bool? recorder;

  const UtdmVideoGrant({
    this.room,
    this.roomCreate,
    this.roomJoin,
    this.roomList,
    this.roomRecord,
    this.roomAdmin,
    this.canPublish,
    this.canSubscribe,
    this.canPublishData,
    this.canPublishSources,
    this.hidden,
    this.recorder,
  });

  factory UtdmVideoGrant.fromJson(Map<String, dynamic> json) => _$UtdmVideoGrantFromJson(json);
  Map<String, dynamic> toJson() => _$UtdmVideoGrantToJson(this);
}

extension TokenSourceJwt on TokenSourceResponse {
  /// Decode the participant token and return the parsed payload, if valid.
  UtdmJwtPayload? get jwtPayload => UtdmJwtPayload.fromToken(participantToken);

  /// Returns `true` when the participant token is valid (not expired and past its not-before time).
  ///
  /// [tolerance] allows treating tokens as expired ahead of their actual expiry to avoid edge cases.
  /// [currentTime] is primarily intended for testing; it defaults to the current system time.
  bool hasValidToken({Duration tolerance = const Duration(seconds: 60), DateTime? currentTime}) {
    final payload = jwtPayload;
    if (payload == null) {
      return false;
    }

    final nowUtc = (currentTime ?? DateTime.timestamp()).toUtc();

    final notBefore = payload.notBefore;
    if (notBefore != null && nowUtc.isBefore(notBefore)) {
      return false;
    }

    final expiresAt = payload.expiresAt;
    if (expiresAt == null) {
      return false;
    }

    final comparisonInstant = nowUtc.add(tolerance);
    if (!expiresAt.isAfter(comparisonInstant)) {
      return false;
    }

    return true;
  }

  /// Returns `true` when the token's room configuration dispatches at least one agent.
  bool dispatchesAgent() {
    final agents = jwtPayload?.roomConfiguration?.agents;
    return agents != null && agents.isNotEmpty;
  }
}

/// Extension to extract UTD Media-specific claims from JWT tokens.
extension UtdmClaims on JWT {
  UtdmJwtPayload? get _payload {
    final claims = payload;
    if (claims is Map<String, dynamic>) {
      return UtdmJwtPayload.fromClaims(claims);
    }
    if (claims is Map) {
      return UtdmJwtPayload.fromClaims(Map<String, dynamic>.from(claims));
    }
    return null;
  }

  /// The display name for the participant.
  String? get name => _payload?.name;

  /// Custom metadata associated with the participant.
  String? get metadata => _payload?.metadata;

  /// Custom attributes for the participant.
  Map<String, String>? get attributes => _payload?.attributes;

  /// Video-specific grants embedded in the token.
  UtdmVideoGrant? get video => _payload?.video;
}

/// Validates whether the JWT token in the response is expired or invalid.
///
/// Returns `true` if the token is expired, invalid, or not yet valid (before nbf).
/// Returns `false` if the token is valid and can be used.
///
/// This function checks:
/// - Token validity (can be decoded)
/// - Not-before time (nbf) - token is not yet valid
/// - Expiration time (exp) with configurable tolerance
///
/// A missing expiration field is treated as invalid.
bool isResponseExpired(
  TokenSourceResponse response, {
  Duration tolerance = const Duration(seconds: 60),
  DateTime? currentTime,
}) {
  return !response.hasValidToken(tolerance: tolerance, currentTime: currentTime);
}
