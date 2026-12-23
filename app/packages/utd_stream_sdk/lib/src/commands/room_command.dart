import 'package:flutter/foundation.dart';

/// A command that was sent in the room, decoded — not raw JSON.
///
/// The package moves and orders these; it does not know what a command is worth.
/// Anything the app needs to carry alongside (a round number, a pairing, a
/// multiplier) rides in [extra] untouched.
@immutable
class UTDRoomCommand {
  const UTDRoomCommand({
    required this.commandId,
    required this.count,
    required this.senderId,
    required this.timestamp,
    this.senderName,
    this.receiverIds = const [],
    this.extra = const {},
  });

  /// The app's own catalogue id. Meaningless to this package.
  final String commandId;

  /// How many were sent in this one event (a x10 combo is ONE event with
  /// count 10, not ten events).
  final int count;

  final String senderId;
  final String? senderName;

  /// Who the command was aimed at. Empty means the room / no specific target.
  final List<String> receiverIds;

  /// When the SENDER emitted it (UTC). Present so an app can order or discard
  /// by age; the package itself plays in arrival order.
  final DateTime timestamp;

  /// App-defined payload, passed through verbatim in both directions.
  final Map<String, dynamic> extra;

  @override
  String toString() => 'UTDRoomCommand($commandId x$count from $senderId)';
}
