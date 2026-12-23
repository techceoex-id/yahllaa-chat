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

import 'dart:convert';

/// The stable error codes the UTD Stream engine sends in the `code` field of a refusal
/// (`{"message": "...", "code": "...", "retryable": false}`), spelled exactly as the engine sends them.
///
/// Branch on these, never on [UtdmException.message]: the message is free text and can be reworded.
/// An engine that predates the codes sends none, and [UtdmException.code] is then `null`.
class UtdmErrorCode {
  const UtdmErrorCode._();

  // 401
  static const String tokenExpired = 'token_expired';
  static const String sessionSuperseded = 'session_superseded';
  static const String missingCredentials = 'missing_credentials';
  static const String invalidCredentials = 'invalid_credentials';
  static const String invalidUserToken = 'invalid_user_token';
  static const String clientSecretDisabled = 'client_secret_disabled';
  // 403
  static const String appkeyIdentityMintDisabled = 'appkey_identity_mint_disabled';
  static const String roomTypeDisabled = 'room_type_disabled';
  static const String streamingDisabled = 'streaming_disabled';
  static const String typeNotEnabled = 'type_not_enabled';
  static const String userBanned = 'user_banned';
  static const String clientSuspended = 'client_suspended';
  static const String originNotAllowed = 'origin_not_allowed';
  static const String featureNotEnabled = 'feature_not_enabled';
  static const String projectSuspended = 'project_suspended';
  static const String projectSuspendedBalance = 'project_suspended_balance';
  static const String projectSuspendedUnpaid = 'project_suspended_unpaid';
  static const String projectSuspendedManual = 'project_suspended_manual';
  static const String projectSuspendedAbuse = 'project_suspended_abuse';
  // 409
  static const String idempotencyKeyReused = 'idempotency_key_reused';
  static const String roomFull = 'room_full';
  // 422
  static const String missingRoomOrUserId = 'missing_room_or_user_id';
  static const String invalidParameter = 'invalid_parameter';
  static const String deviceIdRequired = 'device_id_required';
  // 429
  static const String projectRateLimited = 'project_rate_limited';
  static const String userRateLimited = 'user_rate_limited';
  static const String tokenRateLimited = 'token_rate_limited';
  static const String identityRateLimited = 'identity_rate_limited';
  static const String reportRateLimited = 'report_rate_limited';
  static const String sessionCooldown = 'session_cooldown';
  static const String maxConcurrentRooms = 'max_concurrent_rooms';
  static const String maxConcurrentRecordings = 'max_concurrent_recordings';
  static const String pkReinviteCooldown = 'pk_reinvite_cooldown';
  /// Generic 429 used by the channel and client-event limits (the specific `*_rate_limited` codes above are separate).
  static const String rateLimited = 'rate_limited';
  // 5xx
  static const String tokenGenerationFailed = 'token_generation_failed';
  static const String internalError = 'internal_error';
  static const String requestTimeout = 'request_timeout';
  /// 502: the media server refused a mute or role update.
  static const String mediaUpdateFailed = 'media_update_failed';

  /// The `code` of an engine refusal body, or `null` when the body is not JSON, has no `code`,
  /// or the `code` is not a non-empty string. Never throws.
  static String? fromBody(String? body) {
    if (body == null || body.isEmpty) return null;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        final code = decoded['code'];
        if (code is String && code.isNotEmpty) return code;
      }
    } catch (_) {}
    return null;
  }
}
