/// One data message of the room and who sent it.
class UTDDataFrame {
  const UTDDataFrame({required this.payload, this.senderIdentity, this.id});

  /// The JSON object the sender wrote.
  final Map<String, dynamic> payload;

  /// The identity the media server authenticated as the sender, or null when the message did not come from a
  /// participant (your own backend through the REST send-data). The sender cannot choose it.
  final String? senderIdentity;

  /// The id the engine put in the message's topic (null from an older engine, or a sender that set its own topic).
  /// Two sends carry two ids; a repeat of the same DELIVERY carries the same one.
  final String? id;
}
