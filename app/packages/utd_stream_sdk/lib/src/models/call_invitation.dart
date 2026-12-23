import 'parsing.dart';
import 'stream_type.dart';

/// An incoming 1:1 call delivered over the signalling WebSocket
/// (`call.invitation`). The callee answers with `UTDSignalClient.acceptCall`
/// (or rejects/marks busy).
class UTDCallInvitation {
  const UTDCallInvitation({
    required this.callId,
    required this.callerIdentity,
    this.callerName,
    this.type = UTDStreamType.audioCall,
    this.metadata,
  });

  /// The call id to answer.
  final String callId;

  /// The caller's identity.
  final String callerIdentity;

  /// The caller's display name, when provided.
  final String? callerName;

  /// Whether the call is audio or video.
  final UTDStreamType type;

  /// Arbitrary caller-supplied metadata, when any.
  final Map<String, dynamic>? metadata;

  factory UTDCallInvitation.fromData(Map<String, dynamic> d) => UTDCallInvitation(
    callId: (d['call_id'] ?? '') as String,
    callerIdentity: (d['caller_identity'] ?? '') as String,
    callerName: stringOrNull(d['caller_name']),
    type: d['type'] == 'video' ? UTDStreamType.videoCall : UTDStreamType.audioCall,
    metadata: d['metadata'] is Map ? (d['metadata'] as Map).cast<String, dynamic>() : null,
  );
}

/// A non-invitation call signal pushed over the WebSocket after an invite —
/// `call.ringing` / `accepted` / `rejected` / `busy` / `ended`.
enum UTDCallSignalKind { ringing, accepted, rejected, busy, ended }

/// Maps a `call.*` push frame type to a [UTDCallSignalKind], or null for
/// `call.invitation` (handled separately) / unknown.
UTDCallSignalKind? utdCallSignalKindFromType(String? frameType) => switch (frameType) {
  'call.ringing' => UTDCallSignalKind.ringing,
  'call.accepted' => UTDCallSignalKind.accepted,
  'call.rejected' => UTDCallSignalKind.rejected,
  'call.busy' => UTDCallSignalKind.busy,
  'call.ended' => UTDCallSignalKind.ended,
  _ => null,
};

/// A progress update on an in-flight call (other than the initial invitation).
class UTDCallUpdate {
  const UTDCallUpdate({required this.kind, required this.callId, this.data = const {}});

  /// What happened.
  final UTDCallSignalKind kind;

  /// The affected call id.
  final String callId;

  /// The raw push payload, for any extra fields.
  final Map<String, dynamic> data;

  factory UTDCallUpdate.fromFrame(UTDCallSignalKind kind, Map<String, dynamic> data) =>
      UTDCallUpdate(kind: kind, callId: (data['call_id'] ?? '') as String, data: data);
}
