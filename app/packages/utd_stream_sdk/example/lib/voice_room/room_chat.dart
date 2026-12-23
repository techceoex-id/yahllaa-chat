import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:utd_stream_sdk/utd_stream_sdk.dart';

/// One line of chat as the receiver shows it.
class ChatLine {
  const ChatLine({required this.from, required this.text, this.mine = false});

  /// The identity the media server proved sent it (never a name written inside the message).
  final String from;
  final String text;
  final bool mine;
}

/// Why [RoomChat.send] did not send, or null when it did.
enum ChatSendFailure { empty, tooLong, locked, banned, notConnected, failed }

/// Chat for a voice room, built on the SDK only: a data message `{"type":"chat","text":...}`.
///
/// What the SDK gives and this class uses:
/// - `UTDRoom.dataFrames`: the message with WHO the room proved sent it. The rate limit and the attribution are decided on
///   that identity, never on a field inside the message (the sender writes those).
/// - `UTDChatInboundLimits`: 500 characters, 5 per member per second, at the receiver (chat goes straight between devices).
/// - `chat_banned`: when the engine takes `canPublishData` away the media server drops the packets without an error, so
///   `sendData` throws and this class adds NOTHING to the sender's own list.
class RoomChat {
  RoomChat({required this.sender, required this.me, UTDChatInboundLimits? limits}) : _limits = limits ?? UTDChatInboundLimits();

  static const int maxChars = 500;

  /// Sends one data message to the room (the SDK's `room.sendJson`).
  final Future<void> Function(Map<String, dynamic> data) sender;

  /// The local identity.
  final String? Function() me;
  final UTDChatInboundLimits _limits;

  final ValueNotifier<List<ChatLine>> lines = ValueNotifier(const []);

  /// How many incoming messages were dropped by the receiver's limits (a counter for the UI and the tests).
  int droppedByLimits = 0;

  /// The comment lock: while the host locked the room only the host writes, and only the host's lines are shown. It is
  /// enforced where the data arrives (the receiver), as the media server cannot take the room's data away from everybody.
  bool Function()? canSend;
  bool Function(String? senderIdentity)? canReceiveFrom;

  Future<ChatSendFailure?> send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return ChatSendFailure.empty;
    // Every receiver drops it, so the sender must not see it either.
    if (trimmed.runes.length > maxChars) return ChatSendFailure.tooLong;
    if (canSend != null && !canSend!()) return ChatSendFailure.locked;
    try {
      await sender({'type': 'chat', 'text': trimmed});
    } on UTDStreamException catch (e) {
      if (e.code == UTDErrorCode.chatBanned) return ChatSendFailure.banned;
      if (e.code == UTDErrorCode.notConnected) return ChatSendFailure.notConnected;
      return ChatSendFailure.failed;
    }
    // Only after the SDK accepted it: a banned user never sees a line nobody received.
    _add(ChatLine(from: me() ?? '', text: trimmed, mine: true));
    return null;
  }

  /// Feed every frame of `room.dataFrames`.
  void onFrame(UTDDataFrame frame) {
    final p = frame.payload;
    if (p['type'] != 'chat' || p['text'] is! String) return;
    final from = frame.senderIdentity;
    if (from != null && from == me()) return;
    if (canReceiveFrom != null && !canReceiveFrom!(from)) return;
    // The rate is judged on the PROVEN sender only: a line without one (your backend, `system`) is judged on length.
    if (_limits.check(from, p['text'] as String) != UTDChatDrop.none) {
      droppedByLimits++;
      return;
    }
    _add(ChatLine(from: from ?? 'system', text: p['text'] as String));
  }

  void _add(ChatLine line) {
    final next = [...lines.value, line];
    lines.value = next.length > 300 ? next.sublist(next.length - 300) : next;
  }

  void dispose() => lines.dispose();
}
