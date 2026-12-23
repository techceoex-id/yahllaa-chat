import 'parsing.dart';

/// A chat conversation (peer or group) as returned by the signal REST history
/// or carried in conversation pushes.
class UTDConversation {
  const UTDConversation({
    required this.conversationId,
    required this.type,
    this.name,
    this.avatarUrl,
    this.creatorIdentity,
    this.ownerIdentity,
    this.memberCount = 0,
    this.unreadCount = 0,
    this.muted = false,
    this.lastMessageAt,
  });

  /// Stable conversation id.
  final String conversationId;

  /// `peer` or `group`.
  final String type;

  /// Group name (groups only).
  final String? name;

  /// Group avatar URL, when set.
  final String? avatarUrl;

  /// Who created the conversation.
  final String? creatorIdentity;

  /// Current group owner.
  final String? ownerIdentity;

  /// Number of members.
  final int memberCount;

  /// Unread message count for the querying member.
  final int unreadCount;

  /// Whether the querying member muted the conversation.
  final bool muted;

  /// When the last message was sent, when known.
  final DateTime? lastMessageAt;

  /// Whether this is a group conversation.
  bool get isGroup => type == 'group';

  factory UTDConversation.fromJson(Map<String, dynamic> j) => UTDConversation(
    conversationId: (j['conversation_id'] ?? '') as String,
    type: (j['type'] ?? 'peer') as String,
    name: stringOrNull(j['name']),
    avatarUrl: stringOrNull(j['avatar_url']),
    creatorIdentity: stringOrNull(j['creator_identity']),
    ownerIdentity: stringOrNull(j['owner_identity']),
    memberCount: intFromJson(j['member_count']) ?? 0,
    unreadCount: intFromJson(j['unread_count']) ?? 0,
    muted: boolFromJson(j['muted']),
    lastMessageAt: DateTime.tryParse((j['last_message_at'] ?? '') as String? ?? ''),
  );
}
