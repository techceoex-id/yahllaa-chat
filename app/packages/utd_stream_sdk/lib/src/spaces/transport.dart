import 'dart:async';
import 'dart:typed_data';

import 'package:web_socket_channel/web_socket_channel.dart';

/// One open connection to a shard. Every WebSocket message is one whole protocol message.
abstract class CityConnection {
  /// The messages from the shard. Ends when the connection is closed (by either side).
  Stream<Uint8List> get messages;

  void send(Uint8List message);
  Future<void> close();
}

abstract class CityTransport {
  Future<CityConnection> connect(String url);
}

/// The real transport: a WebSocket (works on mobile, desktop and web).
class WebSocketCityTransport implements CityTransport {
  const WebSocketCityTransport({this.connectTimeout = const Duration(seconds: 8)});
  final Duration connectTimeout;

  @override
  Future<CityConnection> connect(String url) async {
    final ch = WebSocketChannel.connect(Uri.parse(url));
    await ch.ready.timeout(connectTimeout, onTimeout: () {
      ch.sink.close();
      throw TimeoutException('the shard did not accept the connection', connectTimeout);
    });
    return _Ws(ch);
  }
}

class _Ws implements CityConnection {
  _Ws(this._ch);
  final WebSocketChannel _ch;

  @override
  Stream<Uint8List> get messages => _ch.stream.where((m) => m is List<int>).map((m) => m is Uint8List ? m : Uint8List.fromList(m as List<int>));

  @override
  void send(Uint8List message) => _ch.sink.add(message);

  @override
  Future<void> close() async {
    try {
      await _ch.sink.close();
    } catch (_) {}
  }
}
