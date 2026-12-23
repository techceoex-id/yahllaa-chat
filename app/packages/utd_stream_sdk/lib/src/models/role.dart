import 'parsing.dart';

/// The known engine roles, lowest → highest privilege. The room OWNER (one
/// identity per room) is identified separately by the engine, not by these
/// roles, and only the owner may change roles.
enum UTDRole {
  visitor,
  audience,
  guest,
  admin,
  host;

  /// The wire string for this role (e.g. `UTDRole.admin` → `'admin'`).
  String get wire => name;

  /// Parse a wire role string, or null if unknown.
  static UTDRole? fromWire(String? value) {
    for (final r in UTDRole.values) {
      if (r.name == value) return r;
    }
    return null;
  }
}

/// A role change, delivered both as the realtime `_role_change` data message
/// (broadcast to ALL participants) and as the result of `PUT .../role`.
///
/// The `_role_change` message is server-sent, so in the media engine
/// `DataReceivedEvent` the `participant` field is null — identify the affected
/// user from [identity], never from the event sender. The engine is not
/// consistent about the identity key across endpoints, so several aliases are
/// accepted.
class UTDRoleChange {
  const UTDRoleChange({required this.identity, required this.role, this.previousRole});

  /// The affected participant's identity.
  final String identity;

  /// The new role (wire string).
  final String role;

  /// The previous role, when the engine included it.
  final String? previousRole;

  /// The new role parsed to [UTDRole], or null if unrecognized.
  UTDRole? get roleEnum => UTDRole.fromWire(role);

  factory UTDRoleChange.fromJson(Map<String, dynamic> j) => UTDRoleChange(
    identity: (j['identity'] ?? j['occupant_identity'] ?? j['participant_identity'] ?? j['user_id'] ?? '') as String,
    role: (j['role'] ?? '') as String,
    previousRole: stringOrNull(j['previous_role']),
  );
}
