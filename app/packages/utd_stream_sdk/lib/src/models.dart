/// Barrel for the SDK's data models. Kept as `lib/src/models.dart` so existing
/// imports (`import '../models.dart';`) and the public re-export stay stable
/// while the definitions live in focused files under `models/`.
///
/// Note: `models/parsing.dart` is intentionally NOT exported — it holds
/// package-internal JSON helpers, not public API.
library;

export 'models/call.dart';
export 'models/call_invitation.dart';
export 'models/conversation.dart';
export 'models/exceptions.dart';
export 'models/member.dart';
export 'models/message.dart';
export 'models/presence.dart';
export 'models/quality.dart';
export 'models/role.dart';
export 'models/seat.dart';
export 'models/seat_error.dart';
export 'models/speaker_event.dart';
export 'models/stage.dart';
export 'models/stream_type.dart';
export 'models/token.dart';
