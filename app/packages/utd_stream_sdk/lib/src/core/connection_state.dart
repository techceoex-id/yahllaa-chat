/// Connection lifecycle of a [UTDRoom], richer than a plain connected/not bool.
///
/// Mirrors zego's `onRoomStateChanged` reason model adapted to the media engine: the
/// transport auto-reconnects, so [reconnecting] is a distinct state from a
/// terminal [disconnected], and [forceExit] marks a server-driven removal
/// (ban / takeover / unrecoverable reconnect) the host must handle.
enum UTDConnectionState {
  /// Not connected (initial state, or after a normal leave).
  disconnected,

  /// A connect attempt is in flight.
  connecting,

  /// Connected and live.
  connected,

  /// The transport dropped and the media engine is auto-reconnecting.
  reconnecting,

  /// The server removed this session, or reconnection ultimately failed — the
  /// session is over and the host should leave the screen.
  forceExit,
}

/// Why a session was forcibly ended, delivered via the force-exit funnel.
enum UTDForceExitReason {
  /// The acting identity was banned from the room.
  banned,

  /// Single-active-session takeover — this account signed in on another device.
  signedInElsewhere,

  /// The host/admin kicked this participant.
  kicked,

  /// Reconnection exceeded the recovery window and was abandoned.
  reconnectTimeout,

  /// The engine refused the redial with a final answer (forbidden, the room no
  /// longer exists, the credentials were refused twice). The reason is in
  /// `UTDRoom.lastRejoinError`. Added in 0.4.0: a `switch` over this enum that
  /// has no default must add the case.
  refused,

  /// The room was closed while this session was away: the redial found it
  /// finished (`room_not_active`) and did not bring it back. Added in 0.4.0.
  roomClosed,

  /// The service of the project is suspended: the engine removed everybody in the same moment (`_removed` with
  /// `reason: service_suspended`). Show "the service is suspended" and do not dial again: a new token is refused until the
  /// project is active. The cause is never in the message. Added in 0.11.0: a `switch` over this enum that has no default must
  /// add the case.
  serviceSuspended,
}
