import '../models.dart';
import 'connection_state.dart';

/// Dispatches the engine's decoded the media engine data-channel messages (already
/// `utf8`+`json` decoded by [UTDRoom]) to typed callbacks by their `type`
/// discriminator. Headless and UI-free: it parses payloads into SDK models and
/// hands them to the owning session.
///
/// Recognized `type`s and where they route:
/// - `_seat_update` → [onSeatUpdate] (full [UTDSeatGrid])
/// - `_mode_change` → [onModeChange]
/// - `_speaker_*` (request, approved, rejected, invitation, accepted, declined, expired) → [onSpeakerEvent]
/// - `_stage_update` → [onStageUpdate]; `_stage_request` → [onStageRequest]
/// - `_role_change` → [onRoleChange]
/// - `_chat_lock`   → [onChatLock]
/// - `_banned` / `_kicked` → [onForceExit]
/// - anything else  → [onUnhandled]
class UTDDataRouter {
  UTDDataRouter({
    this.onSeatUpdate,
    this.onModeChange,
    this.onSpeakerEvent,
    this.onStageUpdate,
    this.onStageRequest,
    this.onRoleChange,
    this.onChatLock,
    this.onForceExit,
    this.onKicked,
    this.onUnhandled,
  });

  /// A full seat grid push (`_seat_update`).
  final void Function(UTDSeatGrid grid)? onSeatUpdate;

  /// A seat-mode/count change (`_mode_change`), usually followed by a
  /// `_seat_update` carrying the rebuilt grid.
  final void Function(int? seatCount, String? modeId)? onModeChange;

  /// Any `_speaker_*` request/invitation signal.
  final void Function(UTDSpeakerEvent event)? onSpeakerEvent;

  /// A stage roster push (`_stage_update`) — the co-publisher set.
  final void Function(List<UTDStageMember> members)? onStageUpdate;

  /// A viewer raised a hand to join the stage (`_stage_request`).
  final void Function(String identity)? onStageRequest;

  /// A role change broadcast (`_role_change`).
  final void Function(UTDRoleChange change)? onRoleChange;

  /// A chat lock/unlock broadcast (`_chat_lock`).
  final void Function(bool locked)? onChatLock;

  /// A server-driven removal: ban (`_banned`), takeover (`_kicked`) or removal by the host (`_removed`).
  final void Function(UTDForceExitReason reason)? onForceExit;

  /// A `_kicked` message: the engine's `reason` (`signed_in_elsewhere` for a takeover) and, when the engine knows it,
  /// the device that took over (`by_device_id`, an opaque id, never shown to a user). When set it replaces
  /// [onForceExit] for `_kicked`, because comparing the device with this one needs the local device id.
  final void Function(String? reason, String? byDeviceId)? onKicked;

  /// Any message whose `type` is not one of the above.
  final void Function(Map<String, dynamic> data)? onUnhandled;

  /// Route one decoded data message.
  void handle(Map<String, dynamic> data) {
    switch (data['type']) {
      case '_seat_update':
        onSeatUpdate?.call(UTDSeatGrid.fromJson(data));
      case '_mode_change':
        onModeChange?.call(_int(data['seat_count']), _str(data['mode_id']));
      case '_speaker_request':
      case '_speaker_request_approved':
      case '_speaker_request_rejected':
      case '_speaker_invitation':
      case '_speaker_invitation_accepted':
      case '_speaker_invitation_declined':
      case '_speaker_invitation_expired':
        final e = UTDSpeakerEvent.fromData(data);
        if (e != null) onSpeakerEvent?.call(e);
      case '_stage_update':
        final members =
            (data['members'] as List?)
                ?.map((m) => UTDStageMember.fromJson((m as Map).cast<String, dynamic>()))
                .toList(growable: false) ??
            const <UTDStageMember>[];
        onStageUpdate?.call(members);
      case '_stage_request':
        final id = _str(data['identity']);
        if (id != null) onStageRequest?.call(id);
      case '_role_change':
        onRoleChange?.call(UTDRoleChange.fromJson(data));
      case '_chat_lock':
        onChatLock?.call(data['locked'] == true);
      case '_banned':
        onForceExit?.call(UTDForceExitReason.banned);
      case '_removed':
        // The host or an admin removed this user (a kick, which is NOT a ban and NOT a takeover). Sent just before the removal, so
        // the reason is known when the disconnect lands. `reason: banned` is a ban; anything else, `kicked` included, is a kick.
        // `reason: service_suspended` is the whole project being stopped: everybody is removed at once, nobody is to blame.
        onForceExit?.call(switch (data['reason']) {
          'banned' => UTDForceExitReason.banned,
          'service_suspended' => UTDForceExitReason.serviceSuspended,
          _ => UTDForceExitReason.kicked,
        });
      case '_kicked':
        final handler = onKicked;
        if (handler != null) {
          final by = data['by_device_id'];
          handler(data['reason'] as String?, by is String && by.isNotEmpty ? by : null);
          return;
        }
        final reason =
            data['reason'] == 'signed_in_elsewhere' ? UTDForceExitReason.signedInElsewhere : UTDForceExitReason.kicked;
        onForceExit?.call(reason);
      default:
        onUnhandled?.call(data);
    }
  }

  static int? _int(Object? v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);
  static String? _str(Object? v) => (v is String && v.isNotEmpty) ? v : null;
}
