import 'parsing.dart';

/// One member of a room, as `GET /api/v1/rooms/:room/members` lists them.
class UTDRoomMember {
  const UTDRoomMember({
    required this.identity,
    this.name,
    this.attributes = const {},
    this.joinedAt,
    this.canPublish,
  });

  final String identity;
  final String? name;

  /// The display attributes the engine holds for this member (avatar, frame, badges...).
  final Map<String, String> attributes;

  /// When the member joined, when the engine says. The engine sends seconds since the epoch; ISO-8601 text is accepted too.
  final DateTime? joinedAt;

  /// Whether the member may publish audio now (on a seat, or the host). Null when the engine did not say (a
  /// [UTDMemberPage.degraded] answer): that is not "false".
  final bool? canPublish;

  factory UTDRoomMember.fromJson(Map<String, dynamic> j) {
    final raw = j['attributes'];
    final attrs = <String, String>{};
    if (raw is Map) {
      for (final e in raw.entries) {
        if (e.value != null) attrs[e.key.toString()] = e.value.toString();
      }
    }
    return UTDRoomMember(
      identity: (j['identity'] ?? '') as String,
      name: stringOrNull(j['name']),
      attributes: attrs,
      joinedAt: _time(j['joined_at']),
      canPublish: j['can_publish'] == null ? null : boolFromJson(j['can_publish']),
    );
  }
}

/// One page of a room's members.
class UTDMemberPage {
  const UTDMemberPage({
    required this.members,
    required this.page,
    required this.perPage,
    required this.total,
    required this.totalPages,
    this.degraded = false,
  });

  final List<UTDRoomMember> members;

  /// 1-based page number.
  final int page;

  /// Page size the engine used (1 to 100, default 50).
  final int perPage;

  /// Size of the WHOLE list, not of this page.
  final int total;

  /// At least 1, even for an empty room.
  final int totalPages;

  /// The engine could read only part of what it normally reads (`members_degraded`): the list may lack facts
  /// such as attributes. Treat it as a hint to read again later.
  final bool degraded;

  bool get hasNext => page < totalPages;

  factory UTDMemberPage.fromJson(Map<String, dynamic> j) {
    final list = (j['members'] as List?) ?? const [];
    final members = list
        .whereType<Map<dynamic, dynamic>>()
        .map((m) => UTDRoomMember.fromJson(m.cast<String, dynamic>()))
        .toList(growable: false);
    return UTDMemberPage(
      members: members,
      page: intFromJson(j['page']) ?? 1,
      perPage: intFromJson(j['per_page']) ?? members.length,
      total: intFromJson(j['total']) ?? members.length,
      totalPages: intFromJson(j['total_pages']) ?? 1,
      degraded: boolFromJson(j['members_degraded']),
    );
  }
}

/// Seconds since the epoch (what the engine sends; milliseconds are told apart by size), or ISO-8601 text.
DateTime? _time(Object? v) {
  if (v is num) {
    final n = v.toDouble();
    final ms = n.abs() > 100000000000 ? n : n * 1000;
    return DateTime.fromMillisecondsSinceEpoch(ms.round(), isUtc: true);
  }
  if (v is String) return DateTime.tryParse(v)?.toUtc();
  return null;
}
