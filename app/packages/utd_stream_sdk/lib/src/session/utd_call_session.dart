import 'package:flutter/foundation.dart';

import '../models.dart';
import 'utd_session.dart';

/// 1:1 call session (audio_call or video_call). Both parties publish; the room is capped at 2 by the
/// engine. The caller `start()`s a call; the callee `accept()`s an incoming one (the call_id arrives
/// out-of-band — push or the engine presence socket, which is outside this headless SDK).
class UTDCallSession extends UTDSession {
  UTDCallSession({required super.api, required super.type})
    : assert(type.isCall, 'UTDCallSession is only for audio_call / video_call') {
    status.addListener(_onStatus);
  }

  /// The current call status, or null before [start]/[accept].
  final ValueNotifier<UTDCallStatus?> status = ValueNotifier(null);

  /// The current call id, or null before [start]/[accept].
  final ValueNotifier<String?> callId = ValueNotifier(null);

  void _onStatus() {
    final s = status.value;
    if (s != null) handler?.onCallStateChanged?.call(s);
  }

  /// Caller side: create the call, ring the callee, and join the call room. Returns the engine call.
  Future<UTDCall> start({required String calleeIdentity, String? calleeName, Map<String, dynamic>? metadata}) async {
    final call = await api.createCall(
      calleeIdentity: calleeIdentity,
      type: type,
      calleeName: calleeName,
      metadata: metadata,
    );
    callId.value = call.callId;
    status.value = call.status;
    if (call.canConnect) {
      await _connectAndPublish(call.url!, call.token!);
    }
    return call;
  }

  /// Callee side: accept an incoming call (by id) and join the call room.
  Future<UTDCall> accept(String id) async {
    final call = await api.acceptCall(id);
    callId.value = call.callId;
    // Reflect the engine's actual status rather than assuming `active`: the
    // accept can resolve to ended/busy if the caller bailed first.
    status.value = call.status;
    if (call.canConnect) {
      await _connectAndPublish(call.url!, call.token!);
    }
    return call;
  }

  Future<void> ringing(String id) async => status.value = (await api.callRinging(id)).status;
  Future<void> reject(String id) async => status.value = (await api.rejectCall(id)).status;
  Future<void> busy(String id) async => status.value = (await api.markBusy(id)).status;

  /// Hang up the active call (ends it server-side and disconnects the media room).
  Future<void> end() async {
    final id = callId.value;
    if (id != null) {
      try {
        status.value = (await api.endCall(id)).status;
      } on UTDStreamException {
        // Expected when the call already reached a terminal state (the other
        // side ended first, or a duplicate end). Local teardown still proceeds;
        // a programming error (non-UTDStreamException) is left to propagate.
        status.value = UTDCallStatus.ended;
      }
    }
    await room.disconnect();
  }

  Future<void> _connectAndPublish(String url, String token) async {
    await room.connect(url, token);
    // Both call participants are publishers: enable mic always, camera for video calls.
    await room.setMicrophone(true);
    if (type == UTDStreamType.videoCall) {
      await room.setCamera(true);
    }
  }

  @override
  Future<void> dispose() async {
    status.removeListener(_onStatus);
    status.dispose();
    callId.dispose();
    await super.dispose();
  }
}
