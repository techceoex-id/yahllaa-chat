import 'dart:async';

import 'package:dio/dio.dart';

import '../models.dart';

/// Thin Dio wrapper for the engine REST API: the engine host for in-room/call ops. Carries `X-App-Id` (a public identifier) and the
/// per-user Bearer that YOUR server minted. The app holds no key that could mint anything: a token comes from your server only
/// (see [UTDTokenProvider]).
class UTDApiClient {
  UTDApiClient({
    required this.appId,
    String baseUrl = defaultBaseUrl,
    Duration connectTimeout = const Duration(seconds: 15),
    Duration receiveTimeout = const Duration(seconds: 15),
    HttpClientAdapter? httpAdapter,
  }) : _engine = Dio(
         BaseOptions(
           baseUrl: baseUrl,
           connectTimeout: connectTimeout,
           receiveTimeout: receiveTimeout,
           headers: {'Accept': 'application/json', 'X-App-Id': appId},
         ),
       ) {
    if (httpAdapter != null) {
      _engine.httpClientAdapter = httpAdapter;
    }
  }

  // Grey-cloud origins (Cloudflare bypassed for the API) — see the engine deployment notes.
  static const String defaultBaseUrl = 'https://engine.udt-stream.com';

  final String appId;
  final Dio _engine;

  String? _bearer;

  /// Called ONCE per request when the engine answers 401 on the engine host:
  /// returns a fresh bearer (or null). The request is then repeated with it.
  /// Set by a session that renews its user token.
  Future<String?> Function()? onUnauthorized;

  /// Installs the one-shot 401 refresh. Idempotent.
  void installUnauthorizedRetry() {
    if (_retryInstalled) return;
    _retryInstalled = true;
    _engine.interceptors.add(
      InterceptorsWrapper(
        onError: (error, handler) async {
          final handlerFn = onUnauthorized;
          final already = error.requestOptions.extra['utd_401_retried'] == true;
          final background = error.requestOptions.extra['utd_background'] == true;
          if (error.response?.statusCode != 401 || handlerFn == null || already || background) {
            return handler.next(error);
          }
          final fresh = await handlerFn();
          if (fresh == null || fresh.isEmpty) return handler.next(error);
          setBearer(fresh);
          final options = error.requestOptions
            ..extra['utd_401_retried'] = true
            ..headers['Authorization'] = 'Bearer $fresh';
          try {
            handler.resolve(await _engine.fetch<dynamic>(options));
          } on DioException catch (e) {
            handler.next(e);
          }
        },
      ),
    );
  }

  bool _retryInstalled = false;

  /// Apply the per-user bearer obtained from a mint; used as Authorization on the engine host.
  void setBearer(String userToken) {
    _bearer = userToken;
    _engine.options.headers['Authorization'] = 'Bearer $userToken';
  }

  String? get bearer => _bearer;

  String get engineBaseUrl => _engine.options.baseUrl.replaceAll(RegExp(r'/+$'), '');

  /// POST to the engine host (Bearer). Used by /api/v1/calls, /api/v1/rooms/* ...
  Future<Map<String, dynamic>> post(String path, [Map<String, dynamic>? body]) =>
      _send(_engine, 'POST', path, body);

  /// [post] with the per-request options. [background] marks a timer-driven call nobody is waiting
  /// on (quality reports): it is never repeated after a 401 and never triggers a token renewal.
  /// [headers] are sent on this request only (for example `Idempotency-Key`). [timeout] replaces
  /// the receive/send timeout of this request only.
  Future<Map<String, dynamic>> postWith(
    String path,
    Map<String, dynamic>? body, {
    bool background = false,
    Map<String, String>? headers,
    Duration? timeout,
  }) => _send(_engine, 'POST', path, body, background: background, headers: headers, timeout: timeout);

  /// PUT to the engine host (Bearer). Used by moderation endpoints.
  Future<Map<String, dynamic>> put(String path, [Map<String, dynamic>? body]) => _send(_engine, 'PUT', path, body);

  /// DELETE on the engine host (Bearer), optionally with a body (e.g. unban).
  Future<Map<String, dynamic>> delete(String path, [Map<String, dynamic>? body]) =>
      _send(_engine, 'DELETE', path, body);

  /// GET from the engine host (Bearer). Optional [query] for pagination/filters.
  Future<Map<String, dynamic>> get(String path, {Map<String, dynamic>? query}) =>
      _send(_engine, 'GET', path, null, query: query);

  Future<Map<String, dynamic>> _send(
    Dio dio,
    String method,
    String path,
    Map<String, dynamic>? body, {
    Map<String, dynamic>? query,
    Map<String, String>? headers,
    bool background = false,
    Duration? timeout,
  }) async {
    // [timeout] is a deadline for the WHOLE request (connect + send + receive): a repeat that must stay inside a
    // budget cannot spend 15 s dialing. Dio has no per-request connect timeout, so a cancel token carries it.
    final deadline = timeout == null ? null : CancelToken();
    final timer = timeout == null ? null : Timer(timeout, () => deadline!.cancel('deadline'));
    try {
      final res = await dio.request<dynamic>(
        path,
        data: body,
        queryParameters: query,
        cancelToken: deadline,
        options: Options(
          method: method,
          contentType: 'application/json',
          headers: headers,
          receiveTimeout: timeout,
          sendTimeout: timeout,
          extra: background ? const {'utd_background': true} : null,
        ),
      );
      final data = res.data;
      return data is Map<String, dynamic> ? data : <String, dynamic>{};
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel && e.error == 'deadline') {
        throw const UTDStreamException('The request timed out', code: UTDErrorCode.timeout);
      }
      throw utdStreamExceptionFromDio(e);
    } finally {
      timer?.cancel();
    }
  }

  void close() {
    _engine.close(force: true);
  }
}

/// Translate a Dio failure into the SDK's typed exception hierarchy so callers
/// can branch on semantics (banned / rate-limited / takeover) instead of
/// parsing the engine's human message.
UTDStreamException utdStreamExceptionFromDio(DioException e) {
  final status = e.response?.statusCode;
  final data = e.response?.data;
  final message =
      (data is Map && data['message'] is String) ? data['message'] as String : (e.message ?? 'Network error');

  final engineCode = data is Map && data['code'] is String ? data['code'] as String : null;

  switch (status) {
    case 403:
      // 403 is overloaded by the engine — only the actual ban ("User is
      // banned") is a ban; owner/actor/origin/suspension 403s are plain forbidden.
      return message.toLowerCase().contains('banned')
          ? UTDBannedException(message, engineCode: engineCode)
          : UTDStreamException(message, statusCode: 403, code: UTDErrorCode.forbidden, engineCode: engineCode);
    case 429:
      final lower = message.toLowerCase();
      // The engine names this case in `code`; the message words are kept for
      // engines that predate it.
      final cooldown =
          (data is Map && data['code'] == 'session_cooldown') || lower.contains('cooldown') || lower.contains('takeover');
      return UTDRateLimitedException(
        message,
        takeoverCooldown: cooldown,
        retryAfter: _retryAfter(e),
        engineCode: engineCode,
      );
  }

  if (status == 404 && data is Map && data['code'] == UTDErrorCode.roomNotActive) {
    return UTDStreamException(
      message,
      statusCode: 404,
      code: UTDErrorCode.roomNotActive,
      engineCode: engineCode,
    );
  }

  // No HTTP status → a transport-level failure; otherwise map the status class.
  final code = status != null ? _codeForStatus(status) : _codeForDioType(e.type);
  return UTDStreamException(message, statusCode: status, code: code, engineCode: engineCode);
}

Duration? _retryAfter(DioException e) {
  final header = e.response?.headers.value('retry-after');
  final secs = header == null ? null : int.tryParse(header);
  return secs == null ? null : Duration(seconds: secs);
}

String _codeForStatus(int status) {
  if (status == 404) return UTDErrorCode.notFound;
  if (status == 409) return UTDErrorCode.conflict;
  if (status == 422) return UTDErrorCode.validation;
  if (status >= 500) return UTDErrorCode.server;
  return UTDErrorCode.unknown;
}

String _codeForDioType(DioExceptionType type) {
  switch (type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
      return UTDErrorCode.timeout;
    case DioExceptionType.cancel:
      return UTDErrorCode.cancelled;
    default:
      return UTDErrorCode.network;
  }
}
