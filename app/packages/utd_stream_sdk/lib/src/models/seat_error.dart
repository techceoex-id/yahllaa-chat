import 'exceptions.dart';

/// Reason codes for a seat action that did not do what was asked.
///
/// Two families. The first six are LOCAL: they describe what the SDK saw
/// (`connecting`, `not_connected`), sum up a class of answers (`conflict`,
/// `timeout`, `engine_busy`), or say the seat is held but the microphone is not
/// open yet (`permissions_pending`). The rest are the engine's own `code`
/// values, verbatim (see the engine's error-codes reference); on an engine that
/// predates them the SDK fills the same code in from the message and the
/// status, so one code means one thing on every engine.
///
/// A code you do not know is still delivered as its string: branch on the ones
/// you care about and treat the rest as "failed, show [UTDSeatError.message]".
abstract final class UTDSeatErrorCode {
  /// The session is connecting or reconnecting and did not settle within the
  /// wait. Try again a moment later.
  static const String connecting = 'connecting';

  /// The session is disconnected for good. Join the room again first.
  static const String notConnected = 'not_connected';

  /// A 409 that no more specific code explains. Refresh the seats and look.
  static const String conflict = 'conflict';

  /// No answer in time, also after the SDK repeated the request. The result is
  /// UNKNOWN (the seat may be held); the SDK has already refreshed the seats.
  /// Safe to try again.
  static const String timeout = 'timeout';

  /// The engine (or the media server behind it) is overloaded or failing: 5xx
  /// or 429, also after the SDK repeated the request.
  static const String engineBusy = 'engine_busy';

  /// The seat is held (the call succeeded) but the microphone permission did
  /// not reach the media server, even after the SDK asked the engine to write
  /// it again. Published on `UTDAudioRoomSession.seatError`, never thrown.
  static const String permissionsPending = 'permissions_pending';

  /// The acting identity is banned from the room or project.
  static const String banned = 'banned';

  static const String seatTaken = 'seat_taken';
  static const String seatLocked = 'seat_locked';
  static const String seatReserved = 'seat_reserved';
  static const String seatNotFound = 'seat_not_found';
  static const String seatEmpty = 'seat_empty';
  static const String alreadySeated = 'already_seated';
  static const String alreadySeatedElsewhere = 'already_seated_elsewhere';
  static const String notSeated = 'not_seated';
  static const String noSeatGrid = 'no_seat_grid';
  static const String guestTilesFull = 'guest_tiles_full';
  static const String notMember = 'not_member';
  static const String requestNotApproved = 'request_not_approved';
  static const String requestPending = 'request_pending';
  static const String requestNotFound = 'request_not_found';
  static const String roomInFreeMode = 'room_in_free_mode';
  static const String invitationNotFound = 'invitation_not_found';
  static const String invitationExpired = 'invitation_expired';
  static const String idempotencyKeyReused = 'idempotency_key_reused';
  static const String invalidIdentity = 'invalid_identity';
  static const String invalidRequest = 'invalid_request';
  static const String mediaUpdateFailed = 'media_update_failed';

  /// A 403 that no more specific code explains (the actor may not do this).
  static const String forbidden = 'forbidden';

  /// A 404 that no more specific code explains.
  static const String notFound = 'not_found';

  /// A 400 that no more specific code explains.
  static const String badRequest = 'bad_request';

  /// The engine stopped the request for taking too long (503 `request_timeout`).
  static const String requestTimeout = 'request_timeout';

  /// Anything else: a status with no code of its own.
  static const String error = 'error';
}

/// Why a seat action failed, ready to branch on and to show.
class UTDSeatError {
  const UTDSeatError(this.code, this.message, this.messageAr, this.retryable);

  /// One of [UTDSeatErrorCode], or an engine code this SDK version does not
  /// know (passed through as the engine sent it).
  final String code;

  /// English text, ready to show.
  final String message;

  /// Arabic text, ready to show.
  final String messageAr;

  /// Whether repeating the same action shortly is worth it. `false` for a
  /// refusal that will answer the same again (a locked seat, a role that may
  /// not do it).
  final bool retryable;

  static const UTDSeatError connecting = UTDSeatError(
    UTDSeatErrorCode.connecting,
    'Connecting… please try again',
    'جارٍ الاتصال… حاول مرة أخرى',
    true,
  );
  static const UTDSeatError notConnected = UTDSeatError(
    UTDSeatErrorCode.notConnected,
    'Not connected to the room',
    'غير متصل بالغرفة',
    false,
  );
  static const UTDSeatError conflict = UTDSeatError(
    UTDSeatErrorCode.conflict,
    'That seat is taken',
    'المقعد محجوز',
    false,
  );
  static const UTDSeatError timeout = UTDSeatError(
    UTDSeatErrorCode.timeout,
    'No answer in time, please try again',
    'لم يصل رد في الوقت المناسب، حاول مرة أخرى',
    true,
  );
  static const UTDSeatError engineBusy = UTDSeatError(
    UTDSeatErrorCode.engineBusy,
    'The service is busy, please try again',
    'الخدمة مشغولة، حاول مرة أخرى',
    true,
  );
  static const UTDSeatError permissionsPending = UTDSeatError(
    UTDSeatErrorCode.permissionsPending,
    'You are seated, but the microphone is not open yet',
    'أنت على المقعد، لكن الميكروفون لم يُفتح بعد',
    true,
  );

  static const Map<String, UTDSeatError> _known = {
    UTDSeatErrorCode.connecting: connecting,
    UTDSeatErrorCode.notConnected: notConnected,
    UTDSeatErrorCode.conflict: conflict,
    UTDSeatErrorCode.timeout: timeout,
    UTDSeatErrorCode.engineBusy: engineBusy,
    UTDSeatErrorCode.permissionsPending: permissionsPending,
    UTDSeatErrorCode.banned: UTDSeatError(
      UTDSeatErrorCode.banned,
      'You are banned from this room',
      'تم حظرك من هذه الغرفة',
      false,
    ),
    UTDSeatErrorCode.seatTaken: UTDSeatError(
      UTDSeatErrorCode.seatTaken,
      'That seat is taken',
      'المقعد محجوز',
      false,
    ),
    UTDSeatErrorCode.seatLocked: UTDSeatError(
      UTDSeatErrorCode.seatLocked,
      'That seat is locked',
      'المقعد مقفول',
      false,
    ),
    UTDSeatErrorCode.seatReserved: UTDSeatError(
      UTDSeatErrorCode.seatReserved,
      'That seat is reserved',
      'المقعد محجوز لشخص آخر',
      false,
    ),
    UTDSeatErrorCode.seatNotFound: UTDSeatError(
      UTDSeatErrorCode.seatNotFound,
      'There is no such seat',
      'المقعد غير موجود',
      false,
    ),
    UTDSeatErrorCode.seatEmpty: UTDSeatError(
      UTDSeatErrorCode.seatEmpty,
      'Nobody is on that seat',
      'لا أحد على هذا المقعد',
      false,
    ),
    UTDSeatErrorCode.alreadySeated: UTDSeatError(
      UTDSeatErrorCode.alreadySeated,
      'You already hold a seat',
      'أنت على مقعد بالفعل',
      false,
    ),
    UTDSeatErrorCode.alreadySeatedElsewhere: UTDSeatError(
      UTDSeatErrorCode.alreadySeatedElsewhere,
      'You are on another seat: move instead',
      'أنت على مقعد آخر: انتقل بدلًا من الجلوس',
      false,
    ),
    UTDSeatErrorCode.notSeated: UTDSeatError(
      UTDSeatErrorCode.notSeated,
      'You are not on a seat',
      'أنت لست على مقعد',
      false,
    ),
    UTDSeatErrorCode.noSeatGrid: UTDSeatError(
      UTDSeatErrorCode.noSeatGrid,
      'This room has no seats',
      'هذه الغرفة بلا مقاعد',
      false,
    ),
    UTDSeatErrorCode.guestTilesFull: UTDSeatError(
      UTDSeatErrorCode.guestTilesFull,
      'All guest places are taken',
      'أماكن الضيوف ممتلئة',
      true,
    ),
    UTDSeatErrorCode.notMember: UTDSeatError(
      UTDSeatErrorCode.notMember,
      'That user is not in the room',
      'هذا المستخدم ليس في الغرفة',
      false,
    ),
    UTDSeatErrorCode.requestNotApproved: UTDSeatError(
      UTDSeatErrorCode.requestNotApproved,
      'Ask to speak first and wait for approval',
      'اطلب الكلام أولًا وانتظر الموافقة',
      false,
    ),
    UTDSeatErrorCode.requestPending: UTDSeatError(
      UTDSeatErrorCode.requestPending,
      'Your request is already waiting',
      'طلبك قيد الانتظار بالفعل',
      false,
    ),
    UTDSeatErrorCode.requestNotFound: UTDSeatError(
      UTDSeatErrorCode.requestNotFound,
      'That request no longer exists',
      'هذا الطلب لم يعد موجودًا',
      false,
    ),
    UTDSeatErrorCode.roomInFreeMode: UTDSeatError(
      UTDSeatErrorCode.roomInFreeMode,
      'The room is open: take a seat directly',
      'الغرفة مفتوحة: اجلس على مقعد مباشرة',
      false,
    ),
    UTDSeatErrorCode.invitationNotFound: UTDSeatError(
      UTDSeatErrorCode.invitationNotFound,
      'That invitation no longer exists',
      'هذه الدعوة لم تعد موجودة',
      false,
    ),
    UTDSeatErrorCode.invitationExpired: UTDSeatError(
      UTDSeatErrorCode.invitationExpired,
      'That invitation expired',
      'انتهت صلاحية هذه الدعوة',
      false,
    ),
    UTDSeatErrorCode.idempotencyKeyReused: UTDSeatError(
      UTDSeatErrorCode.idempotencyKeyReused,
      'The same key was used for a different action',
      'نفس المفتاح استُخدم لإجراء مختلف',
      false,
    ),
    UTDSeatErrorCode.invalidIdentity: UTDSeatError(
      UTDSeatErrorCode.invalidIdentity,
      'The identity is not valid',
      'المعرّف غير صالح',
      false,
    ),
    UTDSeatErrorCode.invalidRequest: UTDSeatError(
      UTDSeatErrorCode.invalidRequest,
      'The request is not valid',
      'الطلب غير صالح',
      false,
    ),
    UTDSeatErrorCode.mediaUpdateFailed: UTDSeatError(
      UTDSeatErrorCode.mediaUpdateFailed,
      'The media server did not accept the change, please try again',
      'خادم الوسائط لم يقبل التغيير، حاول مرة أخرى',
      true,
    ),
    UTDSeatErrorCode.forbidden: UTDSeatError(
      UTDSeatErrorCode.forbidden,
      'You are not allowed to do that',
      'غير مسموح لك بهذا الإجراء',
      false,
    ),
    UTDSeatErrorCode.notFound: UTDSeatError(
      UTDSeatErrorCode.notFound,
      'Not found',
      'غير موجود',
      false,
    ),
    UTDSeatErrorCode.badRequest: UTDSeatError(
      UTDSeatErrorCode.badRequest,
      'The request is not valid',
      'الطلب غير صالح',
      false,
    ),
    UTDSeatErrorCode.requestTimeout: UTDSeatError(
      UTDSeatErrorCode.requestTimeout,
      'No answer in time, please try again',
      'لم يصل رد في الوقت المناسب، حاول مرة أخرى',
      true,
    ),
    'chat_banned': UTDSeatError(
      'chat_banned',
      'You are not allowed to write in this room',
      'غير مسموح لك بالكتابة في هذه الغرفة',
      false,
    ),
    UTDSeatErrorCode.error: UTDSeatError(
      UTDSeatErrorCode.error,
      'The action was refused',
      'تم رفض الإجراء',
      false,
    ),
  };

  /// The error for [code]. A code this SDK version does not know gets a
  /// generic text and keeps the code string as it came.
  ///
  /// For an unknown code, [status] (the HTTP status of the answer, when there was one) decides `retryable` and
  /// the text: 408, 429 and 5xx are "busy, try again", anything else is a refusal.
  factory UTDSeatError.forCode(String code, {int? status}) {
    final known = _known[code];
    if (known != null) return known;
    final transient = status != null && (status == 408 || status == 429 || status >= 500);
    return transient
        ? UTDSeatError(code, 'The service is busy, please try again ($code)', 'الخدمة مشغولة، حاول مرة أخرى ($code)', true)
        : UTDSeatError(code, 'The action was refused ($code)', 'تم رفض الإجراء ($code)', false);
  }

  /// Every code this SDK version has a text for. For tests and docs.
  static Iterable<String> get knownCodes => _known.keys;

  /// The reason behind a failed seat action.
  ///
  /// With an engine that sends `code` it is the engine's code. With one that
  /// does not, the same code is worked out from the message and the status, so
  /// the answer to "what went wrong" does not depend on the engine version.
  /// A failure with no HTTP answer (no network, timed out) is `timeout`.
  factory UTDSeatError.from(UTDStreamException e) {
    final status = e.statusCode;
    final sdkCode = e.code;
    if (sdkCode == UTDErrorCode.connecting) return connecting;
    if (sdkCode == UTDErrorCode.notConnected) return notConnected;
    if (status == null) {
      if (sdkCode == UTDErrorCode.timeout || sdkCode == UTDErrorCode.network) return timeout;
      if (sdkCode == UTDErrorCode.publishDenied) return permissionsPending;
      return UTDSeatError.forCode(sdkCode ?? UTDSeatErrorCode.error);
    }
    final fromEngine = e.engineCode;
    if (fromEngine != null && fromEngine.isNotEmpty) return UTDSeatError.forCode(fromEngine, status: status);
    if (sdkCode == UTDErrorCode.banned) return UTDSeatError.forCode(UTDSeatErrorCode.banned);
    return UTDSeatError.forCode(utdSeatCodeFor(e.message, status));
  }

  @override
  bool operator ==(Object other) => other is UTDSeatError && other.code == code;

  @override
  int get hashCode => code.hashCode;

  @override
  String toString() => 'UTDSeatError($code)';
}

/// The reason behind a failed seat action, from the exception the SDK threw.
extension UTDSeatErrorOf on UTDStreamException {
  UTDSeatError get seatError => UTDSeatError.from(this);
}

/// The engine's own message-to-code table, for an engine that does not send
/// `code`. It mirrors the engine's `seatErrorCodes` so the same refusal has the
/// same code either way (a test pins both against the engine's list).
const Map<String, String> _byMessage = {
  'Seat is not available': UTDSeatErrorCode.seatTaken,
  'Target seat was taken': UTDSeatErrorCode.seatTaken,
  'Already seated': UTDSeatErrorCode.alreadySeated,
  'Already seated on another seat — use move': UTDSeatErrorCode.alreadySeatedElsewhere,
  'Seat is locked': UTDSeatErrorCode.seatLocked,
  'Seat is reserved': UTDSeatErrorCode.seatReserved,
  'Cannot lock a reserved seat': UTDSeatErrorCode.seatReserved,
  'Cannot kick from a reserved seat': UTDSeatErrorCode.seatReserved,
  'Speaker request not approved. Request to speak first.': UTDSeatErrorCode.requestNotApproved,
  'Seat not found': UTDSeatErrorCode.seatNotFound,
  'Seat not found or not locked': UTDSeatErrorCode.seatNotFound,
  'Not seated': UTDSeatErrorCode.notSeated,
  'Seat is empty': UTDSeatErrorCode.seatEmpty,
  'Guest tiles are full': UTDSeatErrorCode.guestTilesFull,
  'Target user not in room': UTDSeatErrorCode.notMember,
  'Target already seated': UTDSeatErrorCode.alreadySeated,
  'Target seat is occupied': UTDSeatErrorCode.seatTaken,
  'Invitation not found or already resolved': UTDSeatErrorCode.invitationNotFound,
  'Invitation expired': UTDSeatErrorCode.invitationExpired,
  'Request already pending': UTDSeatErrorCode.requestPending,
  'No pending request found': UTDSeatErrorCode.requestNotFound,
  'Request not found or already resolved': UTDSeatErrorCode.requestNotFound,
  'Room is in free mode. Take a seat directly.': UTDSeatErrorCode.roomInFreeMode,
  'Failed to update participant media': UTDSeatErrorCode.mediaUpdateFailed,
};

const List<(String, String)> _byPrefix = [
  ('This room has no seat grid', UTDSeatErrorCode.noSeatGrid),
  ('identity must be', UTDSeatErrorCode.invalidIdentity),
  ('identity is required', UTDSeatErrorCode.invalidIdentity),
  ('target_identity must be', UTDSeatErrorCode.invalidIdentity),
];

const Map<int, String> _byStatus = {
  400: UTDSeatErrorCode.badRequest,
  403: UTDSeatErrorCode.forbidden,
  404: UTDSeatErrorCode.notFound,
  408: UTDSeatErrorCode.timeout,
  409: UTDSeatErrorCode.conflict,
  422: UTDSeatErrorCode.invalidRequest,
  429: UTDSeatErrorCode.engineBusy,
  503: UTDSeatErrorCode.engineBusy,
  504: UTDSeatErrorCode.timeout,
};

/// The code the engine would have sent for a refusal with this [message] and
/// HTTP [status]. Same table, same order: message, prefix, status.
String utdSeatCodeFor(String message, int status) {
  final exact = _byMessage[message];
  if (exact != null) return exact;
  for (final (prefix, code) in _byPrefix) {
    if (message.startsWith(prefix)) return code;
  }
  return _byStatus[status] ?? (status >= 500 ? UTDSeatErrorCode.engineBusy : UTDSeatErrorCode.error);
}
