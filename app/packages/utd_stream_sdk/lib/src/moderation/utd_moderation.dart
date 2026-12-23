import '../api/utd_api.dart';
import '../models.dart';

/// Host/admin moderation surface for one room. All operations are
/// server-authoritative: the engine verifies the actor (from the bearer) is a
/// host/admin/owner and rejects unauthorized calls with a [UTDBannedException]
/// (403). Obtained via `session.moderation`.
class UTDModeration {
  UTDModeration(this._api, this.roomName);

  final UTDApi _api;

  /// The room these operations target.
  final String roomName;

  /// Ban [identity] from this room. [durationSeconds] makes it temporary.
  Future<void> ban(String identity, {String? reason, int? durationSeconds}) =>
      _api.banUser(identity: identity, roomName: roomName, reason: reason, durationSeconds: durationSeconds);

  /// Lift a ban on [identity] for this room.
  Future<void> unban(String identity) => _api.unbanUser(identity: identity, roomName: roomName);

  /// List active bans (paginated raw response: `{data, pagination}`).
  Future<Map<String, dynamic>> listBans({int? page, int? perPage}) => _api.listBans(page: page, perPage: perPage);

  /// Remove (kick) a participant from the room.
  Future<void> kick(String identity) => _api.kickParticipant(roomName, identity);

  /// Change a participant's role (owner-only, server-enforced).
  Future<UTDRoleChange> changeRole(String identity, UTDRole role) => _api.changeRole(roomName, identity, role);

  /// Set a participant's publish/subscribe permissions.
  Future<void> setPermissions(String identity, {bool? canPublish, bool? canPublishData, bool? canSubscribe}) =>
      _api.setParticipantPermissions(
        roomName,
        identity,
        canPublish: canPublish,
        canPublishData: canPublishData,
        canSubscribe: canSubscribe,
      );

  /// Force-mute/unmute a participant's track(s) (API-owner path).
  Future<void> forceMute(String identity, {bool audio = true, bool video = false, bool muted = true}) =>
      _api.muteParticipant(roomName, identity, audio: audio, video: video, muted: muted);

  /// Forbid a participant from publishing (revoke publish without changing role).
  Future<void> forbidStream(String identity) => _api.forbidStream(roomName, identity);

  /// Re-allow a previously forbidden participant to publish.
  Future<void> resumeStream(String identity) => _api.resumeStream(roomName, identity);

  /// Lock in-room chat (only privileged users may post).
  Future<void> lockComments() => _api.lockComments(roomName);

  /// Unlock in-room chat.
  Future<void> unlockComments() => _api.unlockComments(roomName);

  /// Replace the room metadata.
  Future<void> setRoomMetadata(Object metadata) => _api.setRoomMetadata(roomName, metadata);

  /// List participants grouped by role (paginated raw response).
  Future<Map<String, dynamic>> listParticipantsByRole({int? page, int? perPage}) =>
      _api.listParticipantsByRole(roomName, page: page, perPage: perPage);

  /// Get a single participant's details.
  Future<Map<String, dynamic>> getParticipant(String identity) => _api.getParticipant(roomName, identity);

  /// Close (end) the room.
  Future<void> closeRoom() => _api.closeRoom(roomName);
}
