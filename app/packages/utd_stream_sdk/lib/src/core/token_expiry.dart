/// Recognises the engine's "this user token has expired" refusal.
///
/// The engine answers an expired user token with `401
/// {"code":"token_expired"}` and
/// `WWW-Authenticate: Bearer error="invalid_token", error_description="expired"`.
/// A kit that does not read either kept sending the dead token on every
/// privileged call — 715 refusals for a single user in one day, each one paid
/// for out of that user's battery and data, and every moderation action they
/// tried in that window silently failed.
///
/// Both signals are read: the body is the contract, the header is what a proxy
/// or a gateway leaves intact when it rewrites a body. A 401 that is NOT an
/// expiry (a revoked token, a wrong project) returns false — re-minting for
/// those would be an infinite loop, not a fix.
bool utdIsTokenExpiredResponse({
  int? statusCode,
  Object? body,
  Map<String, List<String>>? headers,
}) {
  if (statusCode != 401) return false;

  if (body is Map) {
    final code = body['code'];
    if (code is String && code.trim().toLowerCase() == 'token_expired') {
      return true;
    }
  }

  if (headers != null) {
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() != 'www-authenticate') continue;
      for (final value in entry.value) {
        final v = value.toLowerCase();
        if (v.contains('invalid_token') && v.contains('expired')) return true;
      }
    }
  }

  return false;
}

/// When to renew a user token that lives [expiresInSeconds] seconds.
///
/// At 80% of its life: late enough that a normal room visit renews nothing,
/// early enough that the renewal has a fifth of the lifetime to survive a bad
/// network before anything is refused. A non-positive or missing lifetime
/// yields null — nothing is scheduled on a number the engine did not send.
Duration? utdProactiveRefreshDelay(int? expiresInSeconds) {
  if (expiresInSeconds == null || expiresInSeconds <= 0) return null;
  final ms = (expiresInSeconds * 1000 * 0.8).round();
  return Duration(milliseconds: ms);
}
