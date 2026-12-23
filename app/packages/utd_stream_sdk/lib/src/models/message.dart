import 'parsing.dart';

/// A chat message, as carried by the `message.received` push and the REST
/// history. Recalled messages arrive with null [content]/[metadata].
class UTDMessage {
  const UTDMessage({
    required this.messageId,
    required this.conversationId,
    required this.senderIdentity,
    this.senderName,
    this.type = 'text',
    this.content,
    this.metadata,
    this.replyTo,
    this.status,
    this.createdAt,
  });

  /// Server-assigned message id.
  final String messageId;

  /// The conversation this message belongs to.
  final String conversationId;

  /// The sender's identity.
  final String senderIdentity;

  /// The sender's display name, when provided.
  final String? senderName;

  /// Message type (`text`, `image`, … — app-defined beyond `text`).
  final String type;

  /// Text content, or null when recalled.
  final String? content;

  /// Arbitrary structured payload, or null.
  final Map<String, dynamic>? metadata;

  /// The message id this is a reply to, when any.
  final String? replyTo;

  /// Server status (`sent`, `recalled`, …), when provided.
  final String? status;

  /// When the message was created, when provided.
  final DateTime? createdAt;

  /// Whether the message has been recalled.
  bool get isRecalled => status == 'recalled';

  factory UTDMessage.fromData(Map<String, dynamic> d) => UTDMessage(
    messageId: (d['message_id'] ?? '') as String,
    conversationId: (d['conversation_id'] ?? '') as String,
    senderIdentity: (d['sender_identity'] ?? '') as String,
    senderName: stringOrNull(d['sender_name']),
    type: (d['type'] ?? 'text') as String,
    content: d['content'] as String?,
    metadata: d['metadata'] is Map ? (d['metadata'] as Map).cast<String, dynamic>() : null,
    replyTo: stringOrNull(d['reply_to'] ?? d['reply_to_message_id']),
    status: stringOrNull(d['status']),
    createdAt: DateTime.tryParse((d['created_at'] ?? '') as String? ?? ''),
  );
}

/// A read receipt pushed when a peer reads a conversation (`message.read_receipt`).
class UTDReadReceipt {
  const UTDReadReceipt({required this.conversationId, required this.identity, this.messageId});

  /// The conversation that was read.
  final String conversationId;

  /// The reader's identity.
  final String identity;

  /// The message id read up to, when provided.
  final String? messageId;

  factory UTDReadReceipt.fromData(Map<String, dynamic> d) => UTDReadReceipt(
    conversationId: (d['conversation_id'] ?? '') as String,
    identity: (d['identity'] ?? '') as String,
    messageId: stringOrNull(d['message_id']),
  );
}
