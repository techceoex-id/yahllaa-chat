import 'dart:async';

/// How this package reaches the room: send a message, receive messages, and
/// know who the local user is.
///
/// It is an interface, not a room type, on purpose. The reference
/// implementation this package improves on binds its command protocol to a live
/// stream id, so the same command code cannot serve an audio room. Here the room
/// is only "something that carries maps", so ONE command implementation serves the
/// audio room kit, the live room kit, and anything else that can do the same —
/// including a transport an app already owns.
abstract class UTDCommandTransport {
  /// Sends [data] to the room, or to [to] when a subset is given.
  Future<void> send(Map<String, dynamic> data, {List<String>? to});

  /// Every message the room delivers. Non-command messages are ignored.
  Stream<Map<String, dynamic>> get incoming;

  /// The local user's identity, or null before the room is joined.
  String? get localIdentity;

  /// The local user's display name, if the app publishes one.
  String? get localName => null;

  /// Builds a transport from the pieces a room controller already exposes, so
  /// wiring is a few lines and this package needs no dependency on any kit:
  ///
  /// ```dart
  /// UTDCueManager.instance.attach(
  ///   UTDCommandTransport.from(
  ///     send: (data, {to}) => controller.sendRoomMessage(data),
  ///     incoming: controller.dataStream,
  ///     localIdentity: () => controller.localIdentity,
  ///   ),
  /// );
  /// ```
  factory UTDCommandTransport.from({
    required Future<void> Function(Map<String, dynamic> data, {List<String>? to})
        send,
    required Stream<Map<String, dynamic>> incoming,
    required String? Function() localIdentity,
    String? Function()? localName,
  }) = _CallbackCommandTransport;
}

class _CallbackCommandTransport implements UTDCommandTransport {
  _CallbackCommandTransport({
    required Future<void> Function(Map<String, dynamic> data, {List<String>? to})
        send,
    required Stream<Map<String, dynamic>> incoming,
    required String? Function() localIdentity,
    String? Function()? localName,
  })  : _send = send,
        _incoming = incoming,
        _localIdentity = localIdentity,
        _localName = localName;

  final Future<void> Function(Map<String, dynamic> data, {List<String>? to})
      _send;
  final Stream<Map<String, dynamic>> _incoming;
  final String? Function() _localIdentity;
  final String? Function()? _localName;

  @override
  Future<void> send(Map<String, dynamic> data, {List<String>? to}) =>
      _send(data, to: to);

  @override
  Stream<Map<String, dynamic>> get incoming => _incoming;

  @override
  String? get localIdentity => _localIdentity();

  @override
  String? get localName => _localName?.call();
}
