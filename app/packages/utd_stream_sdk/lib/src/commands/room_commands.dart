import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'legacy_command_wire.dart';
import 'room_command.dart';
import 'command_transport.dart';

/// The wire type every command message carries. Namespaced with the leading
/// underscore the room kits use for engine/system messages, so it cannot
/// collide with an app's own message types.
const String kUTDRoomCommandType = '_utd_cue';

/// Moves commands over the room's data channel and hands back DECODED events.
///
/// **This carries a display event, not money.** Sending a command here does not
/// charge anyone: the balance, the ledger and the catalogue live on the app's
/// server, and the app is expected to have committed the transaction there
/// before (or independently of) calling [send]. A client-side send is
/// spoofable by construction, so it must never be the thing a charge is based
/// on. The reference implementation carries the same warning; this one states
/// it in the API instead of in a debug print.
class UTDRoomCommands {
  UTDRoomCommands();

  /// The largest wire message (UTF-8 bytes of its JSON) [send] accepts. It is a cautious limit of this SDK, below the media server's
  /// limit for reliable data messages; a message a server injects through the engine has the media server's own limit.
  static const int maxMessageBytes = 15000;

  /// Keys of the commands THIS client sent and has not yet seen come back. Only these are ignored when the room echoes a message with
  /// the local identity: a command that a SERVER sent in the local user's name (the server-authoritative pattern) must reach the user.
  final List<String> _sentKeys = <String>[];

  static String _keyOf(UTDRoomCommand c) => '${c.commandId}|${c.count}|${c.timestamp.toIso8601String()}';

  UTDCommandTransport? _transport;
  StreamSubscription<Map<String, dynamic>>? _sub;

  final StreamController<UTDRoomCommand> _events =
      StreamController<UTDRoomCommand>.broadcast();

  /// Decoded commands arriving in the room, including the local user's own.
  Stream<UTDRoomCommand> get events => _events.stream;

  bool get isAttached => _transport != null;

  /// Binds to a room. Safe to call again for a new room — the previous
  /// subscription is dropped first, so a controller reused across rooms cannot
  /// end up delivering one room's commands into the next.
  void attach(UTDCommandTransport transport) {
    detach();
    _transport = transport;
    _sub = transport.incoming.listen(_onMessage);
  }

  /// Unbinds from the room. The stream stays open, so listeners survive a room
  /// switch; use [dispose] to tear the protocol down for good.
  void detach() {
    _sub?.cancel();
    _sub = null;
    _transport = null;
  }

  /// Broadcasts a command to the room.
  ///
  /// [receiverIds] narrows it to specific recipients; empty/null is the whole
  /// room. [extra] is app-defined and travels verbatim — a round number, a
  /// pairing, a multiplier, whatever the app needs — this package never reads it.
  ///
  /// Returns false when there is no room attached or the send failed; it does
  /// NOT mean the command was not charged (see the class doc).
  Future<bool> send({
    required String commandId,
    int count = 1,
    List<String>? receiverIds,
    Map<String, dynamic> extra = const {},
  }) async {
    final transport = _transport;
    if (transport == null) {
      debugPrint('[UTDRoomCommands] send ignored — no room attached');
      return false;
    }
    final senderId = transport.localIdentity;
    if (senderId == null || senderId.isEmpty) {
      debugPrint('[UTDRoomCommands] send ignored — not joined yet');
      return false;
    }
    if (commandId.isEmpty || count < 1) {
      debugPrint('[UTDRoomCommands] send ignored — commandId/count invalid');
      return false;
    }

    final event = UTDRoomCommand(
      commandId: commandId,
      count: count,
      senderId: senderId,
      senderName: transport.localName,
      receiverIds: List<String>.unmodifiable(receiverIds ?? const []),
      timestamp: DateTime.now().toUtc(),
      extra: extra,
    );

    final wire = encode(event);
    if (utf8.encode(jsonEncode(wire)).length > maxMessageBytes) {
      debugPrint('[UTDRoomCommands] send refused — the message is larger than $maxMessageBytes bytes');
      return false;
    }
    final key = _keyOf(event);
    _sentKeys.add(key);
    if (_sentKeys.length > 64) _sentKeys.removeAt(0);
    try {
      await transport.send(wire, to: receiverIds);
      // The sender sees their own command once, when the room accepted the send. Its place among the commands of
      // others is the place of that moment on this device (the order is not the same on every device).
      _emit(event);
      return true;
    } catch (e) {
      _sentKeys.remove(key);
      debugPrint('[UTDRoomCommands] send failed: $e');
      return false;
    }
  }

  /// The wire form of [event]. Public so a SERVER can produce the exact same
  /// message: an app that wants commands to be server-authoritative (the correct
  /// design when money is involved) sends this shape from its backend instead
  /// of calling [send], and every client decodes it unchanged.
  static Map<String, dynamic> encode(UTDRoomCommand event) => <String, dynamic>{
        'type': kUTDRoomCommandType,
        'cue_id': event.commandId,
        'count': event.count,
        'sender_id': event.senderId,
        if (event.senderName != null) 'sender_name': event.senderName,
        if (event.receiverIds.isNotEmpty) 'receiver_ids': event.receiverIds,
        'ts': event.timestamp.toIso8601String(),
        if (event.extra.isNotEmpty) 'extra': event.extra,
      };

  /// Decodes a room message, or null when it is not a command or is malformed.
  ///
  /// Never throws: a malformed command from any peer must not take down the
  /// listener that also carries seat updates and chat.
  static UTDRoomCommand? decode(Map<String, dynamic> raw) {
    final data = utdUpgradeLegacyCommandMessage(raw) ?? raw;
    if (data['type'] != kUTDRoomCommandType) return null;
    try {
      final commandId = data['cue_id'];
      final senderId = data['sender_id'];
      if (commandId is! String || commandId.isEmpty) return null;
      if (senderId is! String || senderId.isEmpty) return null;

      final rawCount = data['count'];
      final count = rawCount is num ? rawCount.toInt() : 1;

      final rawReceivers = data['receiver_ids'];
      final receivers = rawReceivers is List
          ? rawReceivers.whereType<String>().toList(growable: false)
          : const <String>[];

      final rawExtra = data['extra'];
      final extra = rawExtra is Map
          ? Map<String, dynamic>.from(rawExtra)
          : const <String, dynamic>{};

      return UTDRoomCommand(
        commandId: commandId,
        count: count < 1 ? 1 : count,
        senderId: senderId,
        senderName: data['sender_name'] as String?,
        receiverIds: receivers,
        timestamp:
            DateTime.tryParse(data['ts'] as String? ?? '')?.toUtc() ??
                DateTime.now().toUtc(),
        extra: extra,
      );
    } catch (e) {
      debugPrint('[UTDRoomCommands] dropped malformed command message: $e');
      return null;
    }
  }

  void _onMessage(Map<String, dynamic> data) {
    final event = decode(data);
    if (event == null) return;
    // The local user's own command was already emitted at send time; if the room echoes it back it must not play twice. Only a
    // command this client really sent is recognised as an echo: one a server sent in this user's name is delivered.
    if (event.senderId == _transport?.localIdentity && _sentKeys.remove(_keyOf(event))) return;
    _emit(event);
  }

  void _emit(UTDRoomCommand event) {
    if (_events.isClosed) return;
    _events.add(event);
  }

  void dispose() {
    detach();
    _events.close();
  }
}
