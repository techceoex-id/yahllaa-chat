import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:utd_stream_sdk/spaces.dart';
import 'package:utd_media_client/utd_media_client.dart' as mc;

/// What [MediaRoomAdapter] needs from a connected media room. The real one is [MediaClientRoomPort] (a `utd_media_client` Room); a test
/// gives a fake, so the mapping of the city rules onto the media operations is tested without a WebRTC stack (and checked by
/// [checkCityVoiceDriver]). What that test covers is the plans, the ORDER of the calls and the permission rules; it does NOT hear audio.
abstract class MediaRoomPort {
  /// The remote audio publications now in the room, by participant identity (the session pseudonym = the public id).
  List<RemoteAudioPort> get remoteAudio;

  /// Fires once when the media connection is lost or ended by the server (never for our own [disconnect]).
  Stream<void> get closed;

  /// The identities (public ids) of the active speakers of the room, whenever they change (`Room` active-speaker events).
  Stream<Set<String>> get activeSpeakers;

  /// A FULL restart of the media connection began: the room is gone on the server and will be joined again as a NEW participant (no subscription permission
  /// set, so open to everybody). The microphone track has already been asked to go when this fires.
  Stream<void> get restarting;

  /// The media connection is back after a full restart (never fired for a plain resume, where the server keeps the permission).
  Stream<void> get restarted;

  /// The subscription permission of the local microphone track(s): who may subscribe. With [allParticipantsAllowed] false, only the
  /// [identities] listed may: an EMPTY list is nobody.
  void setTrackPermissions({required bool allParticipantsAllowed, required List<String> identities});

  Future<void> setMicrophoneEnabled(bool enabled);

  /// Keeps a newer token of the plan (the media client cannot swap the token of a live connection; the token is used when the room is
  /// joined again, which [CityVoice] does after [closed]).
  void keepToken(String token);

  Future<void> disconnect();
}

abstract class RemoteAudioPort {
  String get identity;
  bool get subscribed;
  Future<void> subscribe();
  Future<void> unsubscribe();

  /// 0 to 1, on the playback of this speaker.
  Future<void> setVolume(double volume);
}

/// How a media room is made and connected: the real one is [connectMediaClientRoom]. A test injects its own, to see the options the driver
/// connects with (`autoSubscribe` above all) without a media server.
typedef MediaRoomConnect = Future<mc.Room> Function(String url, String token, mc.ConnectOptions options);

/// The real connect: a `utd_media_client` Room, connected.
Future<mc.Room> connectMediaClientRoom(String url, String token, mc.ConnectOptions options) async {
  final room = mc.Room();
  await room.connect(url, token, connectOptions: options);
  return room;
}

/// NOTE: only `ConnectOptions(autoSubscribe: ...)`, never `fastConnectOptions`: the fast connect PUBLISHES the microphone as part of connecting, before the city has set
/// `allow_from`. The microphone is opened by [CityVoice] after the permission, never by the connection.
/// The options a city room is connected with. [autoSubscribe] is what the city tells ([CityVoice] always says false: the connection listens
/// to nobody until the plan names the speakers).
mc.ConnectOptions cityConnectOptions({required bool autoSubscribe}) => mc.ConnectOptions(autoSubscribe: autoSubscribe);

/// A [CityVoiceDriver] over the media client: one [MediaRoomAdapter] per room, connected with the `autoSubscribe` it is told (the city
/// always says false).
class MediaClientVoiceDriver implements CityVoiceDriver {
  MediaClientVoiceDriver({this.connectTimeout = const Duration(seconds: 15), MediaRoomConnect? connect}) : _connect = connect ?? connectMediaClientRoom;
  final Duration connectTimeout;
  final MediaRoomConnect _connect;

  @override
  Future<CityVoiceRoom> connect({required String url, required String token, required String name, required bool autoSubscribe}) async {
    final room = await _connect(url, token, cityConnectOptions(autoSubscribe: autoSubscribe)).timeout(connectTimeout);
    return MediaRoomAdapter(name, MediaClientRoomPort(room));
  }
}

/// The city rules on a media room.
class MediaRoomAdapter implements CityVoiceRoom, CityVoiceSpeakerSource, CityVoiceRestartSource {
  MediaRoomAdapter(this.name, this.port);

  @override
  final String name;
  final MediaRoomPort port;

  @override
  Stream<void> get closed => port.closed;

  @override
  Stream<Set<String>> get activeSpeakers => port.activeSpeakers;

  @override
  Stream<void> get mediaRestarting => port.restarting;

  @override
  Stream<void> get mediaRestarted => port.restarted;

  @override
  Future<void> updateToken(String token) async => port.keepToken(token);

  /// Subscribes the speakers of the plan and unsubscribes everybody else: the connection listens to exactly these. (The engine's
  /// voice-controller also subscribes them; asking twice is harmless, and a track that appears later is handled by the next call.)
  @override
  Future<void> setSubscriptions(Set<String> publicIds) async {
    for (final a in port.remoteAudio) {
      if (publicIds.contains(a.identity)) {
        if (!a.subscribed) await a.subscribe();
      } else if (a.subscribed) {
        await a.unsubscribe();
      }
    }
  }

  @override
  Future<void> setVolume(String publicId, double volume) async {
    final v = volume.clamp(0.0, 1.0);
    for (final a in port.remoteAudio) {
      if (a.identity == publicId) await a.setVolume(v);
    }
  }

  /// Never "everybody": `allParticipantsAllowed` is ALWAYS false, so `[]` means nobody may listen.
  @override
  Future<void> setTrackAllowFrom(List<String> publicIds) async => port.setTrackPermissions(allParticipantsAllowed: false, identities: List<String>.of(publicIds));

  /// EVERYBODY may listen: only for a building's open room, and only [CityVoice] asks for it (after its rules for an open room are met).
  @override
  Future<void> setTrackOpenToAll() async => port.setTrackPermissions(allParticipantsAllowed: true, identities: const []);

  @override
  Future<void> publishMicrophone() => port.setMicrophoneEnabled(true);

  @override
  Future<void> unpublishMicrophone() => port.setMicrophoneEnabled(false);

  @override
  Future<void> disconnect() => port.disconnect();
}

/// The local participant of a media room, as far as the microphone and its permission go: the small seam the adapter's rules are tested on with a fake
/// (the real one is [_RealLocalMic] over a `utd_media_client` LocalParticipant).
abstract class LocalMicPort {
  /// The media connection is up (a request made while it is not is DROPPED by the media client, silently).
  bool get connected;

  /// The sids of the microphone publications.
  List<String> get micPublicationSids;

  /// Unpublishes (removes) a publication: the track ends and a later enable is a NEW track (an AddTrack).
  Future<void> removePublished(String sid);

  /// Creates and publishes the microphone track.
  Future<void> enableMic();

  void sendPermissions({required bool allParticipantsAllowed, required List<String> identities});
}

class _RealLocalMic implements LocalMicPort {
  _RealLocalMic(this.room, this.lp);
  final mc.Room room;
  final mc.LocalParticipant lp;

  @override
  bool get connected => room.connectionState == mc.ConnectionState.connected;

  @override
  List<String> get micPublicationSids => [
        for (final pub in lp.audioTrackPublications)
          if (pub.source == mc.TrackSource.microphone) pub.sid,
      ];

  @override
  Future<void> removePublished(String sid) => lp.removePublishedTrack(sid);

  @override
  Future<void> enableMic() async {
    await lp.setMicrophoneEnabled(true);
  }

  @override
  void sendPermissions({required bool allParticipantsAllowed, required List<String> identities}) => lp.setTrackSubscriptionPermissions(
        allParticipantsAllowed: allParticipantsAllowed,
        trackPermissions: [for (final id in identities) mc.ParticipantTrackPermission(id, true, null)],
      );
}

/// [MediaRoomPort] over a connected `utd_media_client` Room.
class MediaClientRoomPort implements MediaRoomPort {
  MediaClientRoomPort(this.room, {LocalMicPort? Function()? local}) : _localOf = local {
    _listener = room.createListener()
      ..on<mc.RoomDisconnectedEvent>((_) {
        if (!_closing && !_closed.isClosed) _closed.add(null);
      })
      ..on<mc.ActiveSpeakersChangedEvent>((e) {
        if (!_speakers.isClosed) _speakers.add({for (final p in e.speakers) p.identity});
      })
      // A FULL restart: the server forgets this participant and the media client publishes the tracks again as a NEW participant WITHOUT sending the
      // subscription permission again (only a plain resume does that): the track would be open to everybody until the next plan. So the microphone track is
      // removed here (nothing is left to re-publish), and the city is told, to apply the last plan again: permission first, then a new publish.
      ..on<mc.RoomReconnectingEvent>((e) async {
        _restarting = true;
        if (!_restartingCtl.isClosed) _restartingCtl.add(null);
        try {
          await _removeMicrophone();
        } catch (_) {
          // the track could not be removed: it may be re-published with the default permission (open to everybody). FAIL CLOSED: the room is told as lost, so the
          // city leaves it and joins again with the last plan (a fresh room, the permission first). (CityVoice already counts itself as not publishing.)
          if (!_closing && !_closed.isClosed) _closed.add(null);
        }
      })
      ..on<mc.RoomReconnectedEvent>((e) {
        if (!_restarting) return;
        _restarting = false;
        if (!_restartedCtl.isClosed) _restartedCtl.add(null);
      });
  }

  final mc.Room room;
  final LocalMicPort? Function()? _localOf;
  late final mc.EventsListener<mc.RoomEvent> _listener;
  final _restartingCtl = StreamController<void>.broadcast();
  final _restartedCtl = StreamController<void>.broadcast();
  bool _restarting = false;

  @override
  Stream<void> get restarting => _restartingCtl.stream;

  @override
  Stream<void> get restarted => _restartedCtl.stream;

  LocalMicPort? _local() {
    if (_localOf != null) return _localOf();
    final lp = room.localParticipant;
    return lp == null ? null : _RealLocalMic(room, lp);
  }

  Future<void> _removeMicrophone() async {
    final lp = _local();
    if (lp == null) return;
    for (final sid in lp.micPublicationSids) {
      await lp.removePublished(sid);
    }
  }
  final _closed = StreamController<void>.broadcast();
  final _speakers = StreamController<Set<String>>.broadcast();
  bool _closing = false;

  @override
  Stream<Set<String>> get activeSpeakers => _speakers.stream;

  @override
  Stream<void> get closed => _closed.stream;

  /// Nothing to keep here: the media client cannot swap the token of a live connection, and a reconnect is made by [CityVoice] with the
  /// token of the LAST plan (the city only says [CityVoiceRoom.updateToken] so that an adapter that can use it, may).
  @override
  void keepToken(String token) {}

  @override
  List<RemoteAudioPort> get remoteAudio => [
        for (final p in room.remoteParticipants.values)
          for (final pub in p.audioTrackPublications) _RemoteAudio(p.identity, pub),
      ];

  @override
  void setTrackPermissions({required bool allParticipantsAllowed, required List<String> identities}) {
    // No local participant means the room is not joined: the permission would NOT be set. Throwing makes CityVoice treat it as a failed
    // allow_from (nothing is published), never as an applied one.
    final lp = _local() ?? (throw StateError('the media room is not joined: the track permission cannot be set'));
    // the media client DROPS the request silently when the connection is not up (and keeps it only for a plain resume): a permission that may not have
    // been sent must never count as applied, or the microphone would be published with the default (everybody may listen)
    if (!lp.connected) throw StateError('the media room is not connected: the track permission was not sent');
    lp.sendPermissions(allParticipantsAllowed: allParticipantsAllowed, identities: identities);
  }

  @override
  Future<void> setMicrophoneEnabled(bool enabled) async {
    final lp = _local() ?? (throw StateError('the media room is not joined: the microphone cannot be changed'));
    if (!enabled) {
      // UNPUBLISH the track, do not mute it: a muted track that is un-muted starts to send at once, and its packets can pass the permission that was sent a
      // moment before (measured: night test, phase A). A new track is an AddTrack that the server handles AFTER the permission (one signal queue).
      for (final sid in lp.micPublicationSids) {
        await lp.removePublished(sid);
      }
      return;
    }
    if (!lp.connected) throw StateError('the media room is not connected: the microphone is not opened');
    await lp.enableMic();
  }

  @override
  Future<void> disconnect() async {
    _closing = true;
    await _listener.dispose();
    await room.disconnect();
    await room.dispose();
    await _closed.close();
    await _speakers.close();
    await _restartingCtl.close();
    await _restartedCtl.close();
  }
}

class _RemoteAudio implements RemoteAudioPort {
  _RemoteAudio(this.identity, this.pub);
  @override
  final String identity;
  final mc.RemoteTrackPublication pub;

  @override
  bool get subscribed => pub.subscribed;

  @override
  Future<void> subscribe() => pub.subscribe();

  @override
  Future<void> unsubscribe() => pub.unsubscribe();

  @override
  Future<void> setVolume(double volume) async {
    final t = pub.track;
    if (t is mc.RemoteAudioTrack) await rtc.Helper.setVolume(volume, t.mediaStreamTrack);
  }
}
