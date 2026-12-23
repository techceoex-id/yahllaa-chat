import 'dart:convert';
import 'dart:typed_data';
import 'room_name.dart';

/// The UTD City wire protocol v1 (little endian), exactly as `city/PROTOCOL.md` of the engine says. One WebSocket message is one whole
/// message. Every decoder never throws anything but [WireException] and never reads past the buffer; an unknown message type is the
/// caller's to ignore ([decodeServerMessage] returns [UnknownMessage] for it).

/// Message numbers.
class WireType {
  WireType._();
  static const int input = 1;
  static const int delta = 2;
  static const int hello = 3;
  static const int welcome = 4;
  static const int correct = 5;
  static const int kick = 6;
  static const int spawn = 7;
  static const int despawn = 8;
  static const int voicePlan = 9;
  static const int enterBuilding = 10;
  static const int exitBuilding = 11;
  static const int event = 12;

  /// Rooms inside a building, travel between cities and instances (PROTOCOL.md; only for a client that says caps bit4).
  static const int moveRoom = 13;
  static const int travel = 14;
  static const int switchInstance = 15;
}

/// Delta mask bits. Bits 5 to 7 are reserved and must be 0.
class DeltaMask {
  DeltaMask._();
  static const int pos = 1 << 0;
  static const int dir = 1 << 1;
  static const int anim = 1 << 2;
  static const int flags = 1 << 3;
  static const int z = 1 << 4;
  static const int known = pos | dir | anim | flags | z;
}

/// HELLO capability bits.
class WireCaps {
  WireCaps._();
  static const int voice = 1 << 0;
  static const int z = 1 << 1;
  static const int hz20 = 1 << 2;

  /// The shard sends `profile_ref u32` at the end of SPAWN (the avatar of the player in the app's own catalogue). The kit always asks for it.
  static const int profileRef = 1 << 3;

  /// The client knows rooms inside a building, TRAVEL and SWITCH_INSTANCE (bit4). Without it a building with rooms answers "client too old" and the shard ignores TRAVEL.
  static const int roomsAndTravel = 1 << 4;

  /// The client knows the plan of a building room that is NOT `open` (a player with somebody blocked in the same room: `subscribe` and `allow_from`, bit5). Without it the shard sends the closed plan and EVENT 9 instead.
  static const int blockedPlans = 1 << 5;

  /// The client knows that an entity of a room's view can be a person seen through the open window of that room (bit6, [EntityFlags.viaWindow]).
  /// Without it the shard never shows the client such a person. The kit says it only when the app asks (`UTDCityClient(windows: true)`).
  static const int windows = 1 << 6;
}

/// Bits of the `flags` of an entity (SPAWN, and the DELTA entries that carry flags). Bit 0 is not used by entities.
class EntityFlags {
  EntityFlags._();

  /// This person stands in the STREET (street coordinates, not inside the room) and is seen through an open window of the room the user is in.
  /// The same id, gen and public id as the street sees. Only a client that says [WireCaps.windows] is shown such a person.
  static const int viaWindow = 1 << 1;
}

/// INPUT flags. The shard reads only [active] (the user is touching the screen or speaking): somebody standing still in a cafe, talking,
/// is not AFK. Every other bit is ignored.
class InputFlags {
  InputFlags._();
  static const int active = 1 << 0;
}

/// KICK reasons. A reason this list does not know is [server].
class KickReason {
  KickReason._();
  static const int replay = 1;
  static const int rate = 2;
  static const int size = 3;
  static const int violations = 4;
  static const int server = 5;
  static const int badHello = 6;
  static const int cooldown = 7;
  static const int full = 8;
  static const int replaced = 9;
  static const int afk = 10;
  static const int unsupportedProtocol = 11;

  /// The player travelled to another city: this session is over and the client must not come back to this shard (only a client that says caps bit4 is sent it).
  static const int travelled = 12;

  /// The project is suspended and every session of it was ended at once. The session is over and a new `city/join` is refused (`403 project_suspended`) until the project is active again: show "service suspended", do not reconnect. A kit older than this one counts the number as [server], retries once, is refused by the engine and ends.
  static const int suspended = 13;

  /// The reason as the kit understands it: an unknown number is [server].
  static int known(int r) => r >= replay && r <= suspended ? r : server;

  /// The session is over: do not reconnect with the same token (a new `city/join` gives a new one).
  static bool endsSession(int r) {
    final k = known(r);
    return k == replaced || k == server || k == afk || k == unsupportedProtocol || k == travelled || k == suspended;
  }
}

const int maxInputBytes = 512;
const int maxHelloBytes = 4096 + 64;
const int maxTokenBytes = 4096;
const int protoVersion = 1;

/// A message that does not parse. The caller drops the message (a shard message) or the connection (a violation).
class WireException implements Exception {
  const WireException(this.message);
  final String message;
  @override
  String toString() => 'WireException: $message';
}

/// What the shard told the client in WELCOME: the map side in metres and whether z is on the wire.
class Dims {
  const Dims({required this.world, this.z = false});
  final double world;
  final bool z;

  int quant(double v) {
    if (v.isNaN || v <= 0) return 0;
    if (v >= world) return 0xFFFF;
    return (v / world * 0xFFFF).round();
  }

  double unquant(int q) => q / 0xFFFF * world;

  @override
  bool operator ==(Object other) => other is Dims && other.world == world && other.z == z;
  @override
  int get hashCode => Object.hash(world, z);
}

class InputExt {
  const InputExt(this.type, this.value);
  final int type;
  final List<int> value;
  @override
  bool operator ==(Object other) => other is InputExt && other.type == type && _eq(other.value, value);
  @override
  int get hashCode => Object.hash(type, Object.hashAll(value));
}

bool _eq(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// INPUT (client to shard).
class WireInput {
  const WireInput({
    required this.seq,
    this.tClient = 0,
    required this.qx,
    required this.qy,
    this.qz = 0,
    this.dir = 0,
    this.flags = 0,
    this.anim = 0,
    this.param = 0,
    this.ext = const [],
  });
  final int seq, tClient, qx, qy, qz, dir, flags, anim, param;
  final List<InputExt> ext;

  @override
  bool operator ==(Object other) =>
      other is WireInput &&
      other.seq == seq &&
      other.tClient == tClient &&
      other.qx == qx &&
      other.qy == qy &&
      other.qz == qz &&
      other.dir == dir &&
      other.flags == flags &&
      other.anim == anim &&
      other.param == param &&
      _eqList(other.ext, ext);
  @override
  int get hashCode => Object.hash(seq, tClient, qx, qy, qz, dir, flags, anim, param, ext.length);
}

bool _eqList<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// HELLO (client to shard, always the first message, within 3 s).
class WireHello {
  const WireHello({this.proto = protoVersion, this.caps = 0, this.clientVer = '', this.hasLast = false, this.lastX = 0, this.lastY = 0, required this.cityToken});
  final int proto, caps, lastX, lastY;
  final String clientVer, cityToken;

  /// Without the token: a log line or a crash report must not carry it.
  @override
  String toString() => 'WireHello(proto: $proto, caps: $caps, clientVer: $clientVer, cityToken: <hidden>)';
  final bool hasLast;
  @override
  bool operator ==(Object other) =>
      other is WireHello &&
      other.proto == proto &&
      other.caps == caps &&
      other.clientVer == clientVer &&
      other.hasLast == hasLast &&
      other.lastX == lastX &&
      other.lastY == lastY &&
      other.cityToken == cityToken;
  @override
  int get hashCode => Object.hash(proto, caps, clientVer, hasLast, lastX, lastY, cityToken);
}

class WireWelcome {
  const WireWelcome({this.proto = protoVersion, required this.selfId, required this.tickHz, required this.mapVersion, required this.world, this.z = false, required this.spawnX, required this.spawnY});
  final int proto, selfId, tickHz, mapVersion, spawnX, spawnY;

  /// float32 on the wire.
  final double world;
  final bool z;
  Dims get dims => Dims(world: world, z: z);
  @override
  bool operator ==(Object other) =>
      other is WireWelcome &&
      other.proto == proto &&
      other.selfId == selfId &&
      other.tickHz == tickHz &&
      other.mapVersion == mapVersion &&
      other.world == world &&
      other.z == z &&
      other.spawnX == spawnX &&
      other.spawnY == spawnY;
  @override
  int get hashCode => Object.hash(proto, selfId, tickHz, mapVersion, world, z, spawnX, spawnY);
}

class WireCorrect {
  const WireCorrect({required this.seq, required this.x, required this.y, required this.reason});
  final int seq, x, y, reason;
  @override
  bool operator ==(Object other) => other is WireCorrect && other.seq == seq && other.x == x && other.y == y && other.reason == reason;
  @override
  int get hashCode => Object.hash(seq, x, y, reason);
}

class WireKick {
  const WireKick(this.reason);
  final int reason;
  @override
  bool operator ==(Object other) => other is WireKick && other.reason == reason;
  @override
  int get hashCode => reason.hashCode;
}

/// What the shard knows of one entity, quantised. Only the fields of the delta's mask are meaningful.
class WireEntityState {
  const WireEntityState({required this.id, this.qx = 0, this.qy = 0, this.qz = 0, this.dir = 0, this.anim = 0, this.flags = 0});
  final int id, qx, qy, qz, dir, anim, flags;
  @override
  bool operator ==(Object other) =>
      other is WireEntityState && other.id == id && other.qx == qx && other.qy == qy && other.qz == qz && other.dir == dir && other.anim == anim && other.flags == flags;
  @override
  int get hashCode => Object.hash(id, qx, qy, qz, dir, anim, flags);
}

class WireDeltaEntry {
  const WireDeltaEntry(this.state, this.mask);
  final WireEntityState state;
  final int mask;
  @override
  bool operator ==(Object other) => other is WireDeltaEntry && other.state == state && other.mask == mask;
  @override
  int get hashCode => Object.hash(state, mask);
}

class WireDelta {
  const WireDelta({required this.tick, required this.entries});
  final int tick;
  final List<WireDeltaEntry> entries;
  @override
  bool operator ==(Object other) => other is WireDelta && other.tick == tick && _eqList(other.entries, entries);
  @override
  int get hashCode => Object.hash(tick, entries.length);
}

class WireSpawn {
  const WireSpawn({required this.id, required this.gen, required this.publicId, required this.state, this.profileRef});
  final int id, gen;
  final String publicId;
  final WireEntityState state;

  /// The avatar of the player in the app's own catalogue (a number of the app's, NOT a user id; 0 = none, the default avatar). Null: the shard did not send it (an old
  /// shard, or a client that did not ask: the SPAWN is the old one, byte for byte).
  final int? profileRef;
  @override
  bool operator ==(Object other) =>
      other is WireSpawn && other.id == id && other.gen == gen && other.publicId == publicId && other.state == state && other.profileRef == profileRef;
  @override
  int get hashCode => Object.hash(id, gen, publicId, state, profileRef);
}

class WireDespawn {
  const WireDespawn(this.id);
  final int id;
  @override
  bool operator ==(Object other) => other is WireDespawn && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

/// One room of a VOICE_PLAN. The first room of a plan is the primary one (connect, publish and listen there); the others are listen-only.
class WireVoiceRoom {
  const WireVoiceRoom({required this.name, this.primary = false, this.publish = false, this.open = false, this.token = '', this.subscribe = const []});

  /// The room name WITHOUT the app prefix; the identity to connect with is the one inside [token] (a session pseudonym).
  final String name;
  final bool primary, publish;

  /// A building's room (flag bit 2): everybody in it is heard and may hear you. Only valid as the plan's ONLY room, named `~c~{city}~b~{building}`, with no
  /// `subscribe` and no `allow_from`: [decodeVoicePlan] refuses any other plan as a whole.
  final bool open;

  /// Empty means the plan is not to be acted on yet.
  final String token;

  /// Public ids to listen to in this room: connect with auto-subscribe off and take exactly these.
  final List<String> subscribe;

  /// Without the token (the token of a room lets whoever holds it into the room): a log line or a crash report must not carry it.
  @override
  String toString() => 'WireVoiceRoom($name${primary ? ', primary' : ''}${publish ? ', publish' : ''}${open ? ', open' : ''}, token: ${token.isEmpty ? 'none' : '<hidden>'}, subscribe: ${subscribe.length})';

  @override
  bool operator ==(Object other) =>
      other is WireVoiceRoom && other.name == name && other.primary == primary && other.publish == publish && other.open == open && other.token == token && _eqList(other.subscribe, subscribe);
  @override
  int get hashCode => Object.hash(name, primary, publish, open, token, subscribe.length);
}

/// VOICE_PLAN (shard to client, only when it changed, at most twice a second). [epoch] rises with every plan within ONE connection and
/// starts again at 1 on a new connection. [allowFrom] is who may listen to you: an EMPTY list means NOBODY, never "everybody".
class WireVoicePlan {
  const WireVoicePlan({required this.epoch, this.url = '', this.rooms = const [], this.allowFrom = const []});
  final int epoch;

  /// The media server; empty means the plan is not to be acted on yet.
  final String url;
  final List<WireVoiceRoom> rooms;
  final List<String> allowFrom;

  /// The CLOSED plan: NO ROOMS (whatever the url and allow_from say; decided by the review). It means "leave every room and publish nothing" (the server says there
  /// is no voice for this user now: a building without voice, a ban, a place where the voice is off), NOT "ignore this plan". The golden vector `voice_plan_closed`
  /// is `09 | epoch | 0000 | 00 | 0000`. This getter is the one place that says what a closed plan looks like.
  bool get isClosed => rooms.isEmpty;

  /// Without the tokens of the rooms: a log line or a crash report must not carry them.
  @override
  String toString() => 'WireVoicePlan(epoch: $epoch, url: $url, rooms: $rooms, allowFrom: ${allowFrom.length})';

  @override
  bool operator ==(Object other) => other is WireVoicePlan && other.epoch == epoch && other.url == url && _eqList(other.rooms, rooms) && _eqList(other.allowFrom, allowFrom);
  @override
  int get hashCode => Object.hash(epoch, url, rooms.length, allowFrom.length);
}

final _buildingIdRe = RegExp(r'^[A-Za-z0-9_-]{1,40}$');

/// A building id as the map gives it: 1 to 40 of A-Z a-z 0-9 - _ (the same id on the wire, in the map and in the room name).
bool isBuildingId(String s) => _buildingIdRe.hasMatch(s);

/// A building's audio room, or a room inside a building (instances included), by the one grammar of "Room names" ([RoomName.parse]). The only place that decides it.
bool isBuildingRoomName(String s) {
  final r = RoomName.parse(s);
  return r != null && r.kind != RoomKind.tile;
}

/// The building id of a building's room or of a room, or null when the name is not one.
String? buildingOfRoom(String name) {
  final r = RoomName.parse(name);
  return r != null && r.kind != RoomKind.tile ? r.building : null;
}

const int maxRoleBytes = 32;
const int maxTitleBytes = 80;

/// ENTER_BUILDING (client to shard). [req] is from 1 to 65535 (0 is never a request).
class WireEnterBuilding {
  const WireEnterBuilding({required this.req, required this.building});
  final int req;
  final String building;
  @override
  bool operator ==(Object other) => other is WireEnterBuilding && other.req == req && other.building == building;
  @override
  int get hashCode => Object.hash(req, building);
}

/// EXIT_BUILDING (client to shard): no building id, the player is in one at a time.
class WireExitBuilding {
  const WireExitBuilding(this.req);
  final int req;
  @override
  bool operator ==(Object other) => other is WireExitBuilding && other.req == req;
  @override
  int get hashCode => req.hashCode;
}

/// EVENT (shard to client): the answer to ENTER/EXIT_BUILDING (same [req]) or news about the player's zone ([req] 0).
sealed class WireEvent {
  const WireEvent(this.req);
  final int req;
}

class WireEnterOk extends WireEvent {
  const WireEnterOk({required int req, required this.x, required this.y, required this.building, this.role = 'guest', this.title = '', this.room}) : super(req);
  final int x, y;
  final String building, role, title;

  /// The room the player appears in (a building with rooms): only in the form that a client with caps bit4 is sent. null: the old form, with no room field.
  final String? room;
  @override
  bool operator ==(Object other) =>
      other is WireEnterOk && other.req == req && other.x == x && other.y == y && other.building == building && other.role == role && other.title == title && other.room == room;
  @override
  int get hashCode => Object.hash(req, x, y, building, role, title, room);
}

class WireExitOk extends WireEvent {
  const WireExitOk({required int req, required this.x, required this.y}) : super(req);
  final int x, y;
  @override
  bool operator ==(Object other) => other is WireExitOk && other.req == req && other.x == x && other.y == y;
  @override
  int get hashCode => Object.hash(req, x, y);
}

/// BUILDING_CLOSED reasons.
class ClosedReason {
  ClosedReason._();
  static const int denied = 1;
  static const int noAnswer = 2;
  static const int closedToAll = 3;
  static const int noSuchBuilding = 4;
  static const int notAtEntrance = 5;

  /// The same BUILDING_CLOSED answers the other requests: MOVE_ROOM (4 no such door, 5 not at the door), TRAVEL and SWITCH_INSTANCE (1 denied, 4 no such gate, instance or
  /// destination, 5 not at the gate or inside a building, 6 client too old, 7 the vehicle cannot go there, 8 the destination is full, 9 not available).
  static const int clientTooOld = 6;
  static const int vehicleCannotGo = 7;
  static const int destinationFull = 8;
  static const int notAvailable = 9;
}

class WireBuildingClosed extends WireEvent {
  const WireBuildingClosed({required int req, required this.reason}) : super(req);
  final int reason;
  @override
  bool operator ==(Object other) => other is WireBuildingClosed && other.req == req && other.reason == reason;
  @override
  int get hashCode => Object.hash(req, reason);
}

class WireBuildingFull extends WireEvent {
  const WireBuildingFull({required int req, required this.capacity}) : super(req);
  final int capacity;
  @override
  bool operator ==(Object other) => other is WireBuildingFull && other.req == req && other.capacity == capacity;
  @override
  int get hashCode => Object.hash(req, capacity);
}

/// The place where the player would stand is crowded: he stays where he is; try again in a moment.
class WireTileFull extends WireEvent {
  const WireTileFull(super.req);
  @override
  bool operator ==(Object other) => other is WireTileFull && other.req == req;
  @override
  int get hashCode => req.hashCode;
}

/// Too many requests, or the owner's server is being protected: try again after [retryAfterSeconds].
class WireBusy extends WireEvent {
  const WireBusy({required int req, required this.retryAfterSeconds}) : super(req);
  final int retryAfterSeconds;
  @override
  bool operator ==(Object other) => other is WireBusy && other.req == req && other.retryAfterSeconds == retryAfterSeconds;
  @override
  int get hashCode => Object.hash(req, retryAfterSeconds);
}

class WireNotInBuilding extends WireEvent {
  const WireNotInBuilding(super.req);
  @override
  bool operator ==(Object other) => other is WireNotInBuilding && other.req == req;
  @override
  int get hashCode => req.hashCode;
}

/// Where the player is: [building] empty = on the street. Sent after WELCOME on every connection, and whenever the shard moves the player.
class WireZone extends WireEvent {
  const WireZone({required this.building, this.room}) : super(0);
  final String building;

  /// The room the player is in (empty: the hall of a building without rooms, or the street): only in the form a client with caps bit4 is sent. null: the old form.
  final String? room;
  @override
  bool operator ==(Object other) => other is WireZone && other.building == building && other.room == room;
  @override
  int get hashCode => Object.hash(building, room);
}

/// EVENT 9 `VOICE_UNAVAILABLE` (no body, `req` 0): the shard could not cut the voice off for this player, so the voice is shut (it sent a closed plan just before) until a plan with
/// rooms comes.
class WireVoiceUnavailable extends WireEvent {
  const WireVoiceUnavailable() : super(0);
  @override
  bool operator ==(Object other) => other is WireVoiceUnavailable;
  @override
  int get hashCode => 9;
}

/// MOVE_ROOM (client to shard, caps bit4): through the door [door] (the index in the `doors` of the room the player is in). [req] is from 1 to 65535.
class WireMoveRoom {
  const WireMoveRoom({required this.req, required this.door});
  final int req, door;
  @override
  bool operator ==(Object other) => other is WireMoveRoom && other.req == req && other.door == door;
  @override
  int get hashCode => Object.hash(req, door);
}

/// TRAVEL (client to shard, caps bit4): to the city that the gate [gate] of this city's map names. [req] is from 1 to 65535.
class WireTravel {
  const WireTravel({required this.req, required this.gate});
  final int req;
  final String gate;
  @override
  bool operator ==(Object other) => other is WireTravel && other.req == req && other.gate == gate;
  @override
  int get hashCode => Object.hash(req, gate);
}

/// SWITCH_INSTANCE (client to shard, caps bit4): to the instance [instance] of this city (0: the placement of the engine). [req] is from 1 to 65535.
class WireSwitchInstance {
  const WireSwitchInstance({required this.req, required this.instance});
  final int req, instance;
  @override
  bool operator ==(Object other) => other is WireSwitchInstance && other.req == req && other.instance == instance;
  @override
  int get hashCode => Object.hash(req, instance);
}

/// EVENT 10 `ROOM_OK` (shard to client): the player is now in [room] of its building, at ([x], [y]) (the door's `spawn`), after MOVE_ROOM.
class WireRoomOk extends WireEvent {
  const WireRoomOk({required int req, required this.x, required this.y, required this.room, this.title = ''}) : super(req);
  final int x, y;
  final String room, title;
  @override
  bool operator ==(Object other) => other is WireRoomOk && other.req == req && other.x == x && other.y == y && other.room == room && other.title == title;
  @override
  int get hashCode => Object.hash(req, x, y, room, title);
}

/// EVENT 11 `TRAVEL_OK` (shard to client; also the answer of SWITCH_INSTANCE): close this connection, open [wsUrl] within 45 s and send HELLO with [cityToken].
class WireTravelOk extends WireEvent {
  const WireTravelOk({required int req, required this.city, required this.wsUrl, required this.cityToken, required this.mapVersion}) : super(req);
  final String city, wsUrl, cityToken;

  /// Without the token: a log line or a crash report must not carry it.
  @override
  String toString() => 'WireTravelOk(req: $req, city: $city, wsUrl: $wsUrl, cityToken: <hidden>, mapVersion: $mapVersion)';
  final int mapVersion;
  @override
  bool operator ==(Object other) =>
      other is WireTravelOk && other.req == req && other.city == city && other.wsUrl == wsUrl && other.cityToken == cityToken && other.mapVersion == mapVersion;
  @override
  int get hashCode => Object.hash(req, city, wsUrl, cityToken, mapVersion);
}

/// EVENT 12 `INSTANCE` (shard to client, after WELCOME; `req` 0): the instance the player is in, the people in it and its cap (0 = no limit).
class WireInstance extends WireEvent {
  const WireInstance({required this.instance, required this.ccu, required this.cap}) : super(0);
  final int instance, ccu, cap;
  @override
  bool operator ==(Object other) => other is WireInstance && other.instance == instance && other.ccu == ccu && other.cap == cap;
  @override
  int get hashCode => Object.hash(instance, ccu, cap);
}

/// An EVENT whose code this kit does not know: ignored.
class WireUnknownEvent extends WireEvent {
  const WireUnknownEvent(this.code, super.req);
  final int code;
}

/// A shard message whose type this kit does not know. Ignored, never an error.
class UnknownMessage {
  const UnknownMessage(this.type);
  final int type;
}

// ── encoders ──

class _W {
  final BytesBuilder b = BytesBuilder(copy: false);
  void u8(int v) => b.addByte(v & 0xFF);
  void u16(int v) {
    u8(v);
    u8(v >> 8);
  }

  void u32(int v) {
    u16(v);
    u16(v >> 16);
  }

  void bytes(List<int> v) => b.add(v);
  Uint8List done() => b.toBytes();
}

void _check(bool ok, String why) {
  if (!ok) throw WireException(why);
}

int _u8(int v, String f) {
  _check(v >= 0 && v <= 0xFF, '$f out of range');
  return v;
}

int _u16(int v, String f) {
  _check(v >= 0 && v <= 0xFFFF, '$f out of range');
  return v;
}

int _u32(int v, String f) {
  _check(v >= 0 && v <= 0xFFFFFFFF, '$f out of range');
  return v;
}

Uint8List encodeInput(Dims d, WireInput i) {
  final w = _W()
    ..u8(WireType.input)
    ..u16(_u16(i.seq, 'seq'))
    ..u32(_u32(i.tClient, 't_client'))
    ..u16(_u16(i.qx, 'x'))
    ..u16(_u16(i.qy, 'y'));
  if (d.z) w.u16(_u16(i.qz, 'z'));
  w
    ..u16(_u16(i.dir, 'dir'))
    ..u8(_u8(i.flags, 'flags'))
    ..u8(_u8(i.anim, 'anim'))
    ..u8(_u8(i.param, 'param'));
  for (final e in i.ext) {
    _check(e.value.length <= 255, 'ext value too long');
    w
      ..u8(_u8(e.type, 'ext type'))
      ..u8(e.value.length)
      ..bytes(e.value);
  }
  final out = w.done();
  _check(out.length <= maxInputBytes, 'input too big');
  return out;
}

Uint8List encodeHello(WireHello h) {
  final ver = utf8.encode(h.clientVer);
  final tok = utf8.encode(h.cityToken);
  _check(ver.length <= 255, 'client_ver too long');
  _check(tok.isNotEmpty && tok.length <= maxTokenBytes, 'token empty or too long');
  final w = _W()
    ..u8(WireType.hello)
    ..u8(_u8(h.proto, 'proto'))
    ..u8(_u8(h.caps, 'caps'))
    ..u8(ver.length)
    ..bytes(ver);
  if (h.hasLast) {
    w
      ..u8(1)
      ..u16(_u16(h.lastX, 'x'))
      ..u16(_u16(h.lastY, 'y'));
  } else {
    w.u8(0);
  }
  w
    ..u16(tok.length)
    ..bytes(tok);
  return w.done();
}

Uint8List encodeWelcome(WireWelcome m) {
  final f = ByteData(4)..setFloat32(0, m.world, Endian.little);
  final w = _W()
    ..u8(WireType.welcome)
    ..u8(_u8(m.proto, 'proto'))
    ..u16(_u16(m.selfId, 'self_id'))
    ..u8(_u8(m.tickHz, 'tick_hz'))
    ..u32(_u32(m.mapVersion, 'map_version'))
    ..bytes(f.buffer.asUint8List())
    ..u8(m.z ? 1 : 0)
    ..u16(_u16(m.spawnX, 'spawn_x'))
    ..u16(_u16(m.spawnY, 'spawn_y'));
  return w.done();
}

Uint8List encodeCorrect(WireCorrect m) {
  final w = _W()
    ..u8(WireType.correct)
    ..u16(_u16(m.seq, 'seq'))
    ..u16(_u16(m.x, 'x'))
    ..u16(_u16(m.y, 'y'))
    ..u8(_u8(m.reason, 'reason'));
  return w.done();
}

Uint8List encodeKick(WireKick m) => (_W()
      ..u8(WireType.kick)
      ..u8(_u8(m.reason, 'reason')))
    .done();

Uint8List encodeSpawn(WireSpawn m) {
  final id = utf8.encode(m.publicId);
  _check(id.length <= 255, 'public_id too long');
  final w = _W()
    ..u8(WireType.spawn)
    ..u16(_u16(m.id, 'id'))
    ..u32(_u32(m.gen, 'gen'))
    ..u8(id.length)
    ..bytes(id)
    ..u16(_u16(m.state.qx, 'x'))
    ..u16(_u16(m.state.qy, 'y'))
    ..u16(_u16(m.state.dir, 'dir'))
    ..u8(_u8(m.state.anim, 'anim'))
    ..u8(_u8(m.state.flags, 'flags'));
  final ref = m.profileRef;
  if (ref != null) w.u32(_u32(ref, 'profile_ref'));
  return w.done();
}

Uint8List encodeDespawn(WireDespawn m) => (_W()
      ..u8(WireType.despawn)
      ..u16(_u16(m.id, 'id')))
    .done();

/// Size of the fields a delta mask carries.
int deltaFieldSize(int mask) {
  var n = 0;
  if (mask & DeltaMask.pos != 0) n += 4;
  if (mask & DeltaMask.dir != 0) n += 2;
  if (mask & DeltaMask.anim != 0) n += 1;
  if (mask & DeltaMask.flags != 0) n += 1;
  if (mask & DeltaMask.z != 0) n += 2;
  return n;
}

int _req(int v) {
  _check(v >= 1 && v <= 0xFFFF, 'req is from 1 to 65535');
  return v;
}

String _building(String v) {
  _check(isBuildingId(v), 'a building id is 1 to 40 of A-Z a-z 0-9 - _');
  return v;
}

Uint8List encodeEnterBuilding(WireEnterBuilding m) {
  final id = utf8.encode(_building(m.building));
  return (_W()
        ..u8(WireType.enterBuilding)
        ..u16(_req(m.req))
        ..u8(id.length)
        ..bytes(id))
      .done();
}

Uint8List encodeExitBuilding(WireExitBuilding m) => (_W()
      ..u8(WireType.exitBuilding)
      ..u16(_req(m.req)))
    .done();

Uint8List encodeMoveRoom(WireMoveRoom m) => (_W()
      ..u8(WireType.moveRoom)
      ..u16(_req(m.req))
      ..u8(_u8(m.door, 'door')))
    .done();

Uint8List encodeTravel(WireTravel m) {
  final gate = utf8.encode(_building(m.gate));
  return (_W()
        ..u8(WireType.travel)
        ..u16(_req(m.req))
        ..u8(gate.length)
        ..bytes(gate))
      .done();
}

Uint8List encodeSwitchInstance(WireSwitchInstance m) => (_W()
      ..u8(WireType.switchInstance)
      ..u16(_req(m.req))
      ..u16(_u16(m.instance, 'instance')))
    .done();

/// Encodes a shard EVENT (for tests and tools: the kit only receives them).
Uint8List encodeEvent(WireEvent e) {
  final w = _W()..u8(WireType.event);
  void str(String v, int max, String what) {
    final b = utf8.encode(v);
    _check(b.length <= max, '$what is at most $max bytes');
    w
      ..u8(b.length)
      ..bytes(b);
  }

  switch (e) {
    case WireEnterOk():
      w
        ..u8(1)
        ..u16(e.req)
        ..u16(_u16(e.x, 'x'))
        ..u16(_u16(e.y, 'y'));
      str(_building(e.building), 40, 'building');
      str(e.role, maxRoleBytes, 'role');
      str(e.title, maxTitleBytes, 'title');
      final room = e.room;
      if (room != null) str(room.isEmpty ? '' : _building(room), 40, 'room');
    case WireExitOk():
      w
        ..u8(2)
        ..u16(e.req)
        ..u16(_u16(e.x, 'x'))
        ..u16(_u16(e.y, 'y'));
    case WireBuildingClosed():
      w
        ..u8(3)
        ..u16(e.req)
        ..u8(_u8(e.reason, 'reason'));
    case WireBuildingFull():
      w
        ..u8(4)
        ..u16(e.req)
        ..u16(_u16(e.capacity, 'capacity'));
    case WireTileFull():
      w
        ..u8(5)
        ..u16(e.req);
    case WireBusy():
      w
        ..u8(6)
        ..u16(e.req)
        ..u8(_u8(e.retryAfterSeconds, 'retry_after_s'));
    case WireNotInBuilding():
      w
        ..u8(7)
        ..u16(e.req);
    case WireZone():
      w
        ..u8(8)
        ..u16(0);
      str(e.building.isEmpty ? '' : _building(e.building), 40, 'building');
      final zroom = e.room;
      if (zroom != null) str(zroom.isEmpty ? '' : _building(zroom), 40, 'room');
    case WireVoiceUnavailable():
      w
        ..u8(9)
        ..u16(0);
    case WireRoomOk():
      w
        ..u8(10)
        ..u16(e.req)
        ..u16(_u16(e.x, 'x'))
        ..u16(_u16(e.y, 'y'));
      str(_building(e.room), 40, 'room');
      str(e.title, maxTitleBytes, 'title');
    case WireTravelOk():
      final city = utf8.encode(_building(e.city));
      final url = utf8.encode(e.wsUrl);
      final tok = utf8.encode(e.cityToken);
      _check(url.isNotEmpty && tok.isNotEmpty, 'ws_url and city_token are not empty');
      w
        ..u8(11)
        ..u16(e.req)
        ..u8(city.length)
        ..bytes(city)
        ..u16(_u16(url.length, 'url'))
        ..bytes(url)
        ..u16(_u16(tok.length, 'token'))
        ..bytes(tok)
        ..u32(_u32(e.mapVersion, 'map_version'));
    case WireInstance():
      w
        ..u8(12)
        ..u16(0)
        ..u16(_u16(e.instance, 'instance'))
        ..u16(_u16(e.ccu, 'ccu'))
        ..u16(_u16(e.cap, 'cap'));
    case WireUnknownEvent():
      throw const WireException('an unknown event cannot be encoded');
  }
  return w.done();
}

Uint8List encodeDelta(WireDelta m) {
  final w = _W()
    ..u8(WireType.delta)
    ..u32(_u32(m.tick, 'tick'))
    ..u16(_u16(m.entries.length, 'n'));
  for (final e in m.entries) {
    _check(e.mask & ~DeltaMask.known == 0, 'reserved mask bit');
    w
      ..u16(_u16(e.state.id, 'id'))
      ..u8(e.mask);
    if (e.mask & DeltaMask.pos != 0) {
      w
        ..u16(_u16(e.state.qx, 'x'))
        ..u16(_u16(e.state.qy, 'y'));
    }
    if (e.mask & DeltaMask.dir != 0) w.u16(_u16(e.state.dir, 'dir'));
    if (e.mask & DeltaMask.anim != 0) w.u8(_u8(e.state.anim, 'anim'));
    if (e.mask & DeltaMask.flags != 0) w.u8(_u8(e.state.flags, 'flags'));
    if (e.mask & DeltaMask.z != 0) w.u16(_u16(e.state.qz, 'z'));
  }
  return w.done();
}

// ── decoders ──

class _R {
  _R(this.b) : v = ByteData.sublistView(b);
  final Uint8List b;
  final ByteData v;
  int o = 0;
  int get left => b.length - o;
  void need(int n) {
    if (n < 0 || left < n) throw const WireException('message too short');
  }

  int u16At(int at) {
    o = at;
    return u16();
  }

  int u8() {
    need(1);
    return b[o++];
  }

  int u16() {
    need(2);
    final r = v.getUint16(o, Endian.little);
    o += 2;
    return r;
  }

  int u32() {
    need(4);
    final r = v.getUint32(o, Endian.little);
    o += 4;
    return r;
  }

  double f32() {
    need(4);
    final r = v.getFloat32(o, Endian.little);
    o += 4;
    return r;
  }

  Uint8List take(int n) {
    need(n);
    final r = Uint8List.sublistView(b, o, o + n);
    o += n;
    return r;
  }

  String str(int n) {
    final raw = take(n);
    try {
      return utf8.decode(raw);
    } on FormatException {
      throw const WireException('invalid utf-8');
    }
  }
}

void _type(Uint8List b, int t) {
  if (b.isEmpty) throw const WireException('message too short');
  if (b[0] != t) throw const WireException('unknown message type');
}

WireInput decodeInput(Dims d, Uint8List b) {
  if (b.length > maxInputBytes) throw const WireException('input too big');
  _type(b, WireType.input);
  final r = _R(b)..o = 1;
  final seq = r.u16();
  final t = r.u32();
  final x = r.u16();
  final y = r.u16();
  final z = d.z ? r.u16() : 0;
  final dir = r.u16();
  final flags = r.u8(), anim = r.u8(), param = r.u8();
  final ext = <InputExt>[];
  while (r.left > 0) {
    if (r.left < 2) throw const WireException('malformed ext');
    final et = r.u8();
    final l = r.u8();
    if (r.left < l) throw const WireException('malformed ext');
    ext.add(InputExt(et, List<int>.of(r.take(l))));
  }
  return WireInput(seq: seq, tClient: t, qx: x, qy: y, qz: z, dir: dir, flags: flags, anim: anim, param: param, ext: ext);
}

WireHello decodeHello(Uint8List b) {
  if (b.length > maxHelloBytes) throw const WireException('hello too big');
  _type(b, WireType.hello);
  final r = _R(b)..o = 1;
  final proto = r.u8(), caps = r.u8();
  final ver = r.str(r.u8());
  final has = r.u8();
  if (has > 1) throw const WireException('malformed hello');
  var lx = 0, ly = 0;
  if (has == 1) {
    lx = r.u16();
    ly = r.u16();
  }
  final tl = r.u16();
  if (tl == 0 || tl > maxTokenBytes || r.left != tl) throw const WireException('malformed token');
  return WireHello(proto: proto, caps: caps, clientVer: ver, hasLast: has == 1, lastX: lx, lastY: ly, cityToken: r.str(tl));
}

WireWelcome decodeWelcome(Uint8List b) {
  if (b.length != 2 + 2 + 1 + 4 + 4 + 1 + 2 + 2) throw const WireException('message too short');
  _type(b, WireType.welcome);
  final r = _R(b)..o = 1;
  final proto = r.u8();
  final self = r.u16();
  final hz = r.u8();
  final mv = r.u32();
  final world = r.f32();
  // the map side is a finite length above 0: NaN, an infinity, 0 and a negative number are not a size (a client that divides by it would draw nothing, or everything)
  if (!(world.isFinite && world > 0)) throw const WireException('bad world size');
  final dims = r.u8();
  return WireWelcome(proto: proto, selfId: self, tickHz: hz, mapVersion: mv, world: world, z: dims & 1 == 1, spawnX: r.u16(), spawnY: r.u16());
}

WireCorrect decodeCorrect(Uint8List b) {
  if (b.length != 8) throw const WireException('message too short');
  _type(b, WireType.correct);
  final r = _R(b)..o = 1;
  return WireCorrect(seq: r.u16(), x: r.u16(), y: r.u16(), reason: r.u8());
}

WireKick decodeKick(Uint8List b) {
  if (b.length != 2) throw const WireException('message too short');
  _type(b, WireType.kick);
  return WireKick(b[1]);
}

WireSpawn decodeSpawn(Uint8List b) {
  if (b.length < 8) throw const WireException('message too short');
  _type(b, WireType.spawn);
  final r = _R(b)..o = 1;
  final id = r.u16();
  final gen = r.u32();
  final n = r.u8();
  // two lengths and no other: n + 8 (an old shard, or a client that did not ask for it) and n + 12 (with `profile_ref u32` at the end)
  if (r.left != n + 8 && r.left != n + 12) throw const WireException('message too short');
  final withRef = r.left == n + 12;
  final pub = r.str(n);
  final x = r.u16(), y = r.u16(), dir = r.u16(), anim = r.u8(), flags = r.u8();
  final ref = withRef ? r.u32() : null;
  return WireSpawn(id: id, gen: gen, publicId: pub, state: WireEntityState(id: id, qx: x, qy: y, dir: dir, anim: anim, flags: flags), profileRef: ref);
}

WireDespawn decodeDespawn(Uint8List b) {
  if (b.length != 3) throw const WireException('message too short');
  _type(b, WireType.despawn);
  return WireDespawn(_R(b).u16At(1));
}

WireDelta decodeDelta(Uint8List b) {
  if (b.length < 7) throw const WireException('message too short');
  _type(b, WireType.delta);
  final r = _R(b)..o = 1;
  final tick = r.u32();
  final n = r.u16();
  final entries = <WireDeltaEntry>[];
  for (var i = 0; i < n; i++) {
    final id = r.u16();
    final mask = r.u8();
    if (mask & ~DeltaMask.known != 0) throw const WireException('reserved mask bit set');
    r.need(deltaFieldSize(mask));
    var qx = 0, qy = 0, qz = 0, dir = 0, anim = 0, flags = 0;
    if (mask & DeltaMask.pos != 0) {
      qx = r.u16();
      qy = r.u16();
    }
    if (mask & DeltaMask.dir != 0) dir = r.u16();
    if (mask & DeltaMask.anim != 0) anim = r.u8();
    if (mask & DeltaMask.flags != 0) flags = r.u8();
    if (mask & DeltaMask.z != 0) qz = r.u16();
    entries.add(WireDeltaEntry(WireEntityState(id: id, qx: qx, qy: qy, qz: qz, dir: dir, anim: anim, flags: flags), mask));
  }
  if (r.left != 0) throw const WireException('bytes after the last entry');
  return WireDelta(tick: tick, entries: entries);
}

Uint8List encodeVoicePlan(WireVoicePlan p) {
  final url = utf8.encode(p.url);
  _check(p.rooms.length <= 255, 'too many rooms');
  final w = _W()
    ..u8(WireType.voicePlan)
    ..u32(_u32(p.epoch, 'epoch'))
    ..u16(_u16(url.length, 'url'))
    ..bytes(url)
    ..u8(p.rooms.length);
  void id(String v) {
    final b = utf8.encode(v);
    _check(b.length <= 255, 'id too long');
    w
      ..u8(b.length)
      ..bytes(b);
  }

  for (final r in p.rooms) {
    final tok = utf8.encode(r.token);
    _check(r.subscribe.length <= 255, 'too many subscriptions');
    w.u8((r.primary ? 1 : 0) | (r.publish ? 2 : 0) | (r.open ? 4 : 0));
    id(r.name);
    w
      ..u16(_u16(tok.length, 'token'))
      ..bytes(tok)
      ..u8(r.subscribe.length);
    r.subscribe.forEach(id);
  }
  w.u16(_u16(p.allowFrom.length, 'allow_from'));
  p.allowFrom.forEach(id);
  return w.done();
}

WireVoicePlan decodeVoicePlan(Uint8List b) {
  _type(b, WireType.voicePlan);
  final r = _R(b)..o = 1;
  final epoch = r.u32();
  final url = r.str(r.u16());
  final n = r.u8();
  String id() => r.str(r.u8());
  final rooms = <WireVoiceRoom>[];
  for (var i = 0; i < n; i++) {
    final f = r.u8();
    final name = id();
    final token = r.str(r.u16());
    final ns = r.u8();
    final sub = <String>[for (var j = 0; j < ns; j++) id()];
    rooms.add(WireVoiceRoom(name: name, primary: f & 1 != 0, publish: f & 2 != 0, open: f & 4 != 0, token: token, subscribe: sub));
  }
  final na = r.u16();
  final allow = <String>[for (var i = 0; i < na; i++) id()];
  if (r.left != 0) throw const WireException('bytes after the plan');
  // `open` (everybody in the room hears everybody) is only for a building's room, and then it is the only room of the plan, with no subscribe and no
  // allow_from. A plan that asks for it anywhere else is refused AS A WHOLE: no mistake and no forged plan may open a microphone to a street.
  for (final room in rooms) {
    if (room.open && (rooms.length != 1 || !isBuildingRoomName(room.name) || room.subscribe.isNotEmpty || allow.isNotEmpty)) {
      throw const WireException('open is only for a building room that is the only room, without subscribe and allow_from');
    }
  }
  return WireVoicePlan(epoch: epoch, url: url, rooms: rooms, allowFrom: allow);
}

final _badTextRe = RegExp('[\u0000-\u001F\u007F-\u009F\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069\u2028\u2029\uFEFF]');

/// A text from the owner's server, as the kit shows it: whatever control and bidi characters got through are removed (the engine cleans them first).
String cleanShownText(String s) => s.replaceAll(_badTextRe, '').trim();

/// Decodes an EVENT. An unknown code is a [WireUnknownEvent] (ignored); a KNOWN code whose body is cut short, has bytes left over, or breaks a limit
/// (a building id that is not 1 to 40 of A-Z a-z 0-9 - _, a role over 32 bytes, a title over 80 bytes) throws [WireException]: the kit drops it.
WireEvent decodeEvent(Uint8List b) {
  if (b.length < 4) throw const WireException('message too short');
  _type(b, WireType.event);
  final code = b[1];
  final r = _R(b)..o = 2;
  final req = r.u16();
  String text(int max, String what) {
    final n = r.u8();
    if (n > max) throw WireException('$what is longer than $max bytes');
    return r.str(n);
  }

  String id({required bool allowEmpty}) {
    final v = text(40, 'building');
    if (v.isEmpty ? !allowEmpty : !isBuildingId(v)) throw const WireException('a building id is 1 to 40 of A-Z a-z 0-9 - _');
    return v;
  }

  late final WireEvent ev;
  switch (code) {
    case 1:
      final x = r.u16(), y = r.u16();
      final building = id(allowEmpty: false);
      final role = cleanShownText(text(maxRoleBytes, 'role'));
      final title = cleanShownText(text(maxTitleBytes, 'title'));
      // a client with caps bit4 is sent the room the player appears in after the title; the old form ends at the title (both lengths are valid, no other)
      final room = r.left > 0 ? id(allowEmpty: true) : null;
      ev = WireEnterOk(req: req, x: x, y: y, building: building, role: role, title: title, room: room);
    case 2:
      ev = WireExitOk(req: req, x: r.u16(), y: r.u16());
    case 3:
      ev = WireBuildingClosed(req: req, reason: r.u8());
    case 4:
      ev = WireBuildingFull(req: req, capacity: r.u16());
    case 5:
      ev = WireTileFull(req);
    case 6:
      ev = WireBusy(req: req, retryAfterSeconds: r.u8());
    case 7:
      ev = WireNotInBuilding(req);
    case 8:
      final building = id(allowEmpty: true);
      final zroom = r.left > 0 ? id(allowEmpty: true) : null;
      ev = WireZone(building: building, room: zroom);
    case 9:
      ev = const WireVoiceUnavailable();
    case 10:
      final x = r.u16(), y = r.u16();
      final room = id(allowEmpty: false);
      final title = cleanShownText(text(maxTitleBytes, 'title'));
      ev = WireRoomOk(req: req, x: x, y: y, room: room, title: title);
    case 11:
      final city = id(allowEmpty: false);
      final url = r.str(r.u16());
      final tl = r.u16();
      final token = r.str(tl);
      if (url.isEmpty || token.isEmpty) throw const WireException('travel without a url or a token');
      ev = WireTravelOk(req: req, city: city, wsUrl: url, cityToken: token, mapVersion: r.u32());
    case 12:
      ev = WireInstance(instance: r.u16(), ccu: r.u16(), cap: r.u16());
    default:
      return WireUnknownEvent(code, req); // the rest of the bytes are not read
  }
  if (r.left != 0) throw const WireException('bytes after the event');
  return ev;
}

/// Decodes one shard message. An unknown type is an [UnknownMessage], which the caller
/// ignores; VOICE_PLAN is decoded like the rest; a known type that does not parse throws [WireException] (the caller drops that message).
Object decodeServerMessage(Uint8List b) {
  if (b.isEmpty) throw const WireException('message too short');
  switch (b[0]) {
    case WireType.delta:
      return decodeDelta(b);
    case WireType.welcome:
      return decodeWelcome(b);
    case WireType.correct:
      return decodeCorrect(b);
    case WireType.kick:
      return decodeKick(b);
    case WireType.spawn:
      return decodeSpawn(b);
    case WireType.despawn:
      return decodeDespawn(b);
    case WireType.voicePlan:
      return decodeVoicePlan(b);
    case WireType.event:
      return decodeEvent(b);
    default:
      return UnknownMessage(b[0]);
  }
}

// ── client to shard messages of rooms, travel and instances (decoded by tests and tools; the shard's own decoder is Go) ──

int _reqOf(_R r) {
  final req = r.u16();
  if (req == 0) throw const WireException('req is never 0');
  return req;
}

WireMoveRoom decodeMoveRoom(Uint8List b) {
  if (b.length != 4) throw const WireException('message too short');
  _type(b, WireType.moveRoom);
  final r = _R(b)..o = 1;
  return WireMoveRoom(req: _reqOf(r), door: r.u8());
}

WireTravel decodeTravel(Uint8List b) {
  _type(b, WireType.travel);
  final r = _R(b)..o = 1;
  final req = _reqOf(r);
  final gate = r.str(r.u8());
  if (!isBuildingId(gate) || r.left != 0) throw const WireException('malformed travel');
  return WireTravel(req: req, gate: gate);
}

WireSwitchInstance decodeSwitchInstance(Uint8List b) {
  if (b.length != 5) throw const WireException('message too short');
  _type(b, WireType.switchInstance);
  final r = _R(b)..o = 1;
  return WireSwitchInstance(req: _reqOf(r), instance: r.u16());
}
