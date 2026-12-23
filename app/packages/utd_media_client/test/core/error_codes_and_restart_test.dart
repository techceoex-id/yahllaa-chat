// Copyright 2026 UTD Software Solutions.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

@Timeout(Duration(seconds: 5))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:utd_media_client/src/core/signal_client.dart';
import 'package:utd_media_client/src/proto/utd_rtc.pb.dart' as lk_rtc;
import 'package:utd_media_client/src/support/region_url_provider.dart';
import 'package:utd_media_client/src/support/websocket.dart';
import 'package:utd_media_client/utd_media_client.dart';


class _RecordingSocket extends UtdmWebSocket {
  final sent = <List<int>>[];

  @override
  void send(List<int> data) => sent.add(data);
}

const exampleUri = 'ws://www.example.com';
const token = 'token';

void main() {
  group('UtdmErrorCode.fromBody', () {
    test('reads the engine refusal code', () {
      expect(
        UtdmErrorCode.fromBody('{"message":"x","code":"project_suspended_balance","retryable":false}'),
        UtdmErrorCode.projectSuspendedBalance,
      );
    });

    test('is null for anything that is not a refusal with a string code, and never throws', () {
      expect(UtdmErrorCode.fromBody(null), isNull);
      expect(UtdmErrorCode.fromBody(''), isNull);
      expect(UtdmErrorCode.fromBody('not json'), isNull);
      expect(UtdmErrorCode.fromBody('[1,2]'), isNull);
      expect(UtdmErrorCode.fromBody('{"message":"old engine, no code"}'), isNull);
      expect(UtdmErrorCode.fromBody('{"code":42}'), isNull);
      expect(UtdmErrorCode.fromBody('{"code":""}'), isNull);
    });

    test('the engine codes seen in real answers have constants', () {
      expect(UtdmErrorCode.fromBody('{"code":"media_update_failed"}'), UtdmErrorCode.mediaUpdateFailed);
      expect(UtdmErrorCode.fromBody('{"code":"rate_limited"}'), UtdmErrorCode.rateLimited);
    });

    test('an unknown code is passed through untouched (a newer engine)', () {
      expect(UtdmErrorCode.fromBody('{"code":"some_future_code"}'), 'some_future_code');
    });
  });

  group('UtdmException.code is additive', () {
    test('existing constructors still compile and carry no code', () {
      final e = ConnectException('boom', reason: ConnectionErrorReason.NotAllowed, statusCode: 403);
      expect(e.code, isNull);
      expect(e.message, 'boom');
      expect(e.statusCode, 403);
      expect(MediaConnectException().code, isNull);
      expect(TimeoutException().code, isNull);
    });

    test('toString is unchanged', () {
      final e = ConnectException('boom', reason: ConnectionErrorReason.NotAllowed, code: 'user_banned');
      expect(e.toString(), 'UTD Media Exception: [ConnectException] boom');
      expect(e.code, UtdmErrorCode.userBanned);
    });
  });

  test('isCloudUrl is false for every host, UTD Stream hosts included', () {
    expect(isCloudUrl(Uri.parse('wss://engine.udt-stream.com')), isFalse);
    expect(isCloudUrl(Uri.parse('wss://project.example-cloud.com')), isFalse);
  });

  // 2.10.0 decision (E0): a full restart must NOT send LEAVE. LEAVE reaches every existing app, and the engine
  // reads it as a participant leaving for good (live_ended / lost seat) before the same identity rejoins.
  test('closing the signal connection for a restart sends no LEAVE and closes the socket', () async {
    final socket = _RecordingSocket();
    final client = SignalClient((uri, {options, headers}) async => socket);
    await client.connect(
      exampleUri,
      token,
      connectOptions: const ConnectOptions(),
      roomOptions: const RoomOptions(),
    );

    await client.cleanUp();

    expect(socket.isDisposed, isTrue);
    for (final bytes in socket.sent) {
      final req = lk_rtc.SignalRequest.fromBuffer(bytes);
      expect(req.hasLeave(), isFalse, reason: 'cleanUp (used by restartConnection) must not send LEAVE');
    }
  });

  test('the explicit leave path still sends LEAVE', () async {
    final socket = _RecordingSocket();
    final client = SignalClient((uri, {options, headers}) async => socket);
    await client.connect(
      exampleUri,
      token,
      connectOptions: const ConnectOptions(),
      roomOptions: const RoomOptions(),
    );

    await client.sendLeave();

    expect(
      socket.sent.map((b) => lk_rtc.SignalRequest.fromBuffer(b)).any((r) => r.hasLeave()),
      isTrue,
    );
  });

  group('a refused connect reports the engine answer as a ConnectException', () {
    Future<(HttpServer, ConnectException?, Object?)> refused(List<int> body, {String type = 'application/json'}) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        req.response
          ..statusCode = 403
          ..headers.set('content-type', type)
          ..add(body);
        await req.response.close();
      });
      final client = SignalClient((uri, {options, headers}) async => throw const WebSocketException('refused'));
      try {
        await client.connect(
          'ws://127.0.0.1:${server.port}',
          'tok',
          connectOptions: const ConnectOptions(),
          roomOptions: const RoomOptions(),
        );
        return (server, null, null);
      } on ConnectException catch (e) {
        return (server, e, null);
      } catch (e) {
        return (server, null, e);
      }
    }

    test('the code comes from a JSON refusal body', () async {
      final (server, e, other) = await refused(utf8.encode('{"message":"m","code":"user_banned"}'));
      await server.close(force: true);
      expect(other, isNull);
      expect(e!.statusCode, 403);
      expect(e.code, UtdmErrorCode.userBanned);
    });

    test('a body that is not valid UTF-8 still gives a ConnectException (not a FormatException)', () async {
      final (server, e, other) = await refused([0xff, 0xfe, 0x7b, 0xc3], type: 'text/plain; charset=utf-8');
      await server.close(force: true);
      expect(other, isNull, reason: 'a FormatException must not replace the ConnectException');
      expect(e, isNotNull);
      expect(e!.statusCode, 403);
      expect(e.code, isNull);
    });
  });
}
