import 'dart:async';

import '../core/server_owned_attributes.dart' show utdIntegrationError;
import '../video/video_options.dart';
import 'pk_battle_model.dart';
import 'pk_controller.dart';

/// A track of the HOME room (this host's own camera or microphone), as the publisher needs to see it.
abstract class UTDPkHomeMedia {
  /// Identity of the NATIVE track behind it. A restart of the home track (a camera turned on again, a flip) gives a new one; the copy in the opponent's room must follow.
  Object get handle;

  /// Switched off: its native handle is stopped, and wrapping it would give the opponent's room a publication fed by a dead handle.
  bool get muted;

  /// The height the camera really captures, or null (a microphone, or unknown). The copy goes one tier below THIS when the room has no video options.
  int? get captureHeight;
}

/// A copy published in the opponent's room.
abstract class UTDPkPublished {
  /// The native handle this copy was made from.
  Object get handle;

  /// The id the media server gave the copy (used to remove it).
  String? get sid;
}

/// The second room, once it is open. Everything published in it is a COPY of a home track that shares its native handle: closing or removing it must never stop the handle.
abstract class UTDPkCrossSession {
  /// Publishes a copy of the home camera at [tier].
  Future<UTDPkPublished> publishVideo(UTDPkHomeMedia source, UTDStreamVideoQuality tier);

  /// Publishes a copy of the home microphone.
  Future<UTDPkPublished> publishAudio(UTDPkHomeMedia source);

  /// Removes a copy (the media server renegotiates). The home track is untouched.
  Future<void> unpublish(UTDPkPublished published);

  /// Disconnects and disposes the second room. The home tracks are untouched.
  Future<void> close();
}

enum UTDPkHomeKind { camera, microphone }

/// Something happened to one of THIS host's own tracks in the home room: a camera or microphone was published, or turned on again.
class UTDPkHomeEvent {
  const UTDPkHomeEvent(this.kind, {this.muted = false});
  final UTDPkHomeKind kind;

  /// The track was switched off (not on): the copy in the opponent's room is removed.
  final bool muted;
}

/// What the publisher needs from the media client. [UTDPkMediaClientBackend] is the real one; a test gives a fake, so the rules below are tested without a device.
abstract class UTDPkMediaBackend {
  /// Opens the opponent's room with [cross], PUBLISH-ONLY: it must not subscribe to anything (the host already receives the opponent in the home room, and a second copy of the same voice
  /// arrives late and is heard as echo). Throws when no session came up.
  Future<UTDPkCrossSession> connect(UTDPkCrossRoom cross);

  /// The home camera, or null when the host has none.
  UTDPkHomeMedia? get homeCamera;

  /// The home microphone, or null.
  UTDPkHomeMedia? get homeMicrophone;

  /// Events of the host's own tracks in the home room.
  Stream<UTDPkHomeEvent> get homeEvents;
}

/// Publishes this host's camera and microphone into the OPPONENT's room for the length of a battle, so both audiences see both hosts as ordinary tracks.
///
/// The rules (each one is a bug that was found on real devices of the live kit, and each one is a test):
///  * The camera is optional, the connection is not: a host whose camera is off still sends his voice.
///  * A track that is switched off is not wrapped (it is a dead handle); it is published when it comes back.
///  * One track that fails to publish never costs the other, or the session; the failure is told in a release build.
///  * When a home track restarts (a new native handle), the copy is replaced; when the handle is the same, nothing happens.
///  * The camera copy goes ONE tier lower than the home tier: a battle doubles the uplink of the host.
///  * Stopping removes the copies and closes the second room, and never stops a home track.
class UTDPkMediaPublisher implements UTDPkCrossPublisher {
  UTDPkMediaPublisher({required UTDPkMediaBackend backend, UTDVideoOptions? videoOptions})
      : _backend = backend,
        _videoOptions = videoOptions;

  final UTDPkMediaBackend _backend;
  final UTDVideoOptions? _videoOptions;

  UTDPkCrossSession? _session;
  String? _battleId;
  UTDPkPublished? _video;
  UTDPkPublished? _audio;
  StreamSubscription<UTDPkHomeEvent>? _sub;
  Future<void> _queue = Future<void>.value();

  /// Changes at every start and stop: an operation that was waiting for the second room checks that it is still the current one.
  int _epoch = 0;

  @override
  bool get isActive => _session != null;

  @override
  String? get battleId => _battleId;

  @override
  Future<void> start(UTDPkCrossRoom cross, String battleId) async {
    if (_session != null) return;
    final epoch = ++_epoch;
    final UTDPkCrossSession session;
    try {
      session = await _backend.connect(cross);
    } catch (e) {
      // No session came up: nothing to salvage. Release-visible on purpose: from the outside this looks like a battle that ends a second after it began, on both sides.
      utdIntegrationError('[UTDPkMediaPublisher] the connect to the opponent room failed: $e');
      return;
    }
    if (epoch != _epoch) {
      // stopped while the room was being opened: release it, keep the home tracks
      await _closeQuietly(session);
      return;
    }
    // The session is live from here: a failure of one track below never takes it down.
    _session = session;
    _battleId = battleId;
    _sub = _backend.homeEvents.listen((e) => _enqueue(() => _onHomeEvent(e, epoch)));
    await _publishVideoIfCapturing(session);
    await _publishAudioIfCapturing(session);
  }

  /// The tier of the copy of the camera: ONE below the tier the host really sends. That is the tier of the room's video options when it has them; else the tier of what the camera captures; else what
  /// `auto` gives on this device. Never below the lowest.
  UTDStreamVideoQuality _copyTier(UTDPkHomeMedia camera) {
    final o = _videoOptions;
    if (o != null) return o.lower;
    final h = camera.captureHeight;
    if (h != null) {
      final actual = h >= 1080
          ? UTDStreamVideoQuality.fullHd
          : h >= 720
              ? UTDStreamVideoQuality.hd
              : h >= 540
                  ? UTDStreamVideoQuality.sd
                  : UTDStreamVideoQuality.low;
      return UTDVideoOptions(quality: actual).lower;
    }
    return UTDVideoOptions().lower;
  }

  Future<void> _publishVideoIfCapturing(UTDPkCrossSession session) async {
    final home = _backend.homeCamera;
    if (home == null || home.muted) return;
    try {
      _video = await session.publishVideo(home, _copyTier(home));
    } catch (e) {
      utdIntegrationError('[UTDPkMediaPublisher] the camera could not be published in the opponent room: $e (video deferred)');
    }
  }

  Future<void> _publishAudioIfCapturing(UTDPkCrossSession session) async {
    final home = _backend.homeMicrophone;
    if (home == null || home.muted) return;
    try {
      _audio = await session.publishAudio(home);
    } catch (e) {
      utdIntegrationError('[UTDPkMediaPublisher] the microphone could not be published in the opponent room: $e (audio deferred)');
    }
  }

  void _enqueue(Future<void> Function() op) {
    _queue = _queue.then((_) => op()).catchError((Object e) {
      utdIntegrationError('[UTDPkMediaPublisher] re-publish failed: $e');
    });
  }

  Future<void> _onHomeEvent(UTDPkHomeEvent e, int epoch) async {
    final session = _session;
    if (session == null || epoch != _epoch) return;
    if (e.kind == UTDPkHomeKind.camera) {
      final home = _backend.homeCamera;
      if (e.muted || home == null || home.muted) {
        // switched off: the copy would be a frozen frame (or a dead handle) in the opponent's room: take it down; it comes back when the camera does
        await _removeCopy(session, video: true);
        return;
      }
      final stale = _video;
      if (stale != null && identical(stale.handle, home.handle)) return; // the copy is still on the live handle
      try {
        if (stale != null) await session.unpublish(stale);
        _video = null;
        _video = await session.publishVideo(home, _copyTier(home));
      } catch (err) {
        utdIntegrationError('[UTDPkMediaPublisher] the camera re-publish failed: $err');
      }
    } else {
      final home = _backend.homeMicrophone;
      if (e.muted || home == null || home.muted) {
        await _removeCopy(session, video: false);
        return;
      }
      final stale = _audio;
      if (stale != null && identical(stale.handle, home.handle)) return;
      try {
        if (stale != null) await session.unpublish(stale);
        _audio = null;
        _audio = await session.publishAudio(home);
      } catch (err) {
        utdIntegrationError('[UTDPkMediaPublisher] the microphone re-publish failed: $err');
      }
    }
  }

  Future<void> _removeCopy(UTDPkCrossSession session, {required bool video}) async {
    final copy = video ? _video : _audio;
    if (copy == null) return;
    if (video) {
      _video = null;
    } else {
      _audio = null;
    }
    try {
      await session.unpublish(copy);
    } catch (err) {
      utdIntegrationError('[UTDPkMediaPublisher] the ${video ? 'camera' : 'microphone'} copy could not be removed from the opponent room: $err');
    }
  }

  @override
  Future<void> stop() async {
    _epoch++;
    final session = _session;
    final video = _video;
    final audio = _audio;
    _session = null;
    _battleId = null;
    _video = null;
    _audio = null;
    final sub = _sub;
    _sub = null;
    await sub?.cancel();
    if (session == null) return;
    for (final copy in [video, audio]) {
      if (copy == null) continue;
      try {
        await session.unpublish(copy);
      } catch (_) {
        // non-fatal: closing the room removes it anyway
      }
    }
    await _closeQuietly(session);
  }

  Future<void> _closeQuietly(UTDPkCrossSession session) async {
    try {
      await session.close();
    } catch (_) {}
  }
}
