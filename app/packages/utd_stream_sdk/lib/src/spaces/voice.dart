import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'client.dart';
import 'room_name.dart';
import 'url_policy.dart';
import 'wire.dart';
import 'world.dart';

/// The media side of the city voice, as the kit needs it. The kit is plain Dart and does not carry a WebRTC stack: an adapter over the
/// media client (`utd_media_client`) implements these two classes. [CityVoice] holds every RULE of the protocol, so an
/// adapter cannot get the order of the steps wrong; [checkCityVoiceDriver] checks what an adapter must carry.
abstract class CityVoiceDriver {
  /// Connects to a room of the media server with the token of the plan. [autoSubscribe] is ALWAYS false when [CityVoice] calls (the
  /// connection listens to nobody until [CityVoiceRoom.setSubscriptions] says whom): it is a parameter so that an adapter cannot forget it
  /// and the conformance check can see it. [CityVoice] says true ONLY for a building's open room.
  Future<CityVoiceRoom> connect({required String url, required String token, required String name, required bool autoSubscribe});
}

abstract class CityVoiceRoom {
  String get name;

  /// Fires ONCE when the media connection is lost or ended by the other side (network, an expired token, the server). It does not fire for
  /// the room's own [disconnect]. [CityVoice] then forgets the room AND the microphone state, and joins again with the latest plan.
  Stream<void> get closed;

  /// A newer token of the plan for this room (the tokens last about 180 s): the adapter keeps it for its own reconnects.
  Future<void> updateToken(String token);

  /// Listen to exactly these public ids in this room (subscribe to the ones not yet taken, unsubscribe from the ones that are not here).
  Future<void> setSubscriptions(Set<String> publicIds);

  /// Playback volume of one speaker, 0 to 1 (`Helper.setVolume` of the audio track in a Flutter adapter).
  Future<void> setVolume(String publicId, double volume);

  /// The subscription permission of the local microphone track: who may listen to it. `[]` is NOBODY (not everybody): with
  /// `setTrackSubscriptionPermissions(allParticipantsAllowed: false, trackPermissions: [...])` an empty list denies every participant.
  /// It must hold for the track that is published LATER too.
  Future<void> setTrackAllowFrom(List<String> publicIds);

  /// The subscription permission of the local microphone track: EVERYBODY in the room may listen (`allParticipantsAllowed: true`). Used ONLY for a
  /// building's `open` room, and only by [CityVoice] after it has checked the rules for it (see there).
  Future<void> setTrackOpenToAll();

  Future<void> publishMicrophone();
  Future<void> unpublishMicrophone();
  Future<void> disconnect();
}

/// An optional part of a [CityVoiceRoom]: the public ids of the people who are SPEAKING in the room now (the media server's active speakers). A room that
/// implements it feeds [CityVoice.speaking], which is what an avatar's speaking mark is drawn from (never from the `anim` of the protocol).
abstract class CityVoiceSpeakerSource {
  Stream<Set<String>> get activeSpeakers;
}

/// An optional part of a [CityVoiceRoom]: the media connection went through a FULL restart. The room is a new participant on the server with no subscription
/// permission (open to everybody) until the permission is sent again: [mediaRestarting] fires when it begins (the microphone track is gone), [mediaRestarted]
/// when the connection is back. [CityVoice] then applies its last plan again: the permission first, then a NEW publish.
abstract class CityVoiceRestartSource {
  Stream<void> get mediaRestarting;
  Stream<void> get mediaRestarted;
}

/// The volume of a speaker at [metres]: 1 up to 2 m, falling to 0 at 20 m (the hearing range of the city), linearly.
double cityVoiceVolume(double metres) {
  if (metres <= 2) return 1;
  if (metres >= 20) return 0;
  return (20 - metres) / 18;
}

/// Why a plan was not acted on (for logs and tests).
enum CityPlanVerdict {
  /// Applied.
  applied,

  /// No `url`, no room, the first room is not primary, or no `token` for it: "not a plan to act on". Nothing is connected and the
  /// microphone is NOT opened (and is closed if it was).
  notActionable,

  /// The CLOSED plan (no room, no url): every room was left and the microphone closed; nothing is connected until a plan with a token comes.
  closed,

  /// Superseded by a newer plan while it waited.
  superseded,

  /// The voice was stopped (the city session ended): nothing was done.
  stopped,
}

/// What happened to the voice that the app may want to show or log.
sealed class CityVoiceEvent {
  const CityVoiceEvent();
}

/// A voice room was lost (the media connection dropped); the microphone state was forgotten and the room is joined again with the latest plan.
class CityVoiceRoomLost extends CityVoiceEvent {
  const CityVoiceRoomLost(this.room);
  final String room;
}

/// The microphone could not be unpublished when the rules said so: the room was LEFT instead (fail-closed).
class CityVoiceClosedForSafety extends CityVoiceEvent {
  const CityVoiceClosedForSafety(this.room, this.cause);
  final String room;
  final Object cause;
}

/// The city says there is no voice for this user now (a closed plan: no rooms): every room was left and the microphone closed. The app can show "voice is not available".
class CityVoiceUnavailable extends CityVoiceEvent {
  const CityVoiceUnavailable(this.plan);

  /// The closed plan that came with it (null when only EVENT 9 came), or the plan whose address the voice refused (see [CityUrlPolicy]; a [CityVoicePlanFailed] comes with it).
  final WireVoicePlan? plan;

  @override
  String toString() => 'CityVoiceUnavailable($plan)';
}

/// A plan could not be applied.
class CityVoicePlanFailed extends CityVoiceEvent {
  const CityVoicePlanFailed(this.plan, this.cause);
  final WireVoicePlan plan;
  final Object cause;

  /// The plan holds the tokens of the rooms: [WireVoicePlan.toString] leaves them out, and so does this. Do not log the voice events by other means (a serializer of your own would write the tokens).
  @override
  String toString() => 'CityVoicePlanFailed($plan, $cause)';
}

/// The city voice of one user: the rules of `PROTOCOL.md` over a [CityVoiceDriver].
///
/// * A plan without a token or without a url, or whose first room is not `primary`, is not acted on, and the microphone is never opened
///   for it; if the microphone was published, it is CLOSED (the permission it should have is unknown).
/// * The first room is primary: connect, listen and (if the app wants to talk and the room says `publish`) publish. The others are
///   LISTEN-ONLY: the microphone is never published there.
/// * Every room is connected with auto-subscribe off and takes exactly the ids of its plan. **The one exception is a building's `open` room** (everybody
///   in it hears everybody): it is honoured only when the plan is that room ALONE, named `~c~{city}~b~{building}`, with no `subscribe` and no `allow_from`
///   (the decoder already refuses any other plan) AND the city says the user is IN that building ([setZone], from `ZONE`/`ENTER_OK`). Otherwise the
///   plan is held and not acted on (nothing is connected, a published microphone is closed) until the zone matches. Leaving the building closes it at once.
///   A building's room can also come in a plan WITHOUT `open`, with `subscribe` and `allow_from` (a player who has somebody blocked in that room, bit5 of HELLO): it is
///   acted on under the same rules (the only room of the plan, primary, with a token, the place the city said) with auto-subscribe off and the lists of the plan. When the
///   plan for the SAME room changes between `open` and a list, the room is left and joined again with the right auto-subscribe, and only then the permission is set.
/// * **`allow_from` is applied BEFORE the microphone is published, and again at once on every plan.** `[]` means nobody may listen. If it
///   cannot be applied, the microphone is not published (and is unpublished if it was); if it cannot be unpublished, the room is left.
/// * While the city connection is being re-established ([CityReconnecting]) no plan arrives and `allow_from` cannot be updated: the
///   microphone is CLOSED until the first plan with a token of the new connection.
/// * A room that drops is forgotten with its microphone state and joined again with the latest plan.
/// * Plans are applied one at a time; a plan that waits behind another is replaced by the newest.
/// * When the city session ends the voice rooms are left.
class CityVoice {
  CityVoice(this.driver, {this.urlPolicy = const CityUrlPolicy()});

  final CityVoiceDriver driver;

  /// Which media server addresses a plan may name (the `url` of VOICE_PLAN): `wss` or `https`, under the domain of the address your server gave at the join (when attached to a client) or one
  /// of [CityUrlPolicy.allowedHosts] (`*.udt-stream.com` by default). A plan with another address is not acted on: nothing connects, the voice closes, [CityVoiceUnavailable] and [CityVoicePlanFailed] tell the app. Give the same policy to the client.
  final CityUrlPolicy urlPolicy;

  /// The client this voice follows (the domain of its join address is the base of the policy, and the city it is in is the city of the rooms).
  UTDCityClient? _client;

  /// The city the user is in, from the client (null when not attached: the name of the city in a room name is then not compared).
  String? _city;

  final Map<String, CityVoiceRoom> _rooms = {};
  final Map<String, StreamSubscription<void>> _closedSubs = {};
  final Map<String, Set<String>> _subs = {};
  final Map<String, String> _tokens = {};
  final Map<String, double> _volumes = {};
  final _events = StreamController<CityVoiceEvent>.broadcast();
  final _speaking = StreamController<Set<String>>.broadcast();
  final Map<String, Set<String>> _speakingByRoom = {};
  final Map<String, StreamSubscription<Set<String>>> _speakerSubs = {};

  /// Who is speaking now, in every room this user is in (the union of the active speakers of the rooms): feed it to the avatars (`CityWorldComponent.speaking`).
  /// It is empty when the voice is off.
  Stream<Set<String>> get speaking => _speaking.stream;

  /// The last value of [speaking].
  /// Only the speakers inside the range: in a room with a subscribe list those on the list, in a building's open room everybody in it (a speaker the user is
  /// not subscribed to is not heard, so no mark is drawn for him).
  Set<String> get speakingNow => {
        for (final e in _speakingByRoom.entries)
          for (final id in e.value)
            if ((_primaryOpen && e.key == _primary) || (_subs[e.key]?.contains(id) ?? false)) id,
      };

  Set<String> _lastSpeaking = const {};

  void _publishSpeaking() {
    final now = speakingNow;
    if (_speaking.isClosed || (now.length == _lastSpeaking.length && now.containsAll(_lastSpeaking))) return; // only changes are told
    _lastSpeaking = now;
    _speaking.add(now);
  }

  void _watchSpeakers(String name, CityVoiceRoom room) {
    if (room is! CityVoiceSpeakerSource) return;
    _speakerSubs[name]?.cancel();
    _speakerSubs[name] = (room as CityVoiceSpeakerSource).activeSpeakers.listen((ids) {
      _speakingByRoom[name] = Set<String>.of(ids);
      _publishSpeaking();
    });
  }

  final Map<String, List<StreamSubscription<void>>> _restartSubs = {};

  void _watchRestarts(String name, CityVoiceRoom room) {
    if (room is! CityVoiceRestartSource) return;
    final src = room as CityVoiceRestartSource;
    for (final sub in _restartSubs.remove(name) ?? const <StreamSubscription<void>>[]) {
      unawaited(sub.cancel());
    }
    _restartSubs[name] = [
      src.mediaRestarting.listen((_) {
        // the track is gone with the restart: nothing is published, no permission is in place, no subscription is left
        unawaited(_enqueue(() async {
          if (!identical(_rooms[name], room)) return;
          _subs[name] = {};
          if (name == _primary) {
            _publishing = false;
            _allowApplied = false;
            _appliedAllow = null;
          }
        }));
      }),
      src.mediaRestarted.listen((_) {
        unawaited(_enqueue(() async {
          final plan = _lastPlan;
          if (!identical(_rooms[name], room) || plan == null || _stopped) return;
          try {
            await _apply(plan); // the permission first, then (and only then) a new publish
          } catch (e) {
            _emit(CityVoicePlanFailed(plan, e));
          }
        }));
      }),
    ];
  }

  void _forgetSpeakers(String name) {
    for (final sub in _restartSubs.remove(name) ?? const <StreamSubscription<void>>[]) {
      unawaited(sub.cancel());
    }
    unawaited(_speakerSubs.remove(name)?.cancel());
    if (_speakingByRoom.remove(name) != null) _publishSpeaking();
  }
  String? _primary;
  bool _micWanted = false;
  bool _publishing = false;
  bool _allowApplied = false;
  bool _primaryMayPublish = false;
  bool _stopped = false;
  WireVoicePlan? _lastPlan;

  /// The building the city says the user is in (null: on the street).
  String? _zone;

  /// The room the city says the user is in inside that building (`''` when the building has none).
  String _zoneRoom = '';
  int _instance = 1;
  bool _instanceKnown = false;

  /// An `open` plan that arrived before the zone said the user is in that building: applied when it does.
  WireVoicePlan? _heldBuilding;
  bool _primaryOpen = false;

  /// The primary room is a building's room (open or with a list): it is for that place only.
  bool _primaryBuilding = false;

  /// How each room was joined: with auto-subscribe on (an `open` plan) or off (a list). A change of mode for the same room is a leave and a join, not an update.
  final Map<String, bool> _autoSub = {};

  Future<void> _chain = Future.value();
  WireVoicePlan? _waiting;

  /// Bumped (at once, not in the queue) every time the user enters or leaves a building and when the voice stops: a plan that is being applied across
  /// awaits sees it change and stops before it connects, sets a permission or opens the microphone in a place the user has already left.
  int _gen = 0;

  /// The `allow_from` that is in place on the track now (null: none, or unknown). A plan that REMOVES somebody from it while the microphone is published
  /// first unpublishes the track, so that the new permission is in place before the track exists again (a muted track that is unmuted starts to send at once).
  Set<String>? _appliedAllow;
  StreamSubscription<WireVoicePlan>? _planSub;
  StreamSubscription<CityEvent>? _eventSub;
  Timer? _volumeTimer;

  /// Room losses, safety closes and plan failures.
  Stream<CityVoiceEvent> get events => _events.stream;

  /// The rooms connected now (names).
  Set<String> get connectedRooms => _rooms.keys.toSet();

  /// The room the microphone is published in, or null.
  String? get publishingIn => _publishing ? _primary : null;

  /// The building the user is in now (from the city), null in the street.
  String? get zone => _zone;

  /// The room the city says the user is in inside that building (`''` when the building has none).
  String get zoneRoom => _zoneRoom;

  bool get micWanted => _micWanted;

  void _emit(CityVoiceEvent e) {
    if (!_events.isClosed) _events.add(e);
  }

  /// Follows a client: its plans, its reconnects and its end, and the volumes by distance (every 200 ms).
  void attach(UTDCityClient client) {
    _client = client;
    _city = client.cityId;
    _planSub = client.voicePlans.listen((p) => unawaited(onPlan(p).then<void>((_) {}, onError: (Object e) => _emit(CityVoicePlanFailed(p, e)))));
    _eventSub = client.events.listen((e) {
      if (e is CityEnded) unawaited(stop());
      if (e is CityZoneChanged) unawaited(setZone(e.building, room: e.room));
      if (e is CityInstanceChanged) unawaited(setInstance(e.instance));
      if (e is CityTravelling) {
        _city = e.city; // at once: the rooms of the old city are left, and a plan of the new one must name the new one
        unawaited(leaveAll());
      }
      if (e is CityVoiceUnavailableNotice) unawaited(closeForUnavailable());
      // the connection to the shard is down: no plan can arrive, so allow_from cannot be updated: close the microphone until the new one
      if (e is CityReconnecting) unawaited(_enqueue(() => _closeMicrophone()));
      if (e is CityConnected) {
        _city = client.cityId;
        unawaited(_enqueue(() async => _stopped = false));
      }
    });
    _volumeTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      updateVolumes(client.x, client.y, client.world.sample());
    });
  }

  /// Whether a room name is EXACTLY the place the city said the user is in: a building room (or a room of it) of the building he is in, the room he is in (no room for a building without
  /// rooms), and the instance he is in (once the shard said which). An open plan is acted on only on that name: any other name of the same grammar is refused.
  bool _inPlace(String name) {
    final r = RoomName.parse(name);
    if (r == null || r.kind == RoomKind.tile || _zone == null) return false;
    if (_city != null && r.city != _city) return false; // a room of another city is not his, whatever the shard says
    if (r.building != _zone || (r.room ?? '') != _zoneRoom) return false;
    return !_instanceKnown || r.instance == _instance;
  }

  /// The instance of the city the user is in (EVENT 12). A room of another instance is not his: it is left, and an open plan for it is held.
  Future<void> setInstance(int n) {
    _instance = n;
    _instanceKnown = true;
    final held = _heldBuilding;
    if (held != null && !_inPlace(held.rooms.first.name)) _heldBuilding = null;
    return _enqueue(() async {
      for (final name in _rooms.keys.toList()) {
        final r = RoomName.parse(name);
        if (r != null && r.instance != _instance) await _leave(name);
      }
      if (_primaryBuilding && (_primary == null || !_inPlace(_primary!))) {
        await _closeMicrophone();
        _primaryOpen = false;
        _primaryBuilding = false;
      }
    });
  }

  /// The client is moving to another city or instance ([CityTravelling]): the old session is over at the engine, which has taken the player out of every voice room. The microphone is closed
  /// and every room is left at once, what was waiting is dropped, and nothing is connected until a plan of the NEW connection arrives. (A closed plan or EVENT 9 that came while the travel was
  /// still being asked for has already closed the microphone through the closing of everything.)
  Future<void> leaveAll() {
    _waiting = null;
    _lastPlan = null;
    _heldBuilding = null;
    _zone = null;
    _zoneRoom = '';
    _instanceKnown = false;
    _gen++;
    return _enqueue(() async {
      await _closeMicrophone();
      for (final name in _rooms.keys.toList()) {
        await _leave(name);
      }
      _primary = null;
      _primaryOpen = false;
      _primaryBuilding = false;
    });
  }

  /// The building the user is in, from the city (`ZONE`, `ENTER_OK`, `EXIT_OK`): null is the street. An open plan waits for it; leaving the building closes the
  /// open room and its microphone AT ONCE (the plan of the street rooms follows).
  ///
  /// ENTERING a building is a cut: at once (before the building's plan arrives) the microphone is closed and EVERY room that is not that building's is left,
  /// and a street plan that was waiting or is still to come is not applied (the user is not on that street any more, and what the street's
  /// `allow_from` said no longer holds). The building's own plan then brings the open room.
  Future<void> setZone(String? building, {String room = ''}) {
    // the part that must not wait in the queue behind a plan that is being applied: from now on a plan for another place is refused and a waiting one is dropped
    // a move to ANOTHER ROOM of the same building is an entering too: the server cut the old room before it told us, and the microphone goes at once
    final entering = building != null && (building != _zone || room != _zoneRoom);
    final leaving = building == null && _zone != null;
    _zone = building;
    _zoneRoom = building == null ? '' : room;
    if (entering || leaving) _gen++;
    if (entering) {
      _waiting = null;
      _lastPlan = null;
      final held = _heldBuilding;
      if (held != null && !_inPlace(held.rooms.first.name)) _heldBuilding = null;
    }
    return _enqueue(() async {
        if (leaving) {
          // out of the building: its room and the microphone in it go at once (the street's plan follows)
          await _closeMicrophone();
          for (final name in _rooms.keys.toList()) {
            if (buildingOfRoom(name) != null) await _leave(name);
          }
          _primaryOpen = false;
          _primaryBuilding = false;
        }
        if (entering) {
          await _closeMicrophone();
          for (final name in _rooms.keys.toList()) {
            if (!_inPlace(name)) await _leave(name);
          }
          if (_primary != null && !_rooms.containsKey(_primary)) {
            _primaryOpen = false;
            _primaryBuilding = false;
          }
        }
        if (_primaryBuilding && (_primary == null || !_inPlace(_primary!))) {
          await _closeMicrophone();
          final name = _primary;
          if (name != null) await _leave(name);
          _primaryOpen = false;
          _primaryBuilding = false;
        }
        final held = _heldBuilding;
        if (held != null && building != null && _inPlace(held.rooms.first.name)) {
          _heldBuilding = null;
          _lastPlan = held;
          if (!_stopped) {
            try {
              await _apply(held);
            } catch (e) {
              _emit(CityVoicePlanFailed(held, e));
            }
          }
        }
      });
  }

  /// The app wants to talk (or stops). Nothing is published until a plan with a token is applied and `allow_from` is in place.
  Future<void> setMicrophone(bool on) {
    _micWanted = on;
    return _enqueue(() => _reconcileMic());
  }

  /// Applies a plan (the client already dropped plans of a lower epoch). Returns what was done.
  bool _unavailableTold = false;

  /// EVENT 9: the same as a closed plan (idempotent: the app is told once, and again only after a plan with rooms has been applied in between).
  Future<void> closeForUnavailable() async {
    await _closeEverything(null);
  }

  Future<CityPlanVerdict> _closeEverything(WireVoicePlan? plan) {
    _waiting = null;
    _lastPlan = null;
    _heldBuilding = null;
    _gen++;
    final c = Completer<CityPlanVerdict>();
    unawaited(_enqueue(() async {
      if (_stopped) {
        c.complete(CityPlanVerdict.stopped);
        return;
      }
      await _closeMicrophone();
      for (final name in _rooms.keys.toList()) {
        await _leave(name);
      }
      _primary = null;
      _primaryOpen = false;
      _primaryBuilding = false;
      if (!_unavailableTold) {
        _unavailableTold = true;
        _emit(CityVoiceUnavailable(plan));
      }
      c.complete(CityPlanVerdict.closed);
    }));
    return c.future;
  }

  /// Test seam: what the loss of a room and the restart of the media connection do: the last plan is applied again by the rules of the application of a plan ONLY, without the
  /// checks of [onPlan] (that guard is the only defence on those two paths).
  @visibleForTesting
  Future<void> debugApplyLastPlan() => _enqueue(() async {
        final plan = _lastPlan;
        if (plan == null || _stopped) return;
        try {
          await _apply(plan);
        } catch (e) {
          _emit(CityVoicePlanFailed(plan, e));
        }
      });

  Future<CityPlanVerdict> onPlan(WireVoicePlan plan) {
    if (plan.isClosed) return _closeEverything(plan);
    if (_actionable(plan)) {
      // the address and the tokens of the plan come from the shard: an address that is not encrypted, or not the owner's, is never connected to
      final why = urlPolicy.checkMedia(plan.url, joinUrl: _client?.joinWsUrl);
      if (why != null) {
        _emit(CityVoicePlanFailed(plan, StateError('the voice address ${plan.url} is refused: $why')));
        return _closeEverything(plan);
      }
    }
    if (_actionable(plan) && _isBuildingPlan(plan) && !_inPlace(plan.rooms.first.name)) {
      // a building's room (open or with a list) is only for the user who is in it: wait for the zone (nothing connects, a published microphone is closed)
      _heldBuilding = plan;
      unawaited(_enqueue(() => _closeMicrophone()));
      return Future.value(CityPlanVerdict.notActionable);
    }
    if (_actionable(plan) && !_isBuildingPlan(plan)) _heldBuilding = null;
    if (_zone != null && _actionable(plan) && !_isBuildingPlan(plan)) {
      // inside a building only the building's own open room is acted on: a street plan that arrives now is stale (or a bug): nothing connects
      _emit(CityVoicePlanFailed(plan, StateError('no voice here: inside a building only the open room of that building is used')));
      unawaited(_enqueue(() => _closeMicrophone()));
      return Future.value(CityPlanVerdict.notActionable);
    }
    if (!_actionable(plan)) {
      // not a plan to act on: nothing is connected, and a microphone that is published is closed (what it should allow is not known)
      unawaited(_enqueue(() => _closeMicrophone()));
      return Future.value(CityPlanVerdict.notActionable);
    }
    _waiting = plan;
    final c = Completer<CityPlanVerdict>();
    unawaited(_enqueue(() async {
      if (_stopped) {
        c.complete(CityPlanVerdict.stopped);
        return;
      }
      final p = _waiting;
      if (p == null || !identical(p, plan)) {
        c.complete(CityPlanVerdict.superseded);
        return;
      }
      _waiting = null;
      try {
        _lastPlan = p;
        _unavailableTold = false; // a plan with rooms: the voice is back, the next closing is told again
        await _apply(p);
        c.complete(CityPlanVerdict.applied);
      } catch (e, st) {
        c.completeError(e, st);
      }
    }));
    return c.future;
  }

  /// A plan for a building's room (a plan with a list for somebody who has a blocked player in the room, or the `open` one): it is the only room of the plan.
  static bool _isBuildingPlan(WireVoicePlan p) => p.rooms.length == 1 && isBuildingRoomName(p.rooms.first.name);

  static bool _actionable(WireVoicePlan p) {
    if (p.url.isEmpty || p.rooms.isEmpty) return false;
    // the first room is the primary one, with a token; a secondary without a token is simply not joined
    final first = p.rooms.first;
    if (!first.primary || first.token.isEmpty) return false;
    // an open room (a building's) is acted on only as the ONLY room of the plan, named as a building room, with nothing to subscribe to and no allow_from:
    // the decoder refuses anything else, and a plan built by hand is refused here too
    // a building's room is the ONLY room of its plan, open or not
    if (isBuildingRoomName(first.name) && p.rooms.length != 1) return false;
    if (first.open && (p.rooms.length != 1 || !isBuildingRoomName(first.name) || first.subscribe.isNotEmpty || p.allowFrom.isNotEmpty)) return false;
    return true;
  }

  Future<void> _enqueue(Future<void> Function() job) {
    final next = _chain.then((_) => job()).catchError((Object _) {});
    _chain = next;
    return next;
  }

  Future<void> _apply(WireVoicePlan plan) async {
    final gen = _gen;
    bool stale() => _gen != gen || _stopped;
    final wanted = <String, WireVoiceRoom>{};
    for (final r in plan.rooms) {
      if (r.token.isEmpty) continue; // not a room to act on
      wanted[r.name] = r;
    }
    final primaryName = plan.rooms.first.name;
    final buildingPlan = _isBuildingPlan(plan);
    if (buildingPlan && !_inPlace(primaryName)) return; // the rules for a building's room are not met: nothing is done with it
    final openPlan = plan.rooms.first.open && buildingPlan;
    if (plan.rooms.first.open && !openPlan) return;
    // the same building room changes between `open` and a list: leave it and join it again with the right auto-subscribe (updating the subscriptions is not enough:
    // a room joined with it on keeps subscribing newcomers by itself, a room joined with it off does not hear the newcomers of an open plan)
    if (buildingPlan && _rooms.containsKey(primaryName) && _autoSub[primaryName] != openPlan) {
      await _leave(primaryName);
      if (stale()) return;
    }

    // rooms that are no longer in the plan are left (the shard's hysteresis decides when a secondary goes)
    for (final name in _rooms.keys.toList()) {
      if (!wanted.containsKey(name)) await _leave(name);
    }
    if (stale()) return;
    // the primary changed: the microphone leaves the old one before anything else
    if (_primary != null && _primary != primaryName && _publishing) {
      await _unpublish();
    }
    if (stale()) return;
    if (_primary != primaryName) _allowApplied = false; // the permission of the new primary room is not set yet
    _primary = primaryName;
    _primaryOpen = openPlan;
    _primaryBuilding = buildingPlan;
    _primaryMayPublish = wanted[primaryName]?.publish ?? false;

    for (final r in wanted.values) {
      var room = _rooms[r.name];
      if (room == null) {
        final connected = await driver.connect(url: plan.url, token: r.token, name: r.name, autoSubscribe: openPlan);
        if (stale()) {
          // the user left the place of this plan while the connection was being made: it is not kept
          try {
            await connected.disconnect();
          } catch (_) {}
          return;
        }
        room = connected;
        _rooms[r.name] = connected;
        _autoSub[r.name] = openPlan && r.name == primaryName;
        _tokens[r.name] = r.token;
        _subs[r.name] = {};
        final name = r.name;
        _closedSubs[name] = connected.closed.listen((_) => _onRoomClosed(name, connected));
        _watchSpeakers(name, connected);
        _watchRestarts(name, connected);
      } else if (_tokens[r.name] != r.token) {
        _tokens[r.name] = r.token;
        await room.updateToken(r.token);
        if (stale()) return;
      }
      final want = openPlan ? <String>{} : r.subscribe.toSet(); // an open room listens to everybody: no list
      if (!openPlan && !_sameSet(_subs[r.name]!, want)) {
        await room.setSubscriptions(want);
        if (stale()) return;
        _subs[r.name] = want;
        _publishSpeaking();
      }
    }

    // the microphone: allow_from FIRST, on every plan, then (and only then) publish
    final primary = _rooms[primaryName];
    if (primary != null) {
      if (stale()) return;
      try {
        if (!openPlan && _publishing && _appliedAllow != null && !plan.allowFrom.toSet().containsAll(_appliedAllow!)) {
          // somebody is REMOVED while the microphone is on: unpublish first, set the permission, publish again (a new track, after the permission)
          await _unpublish();
          if (stale()) return;
        }
        if (openPlan) {
          await primary.setTrackOpenToAll();
          _appliedAllow = null;
        } else {
          await primary.setTrackAllowFrom(List<String>.of(plan.allowFrom));
          _appliedAllow = plan.allowFrom.toSet();
        }
        if (stale()) return; // before the microphone: the permission is set, but the place has changed (the cut closes what is open)
        _allowApplied = true;
      } catch (_) {
        _allowApplied = false;
        _appliedAllow = null;
        await _unpublish(); // never leave the track open while the permission is unknown (a room that cannot be unpublished is left)
        rethrow;
      }
      if (!_primaryMayPublish && _publishing) await _unpublish();
      if (_primaryMayPublish) await _reconcileMic();
    }
  }

  /// Publishes or unpublishes to match what the app wants, only when it is safe to publish.
  Future<void> _reconcileMic() async {
    final room = _primary == null ? null : _rooms[_primary];
    if (room == null || _stopped) return;
    if (_micWanted && _allowApplied && !_publishing && _primaryMayPublish) {
      await room.publishMicrophone();
      _publishing = true;
    } else if (!_micWanted && _publishing) {
      await _unpublish();
    }
  }

  /// Closes the microphone and forgets the permission: it comes back with the next plan that has a token.
  Future<void> _closeMicrophone() async {
    _allowApplied = false;
    _appliedAllow = null;
    await _unpublish();
  }

  /// Unpublishes. If the media room refuses, it is LEFT: a track that stays open with an unknown permission is worse than no voice.
  Future<void> _unpublish() async {
    final name = _primary;
    final room = name == null ? null : _rooms[name];
    if (!_publishing) return;
    _publishing = false;
    if (room == null || name == null) return;
    try {
      await room.unpublishMicrophone();
    } catch (e) {
      _emit(CityVoiceClosedForSafety(name, e));
      await _leave(name);
    }
  }

  Future<void> _leave(String name) async {
    _forgetSpeakers(name);
    final room = _rooms.remove(name);
    _autoSub.remove(name);
    _subs.remove(name);
    _tokens.remove(name);
    unawaited(_closedSubs.remove(name)?.cancel()); // not awaited: a cancel of a broadcast stream gives nothing to wait for
    if (name == _primary) {
      _publishing = false; // leaving the room ends the track
      _allowApplied = false;
      _appliedAllow = null;
      _primaryOpen = false;
      _primaryBuilding = false;
    }
    try {
      await room?.disconnect();
    } catch (_) {}
  }

  /// The media connection of a room was lost: forget the room and the microphone state, and join again with the latest plan.
  void _onRoomClosed(String name, CityVoiceRoom room) {
    unawaited(_enqueue(() async {
      if (!identical(_rooms[name], room)) return; // it was left on purpose, or already replaced
      _rooms.remove(name);
      _subs.remove(name);
      _tokens.remove(name);
      _forgetSpeakers(name);
      unawaited(_closedSubs.remove(name)?.cancel()); // not awaited: a cancel of a broadcast stream gives nothing to wait for
      if (name == _primary) {
        _publishing = false;
        _allowApplied = false;
        _appliedAllow = null;
        _primaryOpen = false;
        _primaryBuilding = false;
      }
      _emit(CityVoiceRoomLost(name));
      final plan = _lastPlan;
      if (plan != null && !_stopped) {
        try {
          await _apply(plan); // the tokens of the latest plan; if they expired, the next plan brings new ones
        } catch (e) {
          _emit(CityVoicePlanFailed(plan, e));
        }
      }
    }));
  }

  /// Sets the playback volume of every speaker in range from the distance to [x], [y] (metres). A speaker whose position is not known is
  /// silent until it is.
  void updateVolumes(double x, double y, List<CityEntity> around) {
    if (_stopped || _rooms.isEmpty) return;
    final at = {for (final e in around) e.publicId: e};
    for (final entry in _rooms.entries) {
      for (final id in _subs[entry.key] ?? const <String>{}) {
        final e = at[id];
        final v = e == null ? 0.0 : cityVoiceVolume(math.sqrt(math.pow(e.x - x, 2) + math.pow(e.y - y, 2)));
        final key = '${entry.key}/$id';
        final last = _volumes[key];
        if (last == null || (v - last).abs() >= 0.02 || (v == 0 && last != 0) || (v == 1 && last != 1)) {
          _volumes[key] = v;
          unawaited(entry.value.setVolume(id, v).catchError((Object _) {}));
        }
      }
    }
  }

  /// Leaves every voice room (the city session ended: the engine removes the player from its rooms anyway).
  Future<void> stop() => _enqueue(() async {
        _stopped = true;
        _waiting = null;
        _lastPlan = null;
        _heldBuilding = null;
        _primaryOpen = false;
        _primaryBuilding = false;
        _zone = null;
        _zoneRoom = '';
        _publishing = false;
        _allowApplied = false;
        _primary = null;
        _volumes.clear();
        for (final name in _rooms.keys.toList()) {
          await _leave(name);
        }
      });

  Future<void> dispose() async {
    await _planSub?.cancel();
    await _eventSub?.cancel();
    _volumeTimer?.cancel();
    await stop();
    await _events.close();
    await _speaking.close();
  }

  static bool _sameSet(Set<String> a, Set<String> b) => a.length == b.length && a.containsAll(b);
}

/// What a test of an adapter can see of the media calls it received: [checkCityVoiceDriver] reads it.
abstract class CityVoiceConformanceProbe {
  /// The `autoSubscribe` the media connection was made with (null: no connection yet).
  bool? get connectAutoSubscribe;

  /// The last subscription permission of the microphone track that reached the media room: whether ALL participants were allowed, and the
  /// identities listed.
  bool? get trackAllParticipantsAllowed;
  List<String>? get trackAllowedIdentities;

  /// Makes the media connection drop, as the network would ([CityVoiceRoom.closed] must then fire).
  Future<void> simulateConnectionLoss();
}

/// The conformance checks every adapter of [CityVoiceDriver] must pass: the media calls it makes carry the city rules. Throws [StateError]
/// with the reason when one is broken. Call it from the adapter's own test with a driver built over a fake media room and a probe on it.
Future<void> checkCityVoiceDriver(CityVoiceDriver driver, CityVoiceConformanceProbe probe) async {
  void expectThat(bool ok, String why) {
    if (!ok) throw StateError('CityVoiceDriver conformance: $why');
  }

  final room = await driver.connect(url: 'wss://conformance', token: 'tok', name: 'room', autoSubscribe: false);
  expectThat(probe.connectAutoSubscribe == false, 'the connection must be made with auto-subscribe OFF');
  await room.setTrackAllowFrom(const []);
  expectThat(probe.trackAllParticipantsAllowed == false, 'an empty allow_from must NOT allow all participants');
  expectThat((probe.trackAllowedIdentities ?? ['x']).isEmpty, 'an empty allow_from must list nobody');
  await room.setTrackAllowFrom(const ['a', 'b']);
  expectThat(probe.trackAllParticipantsAllowed == false, 'allow_from with names must not allow all participants either');
  expectThat((probe.trackAllowedIdentities ?? const []).join(',') == 'a,b', 'allow_from must list exactly the ids of the plan');
  await room.setTrackOpenToAll();
  expectThat(probe.trackAllParticipantsAllowed == true, 'setTrackOpenToAll must allow all participants (it is the building room only)');
  await room.setTrackAllowFrom(const []);
  expectThat(probe.trackAllParticipantsAllowed == false, 'setTrackAllowFrom after an open room must close the track again (nobody for an empty list)');
  await room.updateToken('tok2');
  var closed = false;
  final sub = room.closed.listen((_) => closed = true);
  await probe.simulateConnectionLoss();
  await Future<void>.delayed(const Duration(milliseconds: 50));
  await sub.cancel();
  expectThat(closed, 'closed must fire when the media connection is lost');
}
