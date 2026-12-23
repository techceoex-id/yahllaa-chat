import 'parsing.dart';

/// State of a single seat in an `audio_room`.
///
/// Tolerant of **both** engine shapes:
/// - data-channel `_seat_update` / room-metadata `_seats`:
///   `{ "index": 0, "identity": "host", "locked": false, "reserved_for": "host" }`
/// - REST `GET /seats`:
///   `{ "seat_index": 0, "occupant_identity": "host", "locked": 0, "reserved_for": "host" }`
class UTDSeat {
  const UTDSeat({
    required this.index,
    this.identity,
    this.name,
    this.locked = false,
    this.muted = false,
    this.reservedFor,
    this.attributes = const {},
  });

  /// Zero-based seat index (seat 0 is conventionally the host seat).
  final int index;

  /// Identity occupying the seat, or null when empty.
  final String? identity;

  /// Display name of the occupant, when the engine enriched it.
  final String? name;

  /// Whether an admin has locked the seat (no one may take it).
  final bool locked;

  /// Whether the occupant's mic is force-muted (the host or an admin muted the seat): the engine's `admin_muted` flag of the seat, or
  /// an `is_muted` / `muted` field when an engine sends one. A user who muted himself is not force-muted.
  final bool muted;

  /// Identity this seat is reserved for (e.g. the host), or null. A reserved
  /// seat can only be taken by its reserved identity and cannot be kicked/locked.
  final String? reservedFor;

  /// Custom occupant attributes the engine attached (whatever the app published, e.g. an avatar or a frame).
  final Map<String, String> attributes;

  /// Whether the seat is free to take (empty and unlocked).
  bool get isEmpty => identity == null && !locked;

  /// Whether the seat currently has an occupant.
  bool get isOccupied => identity != null;

  /// Whether the seat is reserved for a specific identity.
  bool get isReserved => reservedFor != null;

  /// Copy with selected fields replaced. Nullable fields use a function wrapper
  /// so `null` can be set explicitly (distinct from "leave unchanged").
  UTDSeat copyWith({
    int? index,
    String? Function()? identity,
    String? Function()? name,
    bool? locked,
    bool? muted,
    String? Function()? reservedFor,
    Map<String, String>? attributes,
  }) => UTDSeat(
    index: index ?? this.index,
    identity: identity != null ? identity() : this.identity,
    name: name != null ? name() : this.name,
    locked: locked ?? this.locked,
    muted: muted ?? this.muted,
    reservedFor: reservedFor != null ? reservedFor() : this.reservedFor,
    attributes: attributes ?? this.attributes,
  );

  factory UTDSeat.fromJson(Map<String, dynamic> j) {
    final rawAttrs = j['attributes'];
    final attrs = <String, String>{};
    if (rawAttrs is Map) {
      for (final e in rawAttrs.entries) {
        if (e.value != null) attrs[e.key.toString()] = e.value.toString();
      }
    }
    final name = stringOrNull(j['name']);
    if (name != null) attrs.putIfAbsent('name', () => name);

    return UTDSeat(
      index: intFromJson(j['seat_index'] ?? j['index']) ?? 0,
      identity: stringOrNull(j['occupant_identity'] ?? j['identity']),
      name: name,
      locked: boolFromJson(j['locked']),
      muted: boolFromJson(j['is_muted'] ?? j['muted']) || boolFromJson(j['admin_muted']),
      reservedFor: stringOrNull(j['reserved_for']),
      attributes: attrs,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is UTDSeat &&
      other.index == index &&
      other.identity == identity &&
      other.name == name &&
      other.locked == locked &&
      other.muted == muted &&
      other.reservedFor == reservedFor;

  @override
  int get hashCode => Object.hash(index, identity, name, locked, muted, reservedFor);
}

/// A pending request to speak (raise-hand) in an `audio_room`.
class UTDSpeakerRequest {
  const UTDSpeakerRequest({required this.id, required this.identity, this.createdAt});

  /// Server-assigned request id, used to approve/reject it.
  final int id;

  /// Identity that asked to speak.
  final String identity;

  /// When the request was created (ISO-8601 string), when provided.
  final String? createdAt;

  factory UTDSpeakerRequest.fromJson(Map<String, dynamic> j) => UTDSpeakerRequest(
    id: intFromJson(j['id']) ?? 0,
    identity: (j['identity'] ?? '') as String,
    createdAt: stringOrNull(j['created_at']),
  );

  @override
  bool operator ==(Object other) => other is UTDSpeakerRequest && other.id == id && other.identity == identity;

  @override
  int get hashCode => Object.hash(id, identity);
}

/// The full seat grid of an `audio_room`: the seats, the mode, and any pending
/// speaker requests.
///
/// Tolerant of both the REST `GET /seats` shape (`seat_count`/`seat_mode`) and
/// the data-channel/metadata shape (`count`/`mode`).
class UTDSeatGrid {
  const UTDSeatGrid({
    required this.seatCount,
    required this.seatMode,
    this.modeId,
    this.seats = const [],
    this.requests = const [],
    this.rev,
    this.roomEpoch,
  });

  /// Number of seats in the grid.
  final int seatCount;

  /// Seat mode — `'free'` (anyone takes an open seat) or `'request'` (host
  /// approves) — defaults to `'free'`.
  final String seatMode;

  /// Optional named seat layout id (`mode_id`).
  final String? modeId;

  /// The seats, ordered by [UTDSeat.index].
  final List<UTDSeat> seats;

  /// Pending speaker requests (request mode).
  final List<UTDSpeakerRequest> requests;

  /// The engine's monotonic revision of this snapshot, or null (an engine that predates it).
  final int? rev;

  /// Which OPENING of the room this snapshot belongs to (`room_epoch`): it changes when a room is closed and opened again
  /// under the same name. Null from an engine that does not send it.
  final int? roomEpoch;

  /// An empty grid (no seats configured).
  const UTDSeatGrid.empty()
    : seatCount = 0,
      seatMode = 'free',
      modeId = null,
      seats = const [],
      requests = const [],
      rev = null,
      roomEpoch = null;

  /// This grid with exactly [count] seats: the first ones kept, new ones empty, the extra ones cut. A change of seat mode announces
  /// the new count before the grid that carries its seats, and in between the list must already have the length the count says.
  UTDSeatGrid withSeatCount(int count) {
    if (count <= 0 || (seats.length == count && seatCount == count)) return this;
    final resized = List<UTDSeat>.generate(count, (i) => i < seats.length ? seats[i] : UTDSeat(index: i), growable: false);
    return UTDSeatGrid(seatCount: count, seatMode: seatMode, modeId: modeId, seats: resized, requests: requests, rev: rev, roomEpoch: roomEpoch);
  }

  /// The seat occupied by [identity], or null if not seated.
  UTDSeat? seatOf(String identity) {
    for (final s in seats) {
      if (s.identity == identity) return s;
    }
    return null;
  }

  factory UTDSeatGrid.fromJson(Map<String, dynamic> j) {
    final seats =
        (j['seats'] as List?)
            ?.map((s) => UTDSeat.fromJson((s as Map).cast<String, dynamic>()))
            .toList(growable: false) ??
        const <UTDSeat>[];
    final requests =
        (j['requests'] as List?)
            ?.map((r) => UTDSpeakerRequest.fromJson((r as Map).cast<String, dynamic>()))
            .toList(growable: false) ??
        const <UTDSpeakerRequest>[];
    return UTDSeatGrid(
      seatCount: intFromJson(j['seat_count'] ?? j['count']) ?? seats.length,
      seatMode: (j['seat_mode'] ?? j['mode'] ?? 'free') as String,
      modeId: stringOrNull(j['mode_id']),
      seats: seats,
      requests: requests,
      rev: intFromJson(j['rev']),
      roomEpoch: intFromJson(j['room_epoch']),
    );
  }
}
