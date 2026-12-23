import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/reconnect_schedule.dart';
import '../core/utd_room.dart';
import '../foreground/foreground_service.dart';
import '../models.dart';
import '../moderation/utd_moderation.dart';
import '../core/seat_revision.dart' show UTDSeatRevisionGuard;
import '../seats/seat_actions.dart';
import 'room_state.dart';
import 'utd_session.dart';

/// Audio room session: speakers occupy seats and publish mic; listeners
/// subscribe. Publishing is seat occupancy, not a token role — taking a seat is
/// what the engine grants publish for. Raise-hand (request) + host
/// approve/invite drive promotion. Audio-only by design.
///
/// Live room state (the seat grid, chat lock, and roles) is kept reactive from
/// the engine's data channel + room metadata; a reconnect re-syncs via the
/// engine REST as a fallback, guarded so a slow fetch can't clobber a fresher
/// realtime push.
class UTDAudioRoomSession extends UTDSession {
  UTDAudioRoomSession({
    required super.api,
    required this.roomName,
    required this.isHost,
    UTDReconnectSchedule? reconnectSchedule,
    UTDForegroundServiceConfig? foregroundService,
  }) : super(
         type: UTDStreamType.audioRoom,
         room: reconnectSchedule == null && foregroundService == null
             ? null
             : UTDRoom(
                 schedule: reconnectSchedule ?? const UTDReconnectSchedule(),
                 foregroundService: foregroundService ?? UTDForegroundServiceConfig.enabledDefault,
               ),
       ) {
    _state = UTDRoomState(room: room, handler: () => handler, fetchSeats: () => api.getSeats(roomName));
  }

  /// The room name (un-prefixed).
  final String roomName;

  /// Whether this session joined as the room host.
  final bool isHost;

  /// The live state of the room (seat grid, chat lock, roles), kept from the room's own data.
  late final UTDRoomState _state;

  /// Test seam: the revision guard of this session.
  @visibleForTesting
  // ignore: invalid_use_of_visible_for_testing_member
  UTDSeatRevisionGuard get debugRevisions => _state.debugRevisions;

  bool _iAmSeated() {
    final me = room.localParticipant?.identity;
    return me != null && seats.value.seatOf(me) != null;
  }

  /// Every seat action with its reasons, safe repeats and publish check. The session methods below call it;
  /// the UIKit calls it too, so the logic lives once. Replace [UTDSeatActions.policy] only in tests.
  late final UTDSeatActions seatActions = UTDSeatActions(
    api: api,
    roomName: roomName,
    connection: room.connectionState,
    syncSeats: _state.sync,
    isSeated: _iAmSeated,
    canPublish: () => room.room == null ? null : room.canPublish.value,
    mutedOnPurpose: () {
      final me = room.localParticipant?.identity;
      return _state.forceMuted || (me != null && (seats.value.seatOf(me)?.muted ?? false));
    },
  );

  /// Why the last seat action failed (or `permissions_pending` while seated without a working mic), or null.
  /// Every action also throws; this is the same reason for a UI that listens instead of catching.
  ValueListenable<UTDSeatError?> get seatError => seatActions.error;

  /// The live seat grid (seats, mode, pending requests).
  ValueNotifier<UTDSeatGrid> get seats => _state.seats;

  /// Whether in-room chat is currently locked by a host.
  ValueNotifier<bool> get chatLocked => _state.chatLocked;

  /// Overlay of identity → role from `_role_change` broadcasts.
  ValueNotifier<Map<String, String>> get roles => _state.roles;

  /// The pending speaker requests (request mode), from the current grid.
  List<UTDSpeakerRequest> get speakerRequests => seats.value.requests;

  /// The role last seen for [identity], or null if unknown.
  String? roleOf(String identity) => roles.value[identity];

  // ── Control surface ──

  /// Host: configure the seat grid (count + free/request mode). Usually passed
  /// at join instead. Returns the resulting [UTDSeatGrid].
  Future<UTDSeatGrid> setupSeats({int? seatCount, String? seatMode, String? modeId}) async {
    final grid = await api.setupSeats(roomName, seatCount: seatCount, seatMode: seatMode, modeId: modeId);
    _state.applyGrid(grid);
    return grid;
  }

  /// Fetch the current [UTDSeatGrid] and update the reactive state.
  Future<UTDSeatGrid> getSeats() async {
    final grid = await api.getSeats(roomName);
    _state.applyGrid(grid);
    return grid;
  }

  /// Take a seat (become a speaker). The engine grants publish server-side;
  /// [setMicrophone] then waits for that grant before turning the mic on.
  ///
  /// Throws the engine's refusal (see `UTDStreamException.seatError` for the reason code). Repeats itself
  /// safely after a lost answer; see [UTDSeatActions].
  Future<void> takeSeat(int index) async {
    final gen = _state.seatGen;
    _state.applyMutationState(await seatActions.take(index), gen);
    await room.setMicrophone(true);
  }

  @override
  Future<void> leaveForBackgroundLimit() async {
    try {
      await leaveSeat();
    } catch (_) {
      // the seat is freed by the engine when the user disconnects
    }
    await super.leaveForBackgroundLimit();
  }

  /// Leave the seat (back to listener); the engine revokes publish.
  Future<void> leaveSeat() async {
    await seatActions.leave();
    await room.setMicrophone(false);
  }

  /// Listener: request to speak (in request mode); a host approves.
  Future<void> requestToSpeak() => seatActions.run(() => api.requestToSpeak(roomName));

  /// Host: approve a pending speaker request by id.
  Future<void> approveSpeaker(int requestId) => seatActions.run(() => api.approveSpeaker(roomName, requestId));

  /// Host: invite a listener to speak (optionally onto a specific seat).
  Future<void> inviteToSpeak(String identity, {int? seatIndex}) =>
      seatActions.run(() => api.inviteToSpeak(roomName, identity, seatIndex: seatIndex));

  /// Listener: cancel your own pending speak request.
  Future<void> cancelRequestToSpeak() => seatActions.run(() => api.cancelSpeakerRequest(roomName));

  /// Host: list pending speaker requests from the engine.
  Future<List<UTDSpeakerRequest>> listSpeakerRequests() => seatActions.run(() => api.listSpeakerRequests(roomName));

  /// Host: reject a pending speaker request by id.
  Future<void> rejectSpeaker(int requestId) => seatActions.run(() => api.rejectSpeaker(roomName, requestId));

  /// Invited listener: accept a speak invitation by id.
  Future<void> acceptInvitation(int invitationId) => seatActions.run(() => api.acceptInvitation(roomName, invitationId));

  /// Invited listener: decline a speak invitation by id.
  Future<void> declineInvitation(int invitationId) => seatActions.run(() => api.declineInvitation(roomName, invitationId));

  /// Move your occupied seat to [targetSeat].
  Future<void> moveSeat(int targetSeat) async {
    final gen = _state.seatGen;
    _state.applyMutationState(await seatActions.move(targetSeat), gen);
  }

  /// Host: remove the occupant of [index] (back to listener).
  Future<void> kickSeat(int index) => seatActions.run(() => api.kickSeat(roomName, index));

  /// Host: lock [index] so no one can take it.
  Future<void> lockSeat(int index) => seatActions.run(() => api.lockSeat(roomName, index));

  /// Host: unlock [index].
  Future<void> unlockSeat(int index) => seatActions.run(() => api.unlockSeat(roomName, index));

  /// Host: force-mute the occupant of [index].
  Future<void> muteSeat(int index) => seatActions.run(() => api.muteSeat(roomName, index));

  /// Host: force-unmute the occupant of [index].
  Future<void> unmuteSeat(int index) => seatActions.run(() => api.unmuteSeat(roomName, index));

  /// The members of this room, one page at a time with the `total` of the whole list. A user token can read it only
  /// while in the room: otherwise it throws a [UTDStreamException] with `isNotAMember` true. The engine caches the
  /// list for 2 seconds, so a join or a leave can take that long to show.
  Future<UTDMemberPage> members({int? page, int? perPage}) => api.listMembers(roomName, page: page, perPage: perPage);

  /// Post a connection-quality report for this room (rate-limited to 1/10s).
  Future<void> reportQuality(UTDQualityReport report) => api.reportQuality(roomName, report);

  /// Host/admin moderation for this room (ban, kick, roles, chat lock, …).
  late final UTDModeration moderation = UTDModeration(api, roomName);

  @override
  Future<void> dispose() async {
    seatActions.dispose();
    _state.dispose();
    await super.dispose();
  }
}
