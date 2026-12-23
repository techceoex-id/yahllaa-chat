import 'parsing.dart';

/// The kind of a realtime speaker-flow signal in an `audio_room`.
enum UTDSpeakerEventKind {
  /// A listener asked to speak (`_speaker_request`). Notifies hosts.
  requested,

  /// A pending request was approved (`_speaker_request_approved`).
  requestApproved,

  /// A pending request was rejected (`_speaker_request_rejected`).
  requestRejected,

  /// A host invited a listener to speak (`_speaker_invitation`).
  invited,

  /// An invitation was accepted (`_speaker_invitation_accepted`).
  invitationAccepted,

  /// An invitation was declined (`_speaker_invitation_declined`).
  invitationDeclined,

  /// The window of an invitation closed without an answer (`_speaker_invitation_expired`). Sent to both the invitee and the inviter.
  invitationExpired,
}

/// A typed view of the `_speaker_*` data-channel signals. Only the fields the
/// matching engine payload carries are populated.
class UTDSpeakerEvent {
  const UTDSpeakerEvent({
    required this.kind,
    this.identity,
    this.targetIdentity,
    this.inviterIdentity,
    this.requestId,
    this.invitationId,
    this.seatIndex,
  });

  /// Which signal this is.
  final UTDSpeakerEventKind kind;

  /// The requesting/accepting/declining identity, when present.
  final String? identity;

  /// The invited target's identity (on `_speaker_invitation`).
  final String? targetIdentity;

  /// The inviter's identity (on `_speaker_invitation`).
  final String? inviterIdentity;

  /// The speaker-request id (request flow).
  final int? requestId;

  /// The invitation id (invitation flow).
  final int? invitationId;

  /// The seat index involved, when the engine assigned one.
  final int? seatIndex;

  /// Build from a decoded `_speaker_*` data message; returns null for an
  /// unrecognized `type`.
  static UTDSpeakerEvent? fromData(Map<String, dynamic> d) {
    final kind = switch (d['type']) {
      '_speaker_request' => UTDSpeakerEventKind.requested,
      '_speaker_request_approved' => UTDSpeakerEventKind.requestApproved,
      '_speaker_request_rejected' => UTDSpeakerEventKind.requestRejected,
      '_speaker_invitation' => UTDSpeakerEventKind.invited,
      '_speaker_invitation_accepted' => UTDSpeakerEventKind.invitationAccepted,
      '_speaker_invitation_declined' => UTDSpeakerEventKind.invitationDeclined,
      '_speaker_invitation_expired' => UTDSpeakerEventKind.invitationExpired,
      _ => null,
    };
    if (kind == null) return null;
    return UTDSpeakerEvent(
      kind: kind,
      identity: stringOrNull(d['identity']),
      targetIdentity: stringOrNull(d['target_identity']),
      inviterIdentity: stringOrNull(d['inviter_identity']),
      requestId: intFromJson(d['request_id']),
      invitationId: intFromJson(d['invitation_id']),
      seatIndex: intFromJson(d['seat_index']),
    );
  }
}
