import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/server_owned_attributes.dart' show utdIntegrationError;
import 'pk_api.dart';
import 'pk_battle_model.dart';

/// Random-match lifecycle for the "random PK" flow. Bind a matching dialog to [UTDPkController.matchState]: show it on [matching], dismiss on any other state (`matched` continues into the
/// normal battle flow via [UTDPkController.battle]).
enum UTDPkMatchState {
  /// Not in the queue.
  idle,

  /// Waiting in the engine's match queue.
  matching,

  /// Paired: the battle is ACTIVE and [UTDPkController.battle] carries it.
  matched,

  /// The queue TTL elapsed with no pairing (the engine pushed `_pk_match_timeout`).
  timeout,

  /// The host cancelled via [UTDPkController.cancelRandomMatch].
  cancelled,
}

/// The outbound cross-room publish of a battle: this host's camera and microphone republished into the OPPONENT's room, so both audiences see both hosts. The control layer asks it to start
/// and stop; how it publishes is its own business (the next stage of the SDK gives the real one, the tests give a fake).
abstract class UTDPkCrossPublisher {
  /// Whether a cross-room publish is live.
  bool get isActive;

  /// WHICH battle the live publish belongs to, or null.
  String? get battleId;

  /// Opens the second room with [cross] and publishes into it for [battleId].
  Future<void> start(UTDPkCrossRoom cross, String battleId);

  /// Closes the second room. The home camera and microphone are never stopped by this.
  Future<void> stop();
}

/// Drives the **PK battle** feature on a live stream session: the connection side only (the screens stay with the kit, and the points come from YOUR server to the engine).
///
/// The engine owns the battle lifecycle and the score; this controller
///  - sends invite/accept/reject/cancel/end through [UTDPkApi],
///  - mirrors the live battle state from the `_pk_*` messages of the room into [battle] / [incomingInvite] (what a screen binds to), and
///  - asks the [UTDPkCrossPublisher] to publish this host's camera and microphone into the opponent's room while the battle is active.
///
/// `_pk_*` messages are reserved frames: the room hands this controller only those the SERVER sent. **The public constructor must be given `session.room.dataStream`** (the stream the room filtered): a stream
/// that carries what a participant published would let a participant start or end a battle. `UTDLiveStreamSession.battles` does it for you.
class UTDPkController {
  UTDPkController({
    required UTDPkApi api,
    required String roomName,
    required Stream<Map<String, dynamic>> data,
    required bool Function() isLocalHost,
    required String? Function() localIdentity,
    UTDPkCrossPublisher? crossPublisher,
  })  : _api = api,
        _roomName = roomName,
        _data = data,
        _isLocalHost = isLocalHost,
        _localIdentity = localIdentity,
        _cross = crossPublisher;

  UTDPkApi _api;
  final String _roomName;
  final Stream<Map<String, dynamic>> _data;
  final bool Function() _isLocalHost;
  final String? Function() _localIdentity;
  final UTDPkCrossPublisher? _cross;

  /// Rebind to a freshly built API client (the host app built its clients again). The controller is kept so that a live battle survives, but it must not keep calling through a stale client.
  // ignore: use_setters_to_change_properties
  void updateApi(UTDPkApi api) {
    _api = api;
  }

  /// The current battle touching this room (any status), or null. Rebuilt from every `_pk_update` / `_pk_score` message and REST call. Terminal states are published too so that a screen can
  /// show the result.
  final ValueNotifier<UTDPkBattle?> battle = ValueNotifier<UTDPkBattle?>(null);

  /// A pending invite addressed to THIS host (status `inviting`), or null. [acceptInvite] / [rejectInvite] answer it.
  final ValueNotifier<UTDPkBattle?> incomingInvite = ValueNotifier<UTDPkBattle?>(null);

  /// Random-match state, see [UTDPkMatchState].
  final ValueNotifier<UTDPkMatchState> matchState = ValueNotifier<UTDPkMatchState>(UTDPkMatchState.idle);

  StreamSubscription<Map<String, dynamic>>? _dataSub;

  /// Re-entrancy guard: the start of the cross-room publish is async and can be triggered from several signals (the accept answer, `_pk_accepted`, `_pk_update` active, the read on join): only
  /// the first wins until it completes.
  bool _startingDual = false;

  bool _disposed = false;

  String get _localId => _localIdentity() ?? '';

  /// The ENGINE room name of the home room: what every `/api/v1/pk` call must send. The session knows the raw name it joined with; the media server's own name carries a prefix that the
  /// engine's PK routes do not know.
  String? get _homeRoomName => _roomName.isEmpty ? null : _roomName;

  /// Whether a cross-room publish is currently live.
  bool get isDualPublishing => _cross?.isActive ?? false;

  /// Refuse a host-only PK action before it reaches the network.
  ///
  /// `POST /pk`, `POST /pk/match` and `DELETE /pk/match` are gated on the engine to the room's verified owner: anyone else gets a 403. Calling them from a viewer's device is an app bug, and it
  /// used to be an invisible one: production logged 3,488 such rejections before anyone looked. Refusing here costs the viewer nothing (the call could never have succeeded) and turns a silent
  /// 403 storm into one line the integrator can read, in a release build too.
  bool _hostOnly(String action) {
    if (_isLocalHost()) return true;
    utdIntegrationError(
      'UTDPkController.$action() is host-only and this device is not the room '
      'host, so the request was NOT sent (the engine answers 403 to anyone '
      'else). Gate your PK controls on whether this session is the host (isLocalHost).',
    );
    return false;
  }

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  /// Begin mirroring `_pk_*` messages into [battle] / [incomingInvite]. Idempotent. Call once the room is connected.
  void start() {
    if (_disposed) return;
    _dataSub?.cancel();
    _dataSub = _data.listen(_onData);
  }

  /// Read the live battle of this room on join, so that a late-joining audience renders an in-progress battle and a host who comes back mid-battle resumes its publish. Best effort: no battle
  /// or a transient error changes nothing.
  Future<void> refreshFromRoomState() async {
    if (_disposed) return;
    final room = _homeRoomName;
    if (room == null) return;
    try {
      final res = await _api.roomState(roomName: room);
      // the room may have been left while the request was in flight
      if (_disposed) return;
      final raw = res['battle'];
      if (raw is Map<String, dynamic>) {
        final b = UTDPkBattle.fromJson(raw);
        battle.value = b;
        if (b.status == UTDPkStatus.active) {
          await _maybeStartDualPublish(b, cross: _crossOf(raw));
        }
      }
    } catch (e) {
      _log(() => '[UTDPkController] refreshFromRoomState failed (non-fatal): $e');
    }
  }

  /// Stop mirroring and tear down any cross-room publish. The home camera is never stopped by this.
  Future<void> stop() async {
    _dataSub?.cancel();
    _dataSub = null;
    if (!_disposed) {
      incomingInvite.value = null;
      battle.value = null;
      matchState.value = UTDPkMatchState.idle;
    }
    await _stopDualPublish();
  }

  /// Release everything. The object must not be used afterwards.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _dataSub?.cancel();
    _dataSub = null;
    unawaited(_stopDualPublish());
    battle.dispose();
    incomingInvite.dispose();
    matchState.dispose();
  }

  // ---------------------------------------------------------------------------
  // Host actions
  // ---------------------------------------------------------------------------

  /// Invite [targetRoomName]'s host to battle. The caller must be this room's host (the engine refuses anyone else). Returns the created battle (status `inviting`), or null when the room is
  /// not ready or this device is not the host. Throws on a REST error so that a screen can show the 403/404/409/422.
  Future<UTDPkBattle?> invite(
    String targetRoomName, {
    int? durationSeconds,
    Map<String, dynamic>? metadata,
  }) async {
    final room = _homeRoomName;
    if (room == null) return null;
    if (!_hostOnly('invite')) return null;
    final res = await _api.invite(
      roomName: room,
      targetRoomName: targetRoomName,
      durationSeconds: durationSeconds,
      metadata: metadata,
    );
    final b = UTDPkBattle.fromJson(res);
    if (_disposed) return b; // left the room mid-request
    battle.value = b;
    return b;
  }

  /// Accept the pending [incomingInvite]. The engine activates the battle and returns THIS host's cross-room token; the publish starts at once.
  Future<UTDPkBattle?> acceptInvite() async {
    final inv = incomingInvite.value;
    if (inv == null) return null;
    final res = await _api.accept(battleId: inv.battleId);
    if (_disposed) return null; // left the room mid-request
    incomingInvite.value = null;
    final b = UTDPkBattle.fromJson(res);
    battle.value = b;
    await _maybeStartDualPublish(b, cross: _crossOf(res));
    return b;
  }

  /// Enter the app-wide random-match queue. Resolves to a battle (already ACTIVE) when a waiting host was paired at once, or to null when queued ([matchState] goes
  /// [UTDPkMatchState.matching]; a `_pk_matched` push, `_pk_match_timeout` or [cancelRandomMatch] follows). Throws on a REST error; the state goes back to idle.
  ///
  /// [durationSeconds] is the APP's product decision (the engine only clamps it to sanity bounds). On pairing, the FIRST queued host's duration wins.
  Future<UTDPkBattle?> requestRandomMatch({int? durationSeconds}) async {
    final room = _homeRoomName;
    if (room == null) return null;
    if (!_hostOnly('requestRandomMatch')) return null;
    matchState.value = UTDPkMatchState.matching;
    Map<String, dynamic> res;
    try {
      res = await _api.requestMatch(
        roomName: room,
        durationSeconds: durationSeconds,
      );
    } catch (e) {
      if (!_disposed) matchState.value = UTDPkMatchState.idle;
      rethrow;
    }
    if (_disposed) return null;

    if (res['status'] == 'waiting') return null; // queued: pushes drive the rest

    // Paired at once: the answer is a full ACTIVE battle plus our cross-room token.
    matchState.value = UTDPkMatchState.matched;
    final b = UTDPkBattle.fromJson(res);
    battle.value = b;
    await _maybeStartDualPublish(b, cross: _crossOf(res));
    return b;
  }

  /// Leave the random-match queue. Safe whether or not still queued: if a pairing already won the race the engine says `not_queued` and the `_pk_matched` push proceeds into the battle.
  Future<void> cancelRandomMatch() async {
    final room = _homeRoomName;
    if (room == null) return;
    if (!_hostOnly('cancelRandomMatch')) return;
    try {
      final res = await _api.cancelMatch(roomName: room);
      if (_disposed) return;
      if (res['status'] == 'cancelled') {
        matchState.value = UTDPkMatchState.cancelled;
      }
      // not_queued: never queued (leave the state), or a concurrent match won: `_pk_matched` sets [matched].
    } catch (e) {
      // Not diagnostics: a cancel that fails leaves this host QUEUED, so the next opponent to look for a match pairs with a room whose host already walked away. The integrator has to see it.
      utdIntegrationError('UTDPkController.cancelRandomMatch() failed: $e — this room may still be queued for a random match.');
    }
  }

  /// Decline the pending [incomingInvite].
  Future<void> rejectInvite() async {
    final inv = incomingInvite.value;
    if (inv == null) return;
    incomingInvite.value = null;
    try {
      await _api.reject(battleId: inv.battleId);
    } catch (e) {
      // Not diagnostics: a failure leaves the battle or the invitation standing while the app believes it is over.
      utdIntegrationError('UTDPkController.rejectInvite() failed: $e — the engine may still hold it.');
    }
  }

  /// Withdraw an invite this host sent that is still pending.
  Future<void> cancelInvite() async {
    final b = battle.value;
    if (b == null || b.status != UTDPkStatus.inviting) return;
    try {
      await _api.cancel(battleId: b.battleId);
    } catch (e) {
      // Not diagnostics: a failure leaves the battle or the invitation standing while the app believes it is over.
      utdIntegrationError('UTDPkController.cancelInvite() failed: $e — the engine may still hold it.');
    }
  }

  /// End the active battle early (either participating host may). The engine computes the winner and broadcasts the terminal update.
  Future<void> endBattle() async {
    final b = battle.value;
    if (b == null || b.status != UTDPkStatus.active) return;
    try {
      await _api.end(battleId: b.battleId);
    } catch (e) {
      // Not diagnostics: a failure leaves the battle or the invitation standing while the app believes it is over.
      utdIntegrationError('UTDPkController.endBattle() failed: $e — the engine may still hold it.');
    }
  }

  // ---------------------------------------------------------------------------
  // Messages of the room -> state
  // ---------------------------------------------------------------------------

  UTDPkCrossRoom? _crossOf(Map<String, dynamic> m) {
    final c = UTDPkCrossRoom.fromJson(m);
    return c.isValid ? c : null;
  }

  void _onData(Map<String, dynamic> data) {
    if (_disposed) return;
    final type = data['type'];
    if (type is! String || !type.startsWith('_pk_')) return;

    final raw = data['battle'];
    final b = raw is Map<String, dynamic> ? UTDPkBattle.fromJson(raw) : null;

    switch (type) {
      case '_pk_invitation':
        // Sent to the invited host only; guarded by side regardless.
        if (b != null && b.sideOf(_localId) == 'b') {
          incomingInvite.value = b;
        }
        break;

      case '_pk_accepted':
        // To the inviter (host A). Carries A's cross-room token.
        if (b != null) {
          incomingInvite.value = null;
          battle.value = b;
          unawaited(_maybeStartDualPublish(b, cross: _crossOf(data)));
        }
        break;

      case '_pk_matched':
        // To the host who was WAITING in the random-match queue: carries their cross-room token. The battle is already ACTIVE.
        if (b != null) {
          matchState.value = UTDPkMatchState.matched;
          battle.value = b;
          unawaited(_maybeStartDualPublish(b, cross: _crossOf(data)));
        }
        break;

      case '_pk_match_timeout':
        // The queue TTL elapsed with no pairing: close the matching dialog.
        if (matchState.value == UTDPkMatchState.matching) {
          matchState.value = UTDPkMatchState.timeout;
        }
        break;

      case '_pk_rejected':
      case '_pk_cancelled':
        // Clear the invitation shown only when this message is about IT: a late cancel of an old invitation must not wipe a newer one, and a message with no battle says nothing.
        if (b != null && incomingInvite.value?.battleId == b.battleId) incomingInvite.value = null;
        if (b != null && !_isStaleBattle(b)) battle.value = b;
        _teardownIfTerminal(b);
        break;

      case '_pk_update':
      case '_pk_score':
        if (b != null) {
          if (_isStaleBattle(b)) {
            _teardownIfTerminal(b);
            break;
          }
          battle.value = b;
          if (b.status == UTDPkStatus.active) {
            unawaited(_maybeStartDualPublish(b, cross: _crossOf(data) ?? (raw is Map<String, dynamic> ? _crossOf(raw) : null)));
          } else {
            _teardownIfTerminal(b);
          }
        }
        break;
    }
  }

  /// Tear down the cross-room publish ONLY when [b] is the battle it belongs to and that battle has actually finished.
  ///
  /// Two things deliberately do not tear down: a payload with no `battle` (it says nothing about which battle ended: a malformed or unrelated message must not kill a live link), and a terminal
  /// battle whose id is not the one being published (an older battle finishing its own lifecycle, not this one).
  void _teardownIfTerminal(UTDPkBattle? b) {
    if (b == null || !b.status.isTerminal) return;
    final live = _cross?.battleId;
    if (live != null && b.battleId != live) return;
    unawaited(_stopDualPublish());
  }

  /// Accept battle state only from the battle in play: a `_pk_cancelled` of a stale battle must not overwrite the live one in the state a screen reads.
  bool _isStaleBattle(UTDPkBattle b) {
    final live = _cross?.battleId ?? battle.value?.battleId;
    if (live == null || b.battleId == live) return false;
    // A terminal message for a different battle is stale; a non-terminal one is a NEW battle taking over, which must be allowed through.
    return b.status.isTerminal;
  }

  // ---------------------------------------------------------------------------
  // Cross-room publish
  // ---------------------------------------------------------------------------

  /// Ensure this host publishes into the opponent's room for [b]. No-op for an audience, when already publishing, when [b] is not active, or when there is no publisher. When [cross] is null (the
  /// host missed the push, or came back mid-battle) the token is fetched from the engine.
  Future<void> _maybeStartDualPublish(
    UTDPkBattle b, {
    UTDPkCrossRoom? cross,
  }) async {
    final publisher = _cross;
    if (_disposed || publisher == null) return;
    if (b.status != UTDPkStatus.active) return;
    if (!b.isHost(_localId)) return;
    if (publisher.isActive || _startingDual) return;

    _startingDual = true;
    try {
      cross ??= await _fetchCrossToken(b.battleId);
      if (cross == null || !cross.isValid) {
        _log(() => '[UTDPkController] no valid cross-room token: the publish is skipped');
        return;
      }
      // a late signal can arrive after teardown: check again under the guard
      if (_disposed || publisher.isActive) return;
      await publisher.start(cross, b.battleId);
    } catch (e) {
      _log(() => '[UTDPkController] the cross-room publish did not start: $e');
    } finally {
      _startingDual = false;
    }
  }

  Future<UTDPkCrossRoom?> _fetchCrossToken(String battleId) async {
    try {
      final res = await _api.crossRoomToken(battleId: battleId);
      return _crossOf(res);
    } catch (e) {
      _log(() => '[UTDPkController] crossRoomToken fetch failed: $e');
      return null;
    }
  }

  Future<void> _stopDualPublish() async {
    final publisher = _cross;
    if (publisher == null || !publisher.isActive) return;
    try {
      await publisher.stop();
    } catch (e) {
      _log(() => '[UTDPkController] the cross-room publish did not stop cleanly: $e');
    }
  }

  void _log(String Function() message) {
    if (kDebugMode) debugPrint(message());
  }
}
