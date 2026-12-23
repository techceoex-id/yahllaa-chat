import 'dart:async';
import 'package:flutter/foundation.dart';

import '../core/connection_state.dart';
import '../core/data_router.dart';
import '../core/reconnect_schedule.dart';
import '../core/utd_room.dart';
import '../models.dart';
import '../moderation/utd_moderation.dart';
import '../pk/pk_controller.dart';
import '../pk/pk_cross_publisher.dart';
import '../pk/pk_media_backend.dart';
import '../video/video_options.dart';
import 'utd_session.dart';

/// Live stream session: one host publishes audio+video; unlimited viewers
/// subscribe; the host can promote any number of viewers to co-publish (the
/// engine imposes NO cap — the app decides how many tiles to surface). Co-host
/// promotion is server-authoritative: the SDK calls the stage REST and reacts to
/// the resulting permission change; it never elevates itself.
///
/// The [stage] roster updates reactively from `_stage_update` data messages (no
/// polling needed), with a REST re-sync on reconnect.
class UTDLiveStreamSession extends UTDSession {
  /// [videoOptions] (opt-in, see [UTDVideoOptions]) is given to the [UTDRoom] this session builds; without it the room is what it was before.
  UTDLiveStreamSession({
    required super.api,
    required this.roomName,
    required this.isHost,
    UTDReconnectSchedule? reconnectSchedule,
    UTDVideoOptions? videoOptions,
  }) : super(
         type: UTDStreamType.liveStream,
         room: reconnectSchedule == null && videoOptions == null ? null : UTDRoom(schedule: reconnectSchedule ?? const UTDReconnectSchedule(), videoOptions: videoOptions),
       ) {
    _router = UTDDataRouter(
      onStageUpdate: _applyStage,
      onStageRequest: (id) => handler?.onStageRequest?.call(id),
      onRoleChange: (c) => handler?.onRoleChanged?.call(c),
      onChatLock: (l) => handler?.onChatLockChanged?.call(l),
      onForceExit: room.triggerForceExit,
      onKicked: (reason, by) => unawaited(room.handleKicked(reason: reason, byDeviceId: by)),
      onUnhandled: (d) => handler?.onData?.call(d),
    );
    registerSub(room.dataStream.listen(_router.handle));
    room.onLightSync = () async {
      await refreshStage();
      await _battles?.refreshFromRoomState();
    };
    room.onFullSync = () async {
      await refreshStage();
      await _battles?.refreshFromRoomState();
    };
    room.connectionState.addListener(_onConn);
  }

  /// The room name (un-prefixed).
  final String roomName;

  /// Whether this session joined as the host.
  final bool isHost;

  late final UTDDataRouter _router;
  bool _seeded = false;

  /// Current stage members (host + co-publishers), updated reactively.
  final ValueNotifier<List<UTDStageMember>> stage = ValueNotifier(const []);

  void _onConn() {
    if (!_seeded && room.connectionState.value == UTDConnectionState.connected) {
      _seeded = true;
      refreshStage();
    }
    if (_battles != null && room.connectionState.value == UTDConnectionState.connected) _startBattles();
  }

  UTDPkController? _battles;
  UTDPkMediaClientBackend? _pkBackend;

  /// PK battles on this stream (the connection side: invite, answer, end, the random match, and the battle the engine tells). Created on first use and started once the room is connected.
  /// Host-only actions are refused locally on a viewer session. The screens stay with the kit; the points come from your server to the engine.
  UTDPkController get battles {
    final existing = _battles;
    if (existing != null) return existing;
    final c = UTDPkController(
      api: api.pk,
      roomName: roomName,
      data: room.dataStream,
      isLocalHost: () => isHost,
      localIdentity: () => room.localParticipant?.identity,
      // only a host publishes into the opponent's room
      crossPublisher: isHost ? UTDPkMediaPublisher(backend: _pkBackend = UTDPkMediaClientBackend(room), videoOptions: room.videoOptions) : null,
    );
    _battles = c;
    if (room.connectionState.value == UTDConnectionState.connected) _startBattles();
    return c;
  }

  void _startBattles() {
    final c = _battles;
    if (c == null) return;
    c.start();
    unawaited(c.refreshFromRoomState());
  }

  void _applyStage(List<UTDStageMember> members) {
    stage.value = members;
    handler?.onStageUpdate?.call(members);
  }

  /// Host: begin broadcasting (publish camera + mic). Viewers never call this.
  Future<void> goLive({bool withVideo = true}) async {
    await room.setMicrophone(true);
    if (withVideo) await room.setCamera(true);
  }

  /// Re-fetch the stage roster from the engine and update [stage].
  Future<void> refreshStage() async {
    try {
      _applyStage(await api.getStage(roomName));
    } on UTDStreamException catch (e) {
      handler?.onError?.call(e);
    }
  }

  /// Host/admin: promote a viewer to co-publish (audio+video). Unbounded.
  Future<void> inviteToStage(String identity) async {
    await api.addToStage(roomName, identity);
    await refreshStage();
  }

  /// Host/admin: remove a co-publisher (back to viewer).
  Future<void> removeFromStage(String identity) async {
    await api.removeFromStage(roomName, identity);
    await refreshStage();
  }

  /// Viewer: raise a hand to be promoted (notifies the host).
  Future<void> requestStage() => api.requestStage(roomName);

  /// Co-publisher: step down to a viewer.
  Future<void> leaveStage() async {
    await api.leaveStage(roomName);
    await room.setCamera(false);
    await room.setMicrophone(false);
  }

  /// The members of this room, one page at a time with the `total` of the whole list. A user token can read it only
  /// while in the room: otherwise it throws a [UTDStreamException] with `isNotAMember` true. The engine caches the
  /// list for 2 seconds, so a join or a leave can take that long to show.
  Future<UTDMemberPage> members({int? page, int? perPage}) => api.listMembers(roomName, page: page, perPage: perPage);

  /// Post a connection-quality report for this stream (rate-limited to 1/10s).
  Future<void> reportQuality(UTDQualityReport report) => api.reportQuality(roomName, report);

  /// Host/admin moderation for this stream (ban, kick, roles, chat lock, …).
  late final UTDModeration moderation = UTDModeration(api, roomName);

  @override
  Future<void> dispose() async {
    room.connectionState.removeListener(_onConn);
    _battles?.dispose();
    _pkBackend?.dispose();
    stage.dispose();
    await super.dispose();
  }
}
