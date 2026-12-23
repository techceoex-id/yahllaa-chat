import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:utd_stream_sdk/utd_stream_sdk.dart';

import 'room_chat.dart';

/// Where the example talks to. In the E2E run these come from `--dart-define` (see `example/e2e/README.md`).
class VoiceRoomConfig {
  const VoiceRoomConfig({
    required this.appId,
    required this.tokenProvider,
    this.baseUrl = 'http://10.0.2.2:3200',
  });

  final String appId;

  /// Asks YOUR server for every token. The example never mints by itself.
  final UTDTokenProvider tokenProvider;

  /// The engine host (in-room operations, Bearer).
  final String baseUrl;
}

/// One user of a voice room, using the SDK and nothing else of ours: join, seats, requests and invitations, mute, kick,
/// ban, chat with its limits, members, a cue played from a file, and the connection state while the SDK redials by
/// itself. The Flutter page and the E2E scenario both drive THIS class, so what the test proves is what the screen does.
class RoomActor {
  RoomActor({required this.config, required this.identity, required this.roomName, String? name})
      : name = name ?? identity,
        client = UTDStreamClient(appId: config.appId, tokenProvider: config.tokenProvider, baseUrl: config.baseUrl) {
    chat = RoomChat(sender: (m) => session!.room.sendJson(m), me: () => identity);
  }

  final VoiceRoomConfig config;
  final String identity;
  final String name;
  final String roomName;
  final UTDStreamClient client;

  UTDAudioRoomSession? session;
  late final RoomChat chat;

  // What this user has seen (for the screen and for the assertions).
  final List<UTDConnectionState> states = [];
  final List<UTDSpeakerEvent> speakerEvents = [];
  final List<UTDForceExitReason> exits = [];
  final List<UTDStreamException> errors = [];
  final ValueNotifier<bool> connected = ValueNotifier(false);

  // Room commands this user received (for the screen and for the assertions).
  final List<UTDRoomCommand> commands = [];

  final List<StreamSubscription<dynamic>> _subs = [];

  /// The engine allows ONE token per device: a second user minted for the same device id displaces the first ("signed in on another
  /// device"). Several actors in one process stand for several phones, so each has a device id of its own.
  String get deviceId => 'device-$identity';

  Future<void> join({bool asHost = false, int? seatCount, String? seatMode}) async {
    final s = await client.joinAudioRoom(
      identity: identity,
      roomName: roomName,
      asHost: asHost,
      name: name,
      deviceId: deviceId,
      seatCount: seatCount,
      seatMode: seatMode,
    );
    session = s;
    s.setEventHandler(UTDStreamEventHandler(
      onConnectionStateChanged: (st) {
        states.add(st);
        connected.value = st == UTDConnectionState.connected;
      },
      onSpeakerEvent: speakerEvents.add,
      onForceExit: exits.add,
      onError: errors.add,
    ));
    states.add(s.room.connectionState.value);
    connected.value = s.room.connectionState.value == UTDConnectionState.connected;

    // The comment lock (host only) is a flag of the session; the chat obeys it on both sides.
    final isMe = identity;
    chat.canSend = () => !s.chatLocked.value || hostIdentity == isMe;
    chat.canReceiveFrom = (from) => !s.chatLocked.value || from == hostIdentity;
    _subs.add(s.room.dataFrames.listen(chat.onFrame));

    _subs.add(s.room.onCommand.listen(commands.add));
  }

  UTDAudioRoomSession get _s => session ?? (throw StateError('join() first'));

  // ── seats, requests, invitations ──
  Future<void> takeSeat(int index) => _s.takeSeat(index);
  Future<void> leaveSeat() => _s.leaveSeat();
  Future<void> moveSeat(int index) => _s.moveSeat(index);
  Future<void> requestToSpeak() => _s.requestToSpeak();
  Future<void> approve(int requestId) => _s.approveSpeaker(requestId);
  Future<void> invite(String identity, {int? seatIndex}) => _s.inviteToSpeak(identity, seatIndex: seatIndex);
  Future<void> acceptInvitation(int id) => _s.acceptInvitation(id);

  // ── moderation: mute, kick, ban, chat lock ──
  Future<void> muteSeat(int index) => _s.muteSeat(index);
  Future<void> unmuteSeat(int index) => _s.unmuteSeat(index);
  Future<void> kickFromRoom(String who) => _s.moderation.kick(who);
  Future<void> banFromRoom(String who, {int? seconds}) => _s.moderation.ban(who, reason: 'example', durationSeconds: seconds);
  Future<void> lockChat() => _s.moderation.lockComments();
  Future<void> unlockChat() => _s.moderation.unlockComments();

  // ── members ──
  Future<UTDMemberPage> members({int? page, int? perPage}) => _s.members(page: page, perPage: perPage);

  // ── room commands: one message for the whole room (or a list of people) ──
  Future<bool> sendCommand(String commandId, {List<String>? to}) => _s.room.sendCommand(commandId: commandId, to: to);

  Future<ChatSendFailure?> sendChat(String text) => chat.send(text);

  UTDSeatGrid get seats => _s.seats.value;

  /// The room's host: the identity the host seat is reserved for.
  String? get hostIdentity {
    for (final s in seats.seats) {
      if (s.reservedFor != null) return s.reservedFor;
    }
    return null;
  }
  int? get mySeat => seats.seatOf(identity)?.index;

  /// Polls [condition] every 100 ms until true or [timeout]; returns whether it became true.
  static Future<bool> until(bool Function() condition, {Duration timeout = const Duration(seconds: 10)}) async {
    final end = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(end)) {
      if (condition()) return true;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return condition();
  }

  Future<void> dispose() async {
    for (final s in _subs) {
      await s.cancel();
    }
    chat.dispose();
    try {
      await session?.leave();
    } catch (_) {}
    await session?.dispose();
    client.dispose();
  }
}
