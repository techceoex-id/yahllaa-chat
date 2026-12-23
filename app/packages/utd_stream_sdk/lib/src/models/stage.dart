import 'parsing.dart';

/// A member of a `live_stream` stage — the unbounded set of co-publishers
/// (host + promoted viewers). The engine imposes no cap; the app decides how
/// many tiles to render.
class UTDStageMember {
  const UTDStageMember({required this.identity, this.name, this.role});

  /// The member's stable identity.
  final String identity;

  /// The member's display name, when provided.
  final String? name;

  /// The member's role on the stage (e.g. `host`, `co_host`), when provided.
  final String? role;

  factory UTDStageMember.fromJson(Map<String, dynamic> j) => UTDStageMember(
    identity: (j['identity'] ?? '') as String,
    name: stringOrNull(j['name']),
    role: stringOrNull(j['role']),
  );

  @override
  bool operator ==(Object other) =>
      other is UTDStageMember && other.identity == identity && other.name == name && other.role == role;

  @override
  int get hashCode => Object.hash(identity, name, role);
}
