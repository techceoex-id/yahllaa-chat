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

import 'package:flutter_test/flutter_test.dart';

import 'package:utd_media_client/src/extensions.dart';
import 'package:utd_media_client/src/proto/utd_models.pb.dart' as lk_models;
import 'package:utd_media_client/utd_media_client.dart';

class _FakeAudio extends Fake implements LocalAudioTrack {
  @override
  EventsListener<TrackEvent> createListener({bool synchronized = false}) => EventsListener<TrackEvent>(EventsEmitter<TrackEvent>());

  @override
  void onDispose(Future<void> Function() func) {}
}

class _FakeVideo extends Fake implements LocalVideoTrack {
  @override
  EventsListener<TrackEvent> createListener({bool synchronized = false}) => EventsListener<TrackEvent>(EventsEmitter<TrackEvent>());

  @override
  void onDispose(Future<void> Function() func) {}
}

/// 2.10.2: one local track that cannot be published again after a full restart does not stop the ones after it, and the sources that
/// failed are on `lastRepublishFailures` (the room puts them on `RoomReconnectedEvent.republishFailed`).
void main() {
  late Room room;
  late LocalParticipant lp;
  setUp(() async {
    room = Room();
    lp = await LocalParticipant.createFromInfo(
      room: room,
      info: lk_models.ParticipantInfo(sid: 'PA_1', identity: 'me', name: 'me'),
    );
  });
  tearDown(() => room.dispose());

  LocalTrackPublication pubFake(String sid, TrackType type, TrackSource source, LocalTrack track) {
    final p = LocalTrackPublication(
      participant: lp,
      info: lk_models.TrackInfo(sid: sid, name: sid, source: source.toPBType(), type: type.toPBType()),
      track: track,
    );
    lp.trackPublications[sid] = p;
    return p;
  }

  test('the first track fails, the second is still published; the failure is named', () async {
    pubFake('TR_mic', TrackType.AUDIO, TrackSource.microphone, _FakeAudio());
    pubFake('TR_cam', TrackType.VIDEO, TrackSource.camera, _FakeVideo());
    final tried = <String>[];
    lp.debugPublishOne = (p) async {
      tried.add(p.sid);
      if (p.sid == 'TR_mic') throw StateError('addTransceiver(): track is null');
    };
    await lp.rePublishAllTracks();
    expect(tried, ['TR_mic', 'TR_cam'], reason: 'before 2.10.2 the first failure ended the loop');
    expect(lp.lastRepublishFailures, [TrackSource.microphone]);
  });

  test('every track works: no failures, and a later clean run clears an earlier one', () async {
    pubFake('TR_mic', TrackType.AUDIO, TrackSource.microphone, _FakeAudio());
    lp.debugPublishOne = (p) async => throw StateError('first run fails');
    await lp.rePublishAllTracks();
    expect(lp.lastRepublishFailures, [TrackSource.microphone]);
    pubFake('TR_mic2', TrackType.AUDIO, TrackSource.microphone, _FakeAudio());
    lp.debugPublishOne = (p) async {};
    await lp.rePublishAllTracks();
    expect(lp.lastRepublishFailures, isEmpty);
  });

  test('both fail: both named, in order', () async {
    pubFake('TR_mic', TrackType.AUDIO, TrackSource.microphone, _FakeAudio());
    pubFake('TR_cam', TrackType.VIDEO, TrackSource.camera, _FakeVideo());
    lp.debugPublishOne = (p) async => throw StateError('down');
    await lp.rePublishAllTracks();
    expect(lp.lastRepublishFailures, [TrackSource.microphone, TrackSource.camera]);
  });
}
