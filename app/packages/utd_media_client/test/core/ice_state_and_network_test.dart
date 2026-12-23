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

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:utd_media_client/src/internal/events.dart';
import 'package:utd_media_client/utd_media_client.dart';
import '../mock/e2e_container.dart';

/// Telemetry needs two facts the engine already had and the app could not see: the ICE state of the peer connections, and the network
/// type. A drop is read from them: the path going `disconnected` then `failed` is the network; the signal lost with the path `connected`
/// is not.
void main() {
  group('RoomIceStateChangedEvent', () {
    late E2EContainer container;
    late Room room;
    final seen = <RoomIceStateChangedEvent>[];
    late Function() cancel;

    setUpAll(() async {
      container = E2EContainer();
      room = container.room;
      await container.connectRoom();
      cancel = room.events.on<RoomIceStateChangedEvent>(seen.add);
    });
    tearDownAll(() async {
      cancel();
      await container.dispose();
    });
    setUp(seen.clear);

    test('an engine ICE state reaches the room as an event with the previous state and the restart count', () async {
      room.engine.events.emit(const EngineIceStateEvent(state: 'connected', previous: 'checking', isPublisher: false, restarts: 0));
      room.engine.events.emit(const EngineIceStateEvent(state: 'disconnected', previous: 'connected', isPublisher: false, restarts: 1));
      await Future<void>.delayed(Duration.zero);
      expect(seen.map((e) => e.state), ['connected', 'disconnected']);
      expect(seen.last.previous, 'connected');
      expect(seen.last.restarts, 1);
      expect(seen.last.isPublisher, isFalse);
    });
  });

  group('UtdmNetwork', () {
    tearDown(UtdmNetwork.debugReset);

    test('the connectivity list becomes one of the engine words', () {
      expect(utdmNetworkTypeOf([ConnectivityResult.wifi]), 'wifi');
      expect(utdmNetworkTypeOf([ConnectivityResult.mobile]), 'cellular');
      expect(utdmNetworkTypeOf([ConnectivityResult.ethernet]), 'ethernet');
      expect(utdmNetworkTypeOf([ConnectivityResult.none]), 'none');
      expect(utdmNetworkTypeOf(const []), 'none');
      expect(utdmNetworkTypeOf([ConnectivityResult.vpn]), 'other');
      expect(utdmNetworkTypeOf([ConnectivityResult.mobile, ConnectivityResult.wifi]), 'wifi', reason: 'Wi-Fi wins over cellular');
    });

    test('a change of type is remembered for the window, a repeat of the same type is not a change', () {
      var clock = DateTime(2026, 11, 18, 12);
      UtdmNetwork.debugNote([ConnectivityResult.wifi], now: () => clock);
      expect(UtdmNetwork.type, 'wifi');
      expect(UtdmNetwork.changedWithin(), isFalse, reason: 'the first reading is not a change');
      UtdmNetwork.debugNote([ConnectivityResult.wifi]);
      expect(UtdmNetwork.changedWithin(), isFalse);
      clock = clock.add(const Duration(seconds: 5));
      UtdmNetwork.debugNote([ConnectivityResult.mobile]);
      expect(UtdmNetwork.type, 'cellular');
      expect(UtdmNetwork.changedWithin(), isTrue);
      clock = clock.add(const Duration(seconds: 31));
      expect(UtdmNetwork.changedWithin(), isFalse, reason: 'older than 30 s');
    });
  });
}
