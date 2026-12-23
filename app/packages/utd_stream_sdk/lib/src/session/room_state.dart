import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/connection_state.dart';
import '../core/data_router.dart';
import '../core/seat_revision.dart';
import '../core/utd_room.dart';
import '../models.dart';
import 'utd_event_handler.dart';

/// The live state of an audio room, kept from the room's own data: the seat grid, the chat lock, the roles seen, and the signals that
/// come with them (speaker requests and invitations, a removal, the chat bans).
///
/// It listens to a [UTDRoom] (the engine's data channel and the room metadata), parses what arrives, guards the order of the seat
/// snapshots, and re-reads the seats over REST after a reconnect without ever overwriting a fresher push. It owns no HTTP of its own:
/// the seat snapshot comes from [fetchSeats]. A session ([UTDAudioRoomSession]) uses one, and so does a UI that runs its own
/// connection and its own actions on top of the same room.
///
/// [wireSyncHooks] hands the room's recovery (`onLightSync`/`onFullSync`) to this state; [handleRemovals] lets it end the session on a
/// `_banned` / `_kicked` message; [seedOnConnect] reads the metadata and the seats over REST at the first connect. A UI that already does these itself passes false for each.
class UTDRoomState {
  UTDRoomState({
    required this.room,
    required this.handler,
    required this.fetchSeats,
    bool wireSyncHooks = true,
    bool handleRemovals = true,
    bool seedOnConnect = true,
  }) : _seedOnConnect = seedOnConnect {
    _router = UTDDataRouter(
      onSeatUpdate: applyGrid,
      onModeChange: _applyModeChange,
      onSpeakerEvent: (e) => handler()?.onSpeakerEvent?.call(e),
      onRoleChange: _onRoleChange,
      onChatLock: _setChatLocked,
      onForceExit: handleRemovals ? room.triggerForceExit : null,
      onKicked: handleRemovals ? (reason, by) => unawaited(room.handleKicked(reason: reason, byDeviceId: by)) : null,
      onUnhandled: _onUnhandled,
    );
    _subs
      ..add(room.dataStream.listen(_router.handle))
      ..add(room.roomMetadataStream.listen(applyMetadata));
    if (wireSyncHooks) {
      room.onLightSync = sync;
      room.onFullSync = fullSync;
    }
    room.connectionState.addListener(_onConn);
  }

  /// The room this state follows.
  final UTDRoom room;

  /// The handler to tell (read each time: the app may replace it).
  final UTDStreamEventHandler? Function() handler;

  /// Reads the current seat snapshot over REST (a reconnect, or [sync]).
  final Future<UTDSeatGrid> Function() fetchSeats;

  late final UTDDataRouter _router;
  final List<StreamSubscription<dynamic>> _subs = [];
  final UTDSeatRevisionGuard _revisions = UTDSeatRevisionGuard();

  /// Test seam: the revision guard.
  @visibleForTesting
  UTDSeatRevisionGuard get debugRevisions => _revisions;

  final bool _seedOnConnect;
  bool _seeded = false;
  bool _disposed = false;

  /// True while a host/admin mute (`_force_mute`) holds on the local user. Such a seat is granted WITHOUT publish rights on purpose, so
  /// a missing publish permission is then expected, not a failure.
  bool get forceMuted => _forceMuted;
  bool _forceMuted = false;

  /// Monotonic guard: bumped on every seat apply so an awaited REST fetch that resolves after a fresher realtime push cannot overwrite it.
  int get seatGen => _seatGen;
  int _seatGen = 0;

  /// Starts the revision guard again: a different room has its own counter, so the last room's number must not reject its snapshots.
  void resetRevisions() => _revisions.reset();

  /// Invalidates every read still in flight, as a fresher push would (the room changed under them).
  void invalidatePending() => _seatGen++;

  /// The live seat grid (seats, mode, pending requests).
  final ValueNotifier<UTDSeatGrid> seats = ValueNotifier(const UTDSeatGrid.empty());

  /// Whether in-room chat is currently locked by a host.
  final ValueNotifier<bool> chatLocked = ValueNotifier(false);

  /// Overlay of identity to role from `_role_change` broadcasts.
  final ValueNotifier<Map<String, String>> roles = ValueNotifier(const {});

  UTDConnectionState? _prevConn;

  void _onConn() {
    final now = room.connectionState.value;
    // Back from a drop: the room may have been closed and opened again meanwhile, so the first snapshot is a fresh one.
    if (now == UTDConnectionState.connected && _prevConn != null && _prevConn != UTDConnectionState.connected && _seeded) {
      _revisions.noteReconnect();
    }
    _prevConn = now;
    if (!_seeded && now == UTDConnectionState.connected) {
      _seeded = true;
      if (_seedOnConnect) unawaited(_seed());
    }
  }

  Future<void> _seed() async {
    applyMetadata(room.room?.metadata);
    await sync();
  }

  void _onUnhandled(Map<String, dynamic> d) {
    if (d['type'] == '_force_mute') {
      final me = room.localParticipant?.identity;
      final target = d['identity'];
      if (target == null || me == null || target == me) _forceMuted = d['muted'] == true;
    }
    handler()?.onData?.call(d);
  }

  /// The single seat-state writer. EVERY mutation of [seats] goes through here so the apply-generation guard ([seatGen]) can never be
  /// forgotten: a concurrent in-flight REST [sync] is invalidated by the bump and will not clobber this fresher value. An older
  /// snapshot than the one shown is dropped (see [UTDSeatRevisionGuard]); a new room, or the first one after a reconnect, is not.
  /// A full grid push (`_seat_update`, the `_seats` metadata, REST) is authoritative for the pending requests too.
  void applyGrid(UTDSeatGrid g) {
    if (_disposed) return;
    if (!_revisions.accept(rev: g.rev, roomEpoch: g.roomEpoch)) return;
    _seatGen++;
    seats.value = g;
    handler()?.onSeatUpdate?.call(g);
  }

  void _applyModeChange(int? seatCount, String? modeId) {
    final cur = seats.value;
    final next = UTDSeatGrid(
      seatCount: seatCount ?? cur.seatCount,
      seatMode: cur.seatMode,
      modeId: modeId ?? cur.modeId,
      seats: cur.seats,
      requests: cur.requests,
      rev: cur.rev,
      roomEpoch: cur.roomEpoch,
    );
    // The seats list takes the new length at once; the `_seat_update` that follows carries the seats themselves.
    applyGrid(seatCount != null && seatCount > 0 ? next.withSeatCount(seatCount) : next);
  }

  void _onRoleChange(UTDRoleChange c) {
    if (_disposed || c.identity.isEmpty) return;
    roles.value = {...roles.value, c.identity: c.role};
    handler()?.onRoleChanged?.call(c);
  }

  void _setChatLocked(bool locked) {
    if (_disposed) return;
    if (chatLocked.value != locked) chatLocked.value = locked;
    handler()?.onChatLockChanged?.call(locked);
  }

  /// Reads a room metadata string: the `_seats` grid, `chat_locked` and `_chat_bans`.
  void applyMetadata(String? metadata) {
    if (metadata == null || metadata.isEmpty) return;
    Map<String, dynamic> meta;
    try {
      meta = jsonDecode(metadata) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final seatsJson = meta['_seats'];
    if (seatsJson is Map) {
      applyGrid(UTDSeatGrid.fromJson(seatsJson.cast<String, dynamic>()));
    }
    if (meta.containsKey('chat_locked')) {
      _setChatLocked(meta['chat_locked'] == true);
    }
    if (meta.containsKey('_chat_bans')) handler()?.onChatBansChanged?.call(meta['_chat_bans']);
  }

  /// Applies the `state` the engine answers a seat mutation with. The actor's own screen updates one broadcast earlier. Skipped when
  /// anything newer landed meanwhile (the apply generation moved past [gen]).
  void applyMutationState(Map<String, dynamic>? res, int gen) {
    final state = res?['state'];
    if (state is Map && gen == _seatGen) applyGrid(UTDSeatGrid.fromJson(state.cast<String, dynamic>()));
  }

  /// Reads the seats over REST and applies them, unless a fresher push landed meanwhile. Never throws: a failed read is reported to the
  /// handler.
  Future<void> sync() async {
    final gen = _seatGen;
    try {
      final grid = await fetchSeats();
      if (gen != _seatGen) return; // a fresher realtime push superseded us
      applyGrid(grid);
    } on UTDStreamException catch (e) {
      handler()?.onError?.call(e);
    }
  }

  /// The metadata of the room as it is now, then the REST read (the longer outage of the recovery table).
  Future<void> fullSync() async {
    applyMetadata(room.room?.metadata);
    await sync();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    room.connectionState.removeListener(_onConn);
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    seats.dispose();
    chatLocked.dispose();
    roles.dispose();
  }
}
