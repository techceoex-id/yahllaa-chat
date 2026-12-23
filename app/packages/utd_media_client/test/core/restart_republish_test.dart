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

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:utd_media_client/src/internal/events.dart';
import 'package:utd_media_client/utd_media_client.dart';

/// 2.10.2: after a FULL restart the engine re-publishes the local tracks and only then says the room is back (`RoomReconnectedEvent`).
/// A re-publish that failed (the local track was already gone: `addTransceiver(): track is null`) used to end the handler with an
/// exception BEFORE the event, so the room never said it was back although both peer connections were up: an app that waits for the
/// event stayed on "reconnecting" for as long as it ran (measured on a handset, 100 s+, 2026-11-22).
void main() {
  late Room room;
  late List<RoomEvent> seen;
  setUp(() {
    room = Room();
    seen = [];
    room.events.listen(seen.add);
  });
  tearDown(() => room.dispose());

  Future<void> restarted() async {
    room.engine.events.emit(const EngineRestartedEvent());
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  test('a re-publish that throws still ends in RoomReconnectedEvent', () async {
    room.debugRepublish = () async => throw StateError('addTransceiver(): track is null');
    await restarted();
    expect(seen.whereType<RoomReconnectedEvent>(), hasLength(1));
    expect(seen.whereType<RoomReconnectedEvent>().single.republishFailed, [TrackSource.unknown],
        reason: 'the event says something failed, so the app can publish again (P2-4 of the review)');
  });

  test('a re-publish that works: RoomReconnectedEvent after it, once', () async {
    var ran = false;
    room.debugRepublish = () async => ran = true;
    await restarted();
    expect(ran, isTrue);
    expect(seen.whereType<RoomReconnectedEvent>(), hasLength(1));
    expect(seen.whereType<RoomReconnectedEvent>().single.republishFailed, isEmpty);
  });

  test('the event comes AFTER the re-publish finished (a slow re-publish is waited for)', () async {
    final gate = Completer<void>();
    room.debugRepublish = () => gate.future;
    room.engine.events.emit(const EngineRestartedEvent());
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(seen.whereType<RoomReconnectedEvent>(), isEmpty);
    gate.complete();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(seen.whereType<RoomReconnectedEvent>(), hasLength(1));
  });
}
