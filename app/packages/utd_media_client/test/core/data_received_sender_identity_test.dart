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

@Timeout(Duration(seconds: 10))
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:utd_media_client/src/internal/events.dart';
import 'package:utd_media_client/src/proto/utd_models.pb.dart' as lk_models;
import 'package:utd_media_client/utd_media_client.dart';
import '../mock/e2e_container.dart';
import '../mock/test_data.dart';
import 'signal_client_test.dart';

/// `DataReceivedEvent.participant` is looked up by the identity on the packet, so it is null whenever the room
/// has no entry for the sender at that moment, which is indistinguishable from data sent by the Server API.
/// `senderIdentity` carries the packet's own identity, so a receiver can tell the two apart.
void main() {
  late E2EContainer container;
  late Room room;
  final received = <DataReceivedEvent>[];
  late Function() cancel;

  setUpAll(() async {
    container = E2EContainer();
    room = container.room;
    await container.connectRoom();
    // A remote participant joins, so there is one the room genuinely knows.
    container.wsConnector.onData(participantJoinResponse.writeToBuffer());
    await room.events.waitFor<ParticipantConnectedEvent>(duration: const Duration(seconds: 2));
    cancel = room.events.on<DataReceivedEvent>(received.add);
  });

  tearDownAll(() async {
    cancel();
    await container.dispose();
  });

  setUp(received.clear);

  void emit(String identity, String text, {String? topic}) {
    room.engine.events.emit(EngineDataPacketReceivedEvent(
      packet: lk_models.UserPacket(payload: utf8.encode(text), topic: topic),
      kind: lk_models.DataPacket_Kind.RELIABLE,
      identity: identity,
    ));
  }

  test('a sender the room knows: participant is resolved AND senderIdentity is set (existing behaviour kept)', () async {
    emit(remoteParticipantData.identity, 'from a known participant', topic: 't1');
    await Future<void>.delayed(Duration.zero);

    final e = received.single;
    expect(e.participant, isNotNull);
    expect(e.participant!.identity, remoteParticipantData.identity);
    expect(e.senderIdentity, remoteParticipantData.identity);
    expect(utf8.decode(e.data), 'from a known participant');
    expect(e.topic, 't1');
  });

  test('a sender the room has no entry for: participant is null, but senderIdentity still names him', () async {
    emit('ghost-who-just-left', 'from someone the map has forgotten');
    await Future<void>.delayed(Duration.zero);

    final e = received.single;
    expect(e.participant, isNull, reason: 'unchanged: the lookup still finds nobody');
    expect(e.senderIdentity, 'ghost-who-just-left', reason: 'the identity on the packet survives');
    expect(utf8.decode(e.data), 'from someone the map has forgotten');
  });

  test('data sent from the Server API carries no identity: participant and senderIdentity are both null', () async {
    emit('', 'from the server');
    await Future<void>.delayed(Duration.zero);

    final e = received.single;
    expect(e.participant, isNull);
    expect(e.senderIdentity, isNull);
  });

  test('a DataReceivedEvent built without senderIdentity still compiles and defaults to null (no breaking change)', () {
    const e = DataReceivedEvent(participant: null, data: [1], topic: null);

    expect(e.senderIdentity, isNull);
  });
}
