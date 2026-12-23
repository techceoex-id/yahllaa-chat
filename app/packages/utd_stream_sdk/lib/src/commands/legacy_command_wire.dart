/// Read-only compatibility with the wire format of the predecessor package
/// (`utd_gift_kit` 0.1.0, published). Servers and apps built on it send
/// `{"type": "_utd_gift", "gift_id": ...}`. This file is the ONLY place that
/// knows those names: it turns such a message into the current shape before it
/// is decoded. Nothing in this package ever WRITES the old names.
library;

import 'room_commands.dart';

const String _legacyType = '_utd_gift';
const String _legacyIdKey = 'gift_id';

/// Whether [type] is the message type of the predecessor (a participant sends it, so it is not a reserved type of the engine).
bool utdIsLegacyCommandType(Object? type) => type == _legacyType;

/// [data] in the current shape when it is a legacy message, else null.
Map<String, dynamic>? utdUpgradeLegacyCommandMessage(Map<String, dynamic> data) {
  if (data['type'] != _legacyType) return null;
  return <String, dynamic>{
    ...data,
    'type': kUTDRoomCommandType,
    'cue_id': data['cue_id'] ?? data[_legacyIdKey],
  };
}
