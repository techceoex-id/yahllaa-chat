/// Online/offline status of an identity on the signalling plane.
enum UTDPresenceStatus {
  online,
  offline,
  unknown;

  /// Parse a wire status string (`'online'`/`'offline'`).
  static UTDPresenceStatus fromWire(String? s) => switch (s) {
    'online' => UTDPresenceStatus.online,
    'offline' => UTDPresenceStatus.offline,
    _ => UTDPresenceStatus.unknown,
  };
}

/// A presence transition pushed over the WebSocket (`presence.changed`).
class UTDPresenceChange {
  const UTDPresenceChange({required this.identity, required this.status});

  /// The identity whose presence changed.
  final String identity;

  /// Their new status.
  final UTDPresenceStatus status;

  factory UTDPresenceChange.fromData(Map<String, dynamic> d) => UTDPresenceChange(
    identity: (d['identity'] ?? '') as String,
    status: UTDPresenceStatus.fromWire(d['status'] as String?),
  );
}
