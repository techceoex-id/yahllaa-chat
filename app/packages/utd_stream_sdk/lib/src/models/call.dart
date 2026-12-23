import 'parsing.dart';
import 'stream_type.dart';

/// Lifecycle of a 1:1 call, mirroring the engine call states.
enum UTDCallStatus {
  /// The call row was created; the callee has not been rung yet.
  initiating,

  /// The callee is being rung (their device should show an incoming call).
  ringing,

  /// Both parties accepted; the media room is live.
  active,

  /// The call ended normally (either side hung up).
  ended,

  /// The callee declined.
  rejected,

  /// The callee was already on another call.
  busy,

  /// The callee never answered within the ring window.
  missed,
}

/// Map an engine status string to a [UTDCallStatus], defaulting to `ended` for
/// any unknown/terminal value so the UI fails closed rather than hanging.
UTDCallStatus callStatusFromWire(String? s) {
  switch (s) {
    case 'initiating':
      return UTDCallStatus.initiating;
    case 'ringing':
      return UTDCallStatus.ringing;
    case 'active':
      return UTDCallStatus.active;
    case 'rejected':
      return UTDCallStatus.rejected;
    case 'busy':
      return UTDCallStatus.busy;
    case 'missed':
      return UTDCallStatus.missed;
    default:
      return UTDCallStatus.ended;
  }
}

/// A 1:1 call as returned by the engine (`POST /api/v1/calls` and its actions).
///
/// Action responses are partial (`{call_id, status, token?, url?, room_name?}`),
/// so [token]/[url] are only present on the create/accept responses that join a
/// media room.
class UTDCall {
  const UTDCall({
    required this.callId,
    required this.status,
    required this.type,
    this.roomName,
    this.token,
    this.url,
    this.calleeIdentity,
    this.callerIdentity,
  });

  /// The engine call id, used to drive every subsequent action.
  final String callId;

  /// The current lifecycle state.
  final UTDCallStatus status;

  /// Whether this is an `audioCall` or `videoCall`.
  final UTDStreamType type;

  /// The media engine room name backing the call, when assigned.
  final String? roomName;

  /// The media engine JWT to connect with, present on create/accept responses.
  final String? token;

  /// The media engine URL to connect to, present on create/accept responses.
  final String? url;

  /// The callee's identity, when echoed by the engine.
  final String? calleeIdentity;

  /// The caller's identity, when echoed by the engine.
  final String? callerIdentity;

  /// Whether [token] and [url] are both present — i.e. this response can join a
  /// media room.
  bool get canConnect => (token?.isNotEmpty ?? false) && (url?.isNotEmpty ?? false);

  factory UTDCall.fromJson(Map<String, dynamic> j) => UTDCall(
    callId: (j['call_id'] ?? '') as String,
    status: callStatusFromWire(j['status'] as String?),
    type: (j['type'] == 'video') ? UTDStreamType.videoCall : UTDStreamType.audioCall,
    roomName: stringOrNull(j['room_name']),
    token: stringOrNull(j['token']),
    url: stringOrNull(j['url']),
    calleeIdentity: stringOrNull(j['callee_identity']),
    callerIdentity: stringOrNull(j['caller_identity']),
  );
}
