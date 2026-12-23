/// Stable, programmatic error codes carried by [UTDStreamException.code] so
/// callers can branch on semantics instead of parsing human messages.
///
/// The engine itself signals errors via HTTP status + a `{message}` body; these
/// codes are the SDK's normalized projection of those statuses and of local
/// (client-side) failure modes.
abstract final class UTDErrorCode {
  /// A transport failure with no HTTP response (DNS, connection refused, …).
  static const String network = 'network';

  /// The request exceeded its connect/receive timeout.
  static const String timeout = 'timeout';

  /// The request was cancelled before completing.
  static const String cancelled = 'cancelled';

  /// HTTP 403 — the acting identity is banned from the room/project.
  static const String banned = 'banned';

  /// HTTP 403 that is NOT a ban (not the owner/actor, origin not allowed,
  /// project/client suspended, …).
  static const String forbidden = 'forbidden';

  /// HTTP 429 — a rate limit was hit.
  static const String rateLimited = 'rate_limited';

  /// HTTP 429 variant — a cross-device takeover was attempted inside the
  /// single-active-session cooldown window.
  static const String takeoverCooldown = 'takeover_cooldown';

  /// The mint succeeded but returned an empty/unusable `token`+`url` pair.
  static const String malformedToken = 'malformed_token';

  /// A media op was attempted before the room had a local participant.
  static const String notConnected = 'not_connected';

  /// The SFU refused publish because the server has not granted it yet.
  static const String publishDenied = 'publish_denied';

  /// HTTP 409 — a state conflict (e.g. seat taken, callee busy).
  static const String conflict = 'conflict';

  /// HTTP 404 — the room/call/resource does not exist.
  static const String notFound = 'not_found';

  /// HTTP 404 `room_not_active` — a join that asked not to create a room
  /// (`join_only`) found it closed. A redial after a drop is such a join.
  static const String roomNotActive = 'room_not_active';

  /// HTTP 422 — request validation failed.
  static const String validation = 'validation';

  /// HTTP 5xx — an engine-side error.
  static const String server = 'server';

  /// A seat action waited for a session that was still connecting or
  /// reconnecting and the wait ran out. Trying again a moment later usually
  /// works.
  static const String connecting = 'connecting';

  /// The local user may not send data in this room: the engine took `canPublishData` away (a writing ban,
  /// "chat-bans"). It covers EVERY data message of the device (chat, effects, `sendJson`), not chat alone.
  static const String chatBanned = 'chat_banned';

  /// An unmapped/unknown failure.
  static const String unknown = 'unknown';
}

/// Base type for every error the SDK surfaces. Carries the engine HTTP
/// [statusCode] and a stable [code] (see [UTDErrorCode]) when available.
///
/// Catch the specific subtypes ([UTDBannedException], [UTDRateLimitedException],
/// [UTDTokenException]) when you need to react differently, or catch this base
/// type to handle any SDK failure uniformly.
class UTDStreamException implements Exception {
  const UTDStreamException(this.message, {this.statusCode, this.code, this.engineCode});

  /// Human-readable message, taken from the engine `{message}` body when
  /// present, otherwise a transport-level description.
  final String message;

  /// The engine HTTP status code, or null for a local/transport failure.
  final int? statusCode;

  /// A stable [UTDErrorCode] for programmatic branching, when known.
  final String? code;

  /// The `code` field of the engine's answer, verbatim (`seat_locked`,
  /// `session_cooldown`, ...), or null when the engine sent none (an engine
  /// that predates codes, or a failure with no HTTP answer). The full list is
  /// in the engine's error-codes reference. For seat actions read it through
  /// the `seatError` getter, which also fills the code in for older engines.
  final String? engineCode;

  /// True only when the failure is an actual ban (not any 403). Other 403s set
  /// [code] to [UTDErrorCode.forbidden] and report [isForbidden] instead.
  bool get isBanned => code == UTDErrorCode.banned;

  /// True when the engine refused a members read because the caller (a user token) is not in the room now
  /// (403 `not_a_member`).
  bool get isNotAMember => engineCode == 'not_a_member';

  /// True for a non-ban 403 (not the owner/actor, origin not allowed,
  /// project/client suspended, …).
  bool get isForbidden => code == UTDErrorCode.forbidden;

  /// True when the failure is a 429 (rate limited or takeover cooldown).
  bool get isRateLimited =>
      statusCode == 429 || code == UTDErrorCode.rateLimited || code == UTDErrorCode.takeoverCooldown;

  @override
  String toString() => 'UTDStreamException($statusCode${code != null ? ' $code' : ''}): $message';
}

/// HTTP 403 — the acting identity is banned or otherwise forbidden from the
/// room/project. Surfaced for any join/moderation/seat op the server rejects.
class UTDBannedException extends UTDStreamException {
  const UTDBannedException(super.message, {super.statusCode = 403, super.engineCode}) : super(code: UTDErrorCode.banned);
}

/// HTTP 429 — a rate limit was hit. When [isTakeoverCooldown] is true the
/// failure is specifically a cross-device takeover attempted inside the
/// single-active-session cooldown window (retry after the window elapses).
class UTDRateLimitedException extends UTDStreamException {
  const UTDRateLimitedException(
    super.message, {
    super.statusCode = 429,
    this.retryAfter,
    bool takeoverCooldown = false,
    super.engineCode,
  })
    : super(code: takeoverCooldown ? UTDErrorCode.takeoverCooldown : UTDErrorCode.rateLimited);

  /// How long to wait before retrying, when the engine provided a hint.
  final Duration? retryAfter;

  /// True when this is a single-active-session takeover cooldown rather than a
  /// generic throughput limit.
  bool get isTakeoverCooldown => code == UTDErrorCode.takeoverCooldown;
}

/// The mint call returned a 2xx but with an empty or unusable `token`+`url`
/// pair, so there is nothing to connect with. Treated as a hard failure rather
/// than letting `Room.connect` fail later with a less actionable error.
class UTDTokenException extends UTDStreamException {
  const UTDTokenException([super.message = 'Malformed token response: empty token or url'])
    : super(code: UTDErrorCode.malformedToken);
}
