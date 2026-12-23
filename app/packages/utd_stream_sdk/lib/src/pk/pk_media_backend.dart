import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:utd_media_client/utd_media_client.dart';

import '../core/connection_state.dart';
import '../core/utd_room.dart';
import '../video/video_options.dart';
import 'pk_battle_model.dart';
import 'pk_cross_publisher.dart';

// NOT TRIED ON A DEVICE. This file is the thin join between the rules of [UTDPkMediaPublisher] (tested on a fake backend) and the real media client. What it does with the native camera and
// microphone handles (one handle in two rooms, `markDetached` so that closing the second room never stops the home camera, the copy that follows a restarted track) can only be seen on a phone:
// doc/live-pk.md says what to measure. It is written against utd_media_client 2.12.0, read again for 2.12.1 (the test `pk_media_member_test.dart` fails when that version, or `markDetached`, changes).

class _HomeVideo implements UTDPkHomeMedia {
  _HomeVideo(this.track);
  final LocalVideoTrack track;
  @override
  Object get handle => track.mediaStreamTrack;
  @override
  bool get muted => track.muted;
  @override
  int? get captureHeight => track.currentOptions.params.dimensions.height;
}

class _HomeAudio implements UTDPkHomeMedia {
  _HomeAudio(this.track);
  final LocalAudioTrack track;
  @override
  Object get handle => track.mediaStreamTrack;
  @override
  bool get muted => track.muted;
  @override
  int? get captureHeight => null;
}

class _Copy implements UTDPkPublished {
  _Copy(this.handle, this.track);
  @override
  final Object handle;
  final LocalTrack track;
  @override
  String? get sid => track.sid;
}

class _Session implements UTDPkCrossSession {
  _Session(this.room);
  final Room room;

  @override
  Future<UTDPkPublished> publishVideo(UTDPkHomeMedia source, UTDStreamVideoQuality tier) async {
    final home = (source as _HomeVideo).track;
    // The copy shares the NATIVE handle of the home camera (a phone opens its camera once). `markDetached` makes its stop/dispose skip the native teardown.
    // ignore: invalid_use_of_internal_member
    final copy = LocalVideoTrack(TrackSource.camera, home.mediaStream, home.mediaStreamTrack, home.currentOptions);
    // ignore: invalid_use_of_internal_member
    copy.markDetached();
    final options = UTDVideoOptions(quality: tier);
    await room.localParticipant?.publishVideoTrack(
      copy,
      publishOptions: VideoPublishOptions(
        videoEncoding: options.parameters.encoding,
        videoSimulcastLayers: options.simulcastLayers,
        videoCodec: options.codec,
        backupVideoCodec: BackupVideoCodec(enabled: true, codec: options.backupCodec),
      ),
    );
    return _Copy(home.mediaStreamTrack, copy);
  }

  @override
  Future<UTDPkPublished> publishAudio(UTDPkHomeMedia source) async {
    final home = (source as _HomeAudio).track;
    // ignore: invalid_use_of_internal_member
    final copy = LocalAudioTrack(TrackSource.microphone, home.mediaStream, home.mediaStreamTrack, home.currentOptions);
    // ignore: invalid_use_of_internal_member
    copy.markDetached();
    await room.localParticipant?.publishAudioTrack(copy);
    return _Copy(home.mediaStreamTrack, copy);
  }

  @override
  Future<void> unpublish(UTDPkPublished published) async {
    final sid = published.sid;
    if (sid != null) await room.localParticipant?.removePublishedTrack(sid);
  }

  @override
  Future<void> close() async {
    try {
      await room.disconnect();
    } catch (_) {}
    try {
      await room.dispose();
    } catch (_) {}
  }
}

/// The real backend: the second [Room] of the media client, and the home tracks of a [UTDRoom].
class UTDPkMediaClientBackend implements UTDPkMediaBackend {
  UTDPkMediaClientBackend(this._home, {EventsListener<RoomEvent>? Function()? createListener}) : _createListener = createListener ?? _home.createRoomListener;
  final UTDRoom _home;
  final EventsListener<RoomEvent>? Function() _createListener;
  bool _watching = false;

  final StreamController<UTDPkHomeEvent> _events = StreamController<UTDPkHomeEvent>.broadcast();
  EventsListener<RoomEvent>? _listener;

  @override
  Future<UTDPkCrossSession> connect(UTDPkCrossRoom cross) async {
    final room = Room(
      roomOptions: const RoomOptions(
        adaptiveStream: true,
        dynacast: true,
        // Like the home room: the opponent's audience hears the same voice and must not get a thinner copy.
        defaultAudioPublishOptions: AudioPublishOptions(encoding: AudioEncoding.presetMusic, dtx: true),
        // Defense in depth: removing a copy must not stop the shared native track. `markDetached` is the primary guarantee.
        stopLocalTrackOnUnpublish: false,
      ),
    );
    try {
      // PUBLISH-ONLY: the default subscribes to everything in the room it joins, and this device already receives all of it in the home room (where the opponent publishes too); a second
      // copy of the opponent's voice, over another connection with its own jitter, is heard as an echo that no canceller can remove.
      await room.connect(cross.url, cross.token, connectOptions: const ConnectOptions(autoSubscribe: false));
    } catch (_) {
      try {
        await room.disconnect();
      } catch (_) {}
      try {
        await room.dispose();
      } catch (_) {}
      rethrow;
    }
    startWatching();
    return _Session(room);
  }

  /// Starts listening on the home room, and again every time it connects again: after a redial the media room is a NEW one and the listener of the old one died with it.
  @visibleForTesting
  void startWatching() {
    if (!_watching) {
      _watching = true;
      _home.connectionState.addListener(_onConnection);
    }
    _watchHome();
  }

  void _onConnection() {
    if (_watching && _home.connectionState.value == UTDConnectionState.connected) _watchHome();
  }

  void _watchHome() {
    _listener?.dispose();
    final listener = _createListener();
    _listener = listener;
    final me = _home.localParticipant?.identity;
    listener
      ?..on<LocalTrackPublishedEvent>((e) {
        _forward(e.publication.source, muted: false);
      })
      // The events of a mute and an un-mute carry the participant: only OUR tracks count (a remote participant that un-mutes must not republish anything of ours).
      ..on<TrackUnmutedEvent>((e) {
        if (e.participant.identity != me) return;
        _forward(e.publication.source, muted: false);
      })
      ..on<TrackMutedEvent>((e) {
        if (e.participant.identity != me) return;
        _forward(e.publication.source, muted: true);
      });
  }

  void _forward(TrackSource source, {required bool muted}) {
    if (_events.isClosed) return;
    if (source == TrackSource.camera) {
      _events.add(UTDPkHomeEvent(UTDPkHomeKind.camera, muted: muted));
    } else if (source == TrackSource.microphone) {
      _events.add(UTDPkHomeEvent(UTDPkHomeKind.microphone, muted: muted));
    }
  }

  @override
  UTDPkHomeMedia? get homeCamera {
    final t = _home.localParticipant?.getTrackPublicationBySource(TrackSource.camera)?.track;
    return t is LocalVideoTrack ? _HomeVideo(t) : null;
  }

  @override
  UTDPkHomeMedia? get homeMicrophone {
    final t = _home.localParticipant?.getTrackPublicationBySource(TrackSource.microphone)?.track;
    return t is LocalAudioTrack ? _HomeAudio(t) : null;
  }

  @override
  Stream<UTDPkHomeEvent> get homeEvents => _events.stream;

  /// Release the listener of the home room.
  void dispose() {
    _watching = false;
    _home.connectionState.removeListener(_onConnection);
    _listener?.dispose();
    _listener = null;
    unawaited(_events.close());
  }
}
