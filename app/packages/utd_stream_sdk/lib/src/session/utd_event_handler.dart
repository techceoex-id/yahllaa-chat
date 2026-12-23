import 'package:utd_media_client/utd_media_client.dart' show RemoteParticipant;

import '../core/connection_state.dart';
import '../models.dart';

/// A single, assignable place to register for everything a session emits —
/// the imperative counterpart to the per-field `ValueListenable`s, modelled on
/// zego's assignable callbacks but per-session (no global statics, so multiple
/// concurrent sessions stay independent).
///
/// Assign the fields you care about and hand it to `session.setEventHandler`.
/// Every field is optional; unset ones are simply not called. The reactive
/// `ValueListenable`s and the raw `events` stream remain available alongside it.
///
/// ```dart
/// session.setEventHandler(UTDStreamEventHandler(
///   onConnectionStateChanged: (s) => print('state: $s'),
///   onSeatUpdate: (grid) => rebuildSeats(grid),
///   onForceExit: (reason) => leaveScreen(reason),
/// ));
/// ```
class UTDStreamEventHandler {
  const UTDStreamEventHandler({
    this.onConnectionStateChanged,
    this.onForceExit,
    this.onError,
    this.onUserJoined,
    this.onUserLeft,
    this.onSeatUpdate,
    this.onSpeakerEvent,
    this.onStageUpdate,
    this.onStageRequest,
    this.onRoleChanged,
    this.onChatLockChanged,
    this.onChatBansChanged,
    this.onCallStateChanged,
    this.onData,
  });

  /// The connection lifecycle changed.
  final void Function(UTDConnectionState state)? onConnectionStateChanged;

  /// The session was forcibly ended (ban / takeover / kick / reconnect timeout).
  final void Function(UTDForceExitReason reason)? onForceExit;

  /// A recoverable error occurred outside an awaited call (e.g. a background
  /// re-sync or an audio-routing failure).
  final void Function(UTDStreamException error)? onError;

  /// A remote participant joined.
  final void Function(RemoteParticipant participant)? onUserJoined;

  /// A remote participant left.
  final void Function(RemoteParticipant participant)? onUserLeft;

  /// The seat grid changed (`audio_room`).
  final void Function(UTDSeatGrid grid)? onSeatUpdate;

  /// A speaker request/invitation signal arrived (`audio_room`).
  final void Function(UTDSpeakerEvent event)? onSpeakerEvent;

  /// The live-stream stage roster changed.
  final void Function(List<UTDStageMember> members)? onStageUpdate;

  /// A viewer raised a hand to join the stage (`live_stream`).
  final void Function(String identity)? onStageRequest;

  /// A participant's role changed (self or others).
  final void Function(UTDRoleChange change)? onRoleChanged;

  /// In-room chat was locked/unlocked.
  final void Function(bool locked)? onChatLockChanged;

  /// The room's list of people banned from writing (`_chat_bans` in the room metadata) as the engine sent it, or null when it was cleared.
  /// It arrives with every metadata update that carries it, so a missed message is repaired by the next one.
  final void Function(Object? chatBans)? onChatBansChanged;

  /// A 1:1 call's status changed.
  final void Function(UTDCallStatus status)? onCallStateChanged;

  /// Any decoded data-channel message not consumed by a typed callback above.
  final void Function(Map<String, dynamic> data)? onData;
}
