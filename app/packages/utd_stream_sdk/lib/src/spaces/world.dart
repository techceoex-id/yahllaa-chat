import 'dart:async';

import 'wire.dart';

/// One entity around the user, as the app draws it. Positions are in metres (the shard quantises them over the map side). `dir`, `anim` and
/// `flags` are the raw values the shard carries: they are not interpolated, the newer snapshot's wins. Bit 1 of `flags` is the engine's ([isViaWindow]); the other bits are yours to define.
class CityEntity {
  const CityEntity(
      {required this.id, required this.publicId, required this.gen, required this.x, required this.y, this.z = 0, this.dir = 0, this.anim = 0, this.flags = 0, this.profileRef = 0});

  /// The id inside this shard: small, and reused for another player after a DESPAWN (see [gen]).
  final int id;

  /// The pseudonym of the session (never the identity of the user).
  final String publicId;

  /// Changes when the same [id] now belongs to somebody else.
  final int gen;
  final double x, y, z;
  final int dir, anim, flags;

  /// The avatar of this player in YOUR avatar catalogue (the index your server gave at `city/join`, 0 to 65535; on the wire any u32 is accepted): not a user id, and it means
  /// nothing to the city. 0 = none: draw the default avatar (also what an old shard, which does not send it, gives). Never use it for a permission.
  final int profileRef;

  /// True when this person stands in the street and is seen through an open window of the room the user is in (bit 1 of [flags], [EntityFlags.viaWindow]):
  /// draw them OUTSIDE the room, on the street side of the window. Never true unless the client was built with `windows: true`. When the window closes, or the
  /// person leaves the cone, the shard sends a DESPAWN.
  bool get isViaWindow => (flags & EntityFlags.viaWindow) != 0;

  CityEntity copyWith({double? x, double? y, double? z, int? dir, int? anim, int? flags}) =>
      CityEntity(
          id: id,
          publicId: publicId,
          gen: gen,
          x: x ?? this.x,
          y: y ?? this.y,
          z: z ?? this.z,
          dir: dir ?? this.dir,
          anim: anim ?? this.anim,
          flags: flags ?? this.flags,
          profileRef: profileRef);

  @override
  String toString() => 'CityEntity($id $publicId @ ${x.toStringAsFixed(1)},${y.toStringAsFixed(1)})';
}

class _Snap {
  _Snap(this.at, this.x, this.y, this.z, this.dir, this.anim, this.flags);

  /// Server time of the snapshot, ms (tick * 1000 / tickHz).
  double at;
  final double x, y, z;
  final int dir, anim, flags;
}

class _Tracked {
  _Tracked(this.id, this.publicId, this.gen, this.profileRef);
  final int id;
  final int profileRef;
  final String publicId;
  final int gen;
  final List<_Snap> snaps = [];
}

/// The entities around the user and their interpolation. Every snapshot is stamped with the SERVER time of its tick; the world renders
/// [delay] (120 ms) behind the newest server time it has heard of, so there are normally two snapshots to blend between. [now] is the local
/// clock (injected: a test drives it).
class CityWorld {
  CityWorld({required this.now, this.delay = const Duration(milliseconds: 120), this.maxBuffer = 12});

  final Duration Function() now;
  final Duration delay;
  final int maxBuffer;

  Dims _dims = const Dims(world: 1);
  int _tickHz = 10;
  final Map<int, _Tracked> _byId = {};
  final _updates = StreamController<CityEntity>.broadcast();
  final _gone = StreamController<int>.broadcast();

  /// Server time minus local time, ms: updated as snapshots arrive (the clock of the shard is not ours).
  double? _offset;

  /// Every spawn and every change that arrives (the authoritative state, not interpolated). Draw from [sample] at your frame rate.
  Stream<CityEntity> get updates => _updates.stream;

  /// The id of an entity that left the view.
  Stream<int> get despawned => _gone.stream;

  int get count => _byId.length;

  /// Called when a WELCOME arrives (a new connection): the world starts empty again.
  void reset(Dims dims, int tickHz) {
    _dims = dims;
    _tickHz = tickHz <= 0 ? 10 : tickHz;
    _byId.clear();
    _offset = null;
    _newest = null;
  }

  double _serverMs(int tick) => tick * 1000.0 / _tickHz;
  double _localMs() => now().inMicroseconds / 1000.0;

  void _syncClock(double serverMs) {
    final sample = serverMs - _localMs();
    // The newest server time we have heard of, kept to the smallest offset seen recently: a late packet must not push the clock back.
    // Adopt a smaller offset at once (we were ahead), and drift up slowly (the shard's clock runs a little faster than ours).
    final o = _offset;
    if (o == null || sample < o) {
      _offset = sample;
    } else {
      _offset = o + (sample - o) * 0.05;
    }
  }

  /// The newest server time heard of (a SPAWN carries no tick: it is stamped with this).
  double? _newest;

  void applySpawn(WireSpawn s) {
    // A SPAWN carries no tick. It is stamped with the newest server time known; before any DELTA it waits (-1) and takes the time of one tick
    // before the first DELTA that follows, so the entity moves from where it appeared to where the shard puts it next.
    final at = _newest ?? -1;
    final t = _Tracked(s.id, s.publicId, s.gen, s.profileRef ?? 0);
    _byId[s.id] = t;
    _push(t, at, s.state.qx, s.state.qy, s.state.qz, s.state.dir, s.state.anim, s.state.flags);
    _updates.add(_entityOf(t, t.snaps.last));
  }

  /// A DESPAWN: drop everything known about the id.
  void applyDespawn(int id) {
    if (_byId.remove(id) != null) _gone.add(id);
  }

  /// A DELTA. An entry for an id that was never spawned is ignored (the SPAWN comes first; a dropped frame is followed by a new SPAWN).
  void applyDelta(WireDelta d) {
    final at = _serverMs(d.tick);
    if (_newest == null || at > _newest!) _newest = at;
    _syncClock(at);
    for (final t in _byId.values) {
      if (t.snaps.length == 1 && t.snaps.first.at < 0) t.snaps.first.at = at - 1000.0 / _tickHz;
    }
    for (final e in d.entries) {
      final t = _byId[e.state.id];
      if (t == null) continue;
      final last = t.snaps.last;
      final m = e.mask;
      _push(
        t,
        at,
        m & DeltaMask.pos != 0 ? e.state.qx : _q(last.x),
        m & DeltaMask.pos != 0 ? e.state.qy : _q(last.y),
        m & DeltaMask.z != 0 ? e.state.qz : _q(last.z),
        m & DeltaMask.dir != 0 ? e.state.dir : last.dir,
        m & DeltaMask.anim != 0 ? e.state.anim : last.anim,
        m & DeltaMask.flags != 0 ? e.state.flags : last.flags,
      );
      _updates.add(_entityOf(t, t.snaps.last));
    }
  }

  int _q(double metres) => _dims.quant(metres);

  void _push(_Tracked t, double at, int qx, int qy, int qz, int dir, int anim, int flags) {
    final s = _Snap(at, _dims.unquant(qx), _dims.unquant(qy), _dims.z ? _dims.unquant(qz) : 0, dir, anim, flags);
    // keep the list ordered by server time (a reordered snapshot goes where it belongs; a repeated time replaces)
    var i = t.snaps.length;
    while (i > 0 && t.snaps[i - 1].at > at) {
      i--;
    }
    if (i > 0 && t.snaps[i - 1].at == at) {
      t.snaps[i - 1] = s;
    } else {
      t.snaps.insert(i, s);
    }
    while (t.snaps.length > maxBuffer) {
      t.snaps.removeAt(0);
    }
  }

  CityEntity _entityOf(_Tracked t, _Snap s) =>
      CityEntity(id: t.id, publicId: t.publicId, gen: t.gen, x: s.x, y: s.y, z: s.z, dir: s.dir, anim: s.anim, flags: s.flags, profileRef: t.profileRef);

  /// The server time being drawn now: [delay] behind the newest we know, by the local clock.
  double? get renderServerMs {
    final o = _offset;
    if (o == null) return null;
    return _localMs() + o - delay.inMicroseconds / 1000.0;
  }

  /// Every entity at the render time, interpolated between the two snapshots around it. Before the first snapshot of an entity it is not
  /// returned; after the last one it stays where it was (no extrapolation: a player who stopped sending is not guessed forward).
  List<CityEntity> sample() {
    final r = renderServerMs;
    if (r == null) return [for (final t in _byId.values) if (t.snaps.isNotEmpty) _entityOf(t, t.snaps.last)];
    final out = <CityEntity>[];
    for (final t in _byId.values) {
      final e = _at(t, r);
      if (e != null) out.add(e);
    }
    return out;
  }

  CityEntity? entityAt(int id) {
    final t = _byId[id];
    if (t == null || t.snaps.isEmpty) return null;
    final r = renderServerMs;
    return r == null ? _entityOf(t, t.snaps.last) : _at(t, r);
  }

  CityEntity? _at(_Tracked t, double r) {
    final s = t.snaps;
    if (s.isEmpty) return null;
    if (r <= s.first.at) return _entityOf(t, s.first);
    if (r >= s.last.at) return _entityOf(t, s.last);
    var i = 1;
    while (s[i].at < r) {
      i++;
    }
    final a = s[i - 1], b = s[i];
    final k = (r - a.at) / (b.at - a.at);
    return CityEntity(
      id: t.id,
      publicId: t.publicId,
      gen: t.gen,
      x: a.x + (b.x - a.x) * k,
      y: a.y + (b.y - a.y) * k,
      z: a.z + (b.z - a.z) * k,
      dir: b.dir,
      anim: b.anim,
      flags: b.flags,
      profileRef: t.profileRef,
    );
  }

  Future<void> dispose() async {
    await _updates.close();
    await _gone.close();
  }
}
