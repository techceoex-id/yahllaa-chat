import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:utd_media_client/utd_media_client.dart';

/// The Dart side of the music player of the audio library (Android): the calls it sends, the events it reads, the limits it enforces.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  late StreamController<dynamic> events;
  var answers = <String, Object?>{};

  setUp(() {
    calls.clear();
    answers = {};
    UtdmMusicPlayer.debugIsAndroid = true;
    events = StreamController<dynamic>.broadcast();
    messenger.setMockMethodCallHandler(UtdmMusicPlayer.channel, (call) async {
      calls.add(call);
      return answers[call.method];
    });
    messenger.setMockStreamHandler(
      UtdmMusicPlayer.eventChannel,
      MockStreamHandler.inline(onListen: (arguments, sink) {
        events.stream.listen(sink.success);
      }),
    );
    UtdmMusicPlayer.instance.status.value = const UtdmMusicStatus();
  });

  tearDown(() async {
    await UtdmMusicPlayer.instance.debugReset();
    UtdmMusicPlayer.debugIsAndroid = null;
    messenger.setMockMethodCallHandler(UtdmMusicPlayer.channel, null);
    messenger.setMockStreamHandler(UtdmMusicPlayer.eventChannel, null);
    await events.close();
  });

  final player = UtdmMusicPlayer.instance;

  test('it is one player for the whole process', () {
    expect(identical(UtdmMusicPlayer.instance, player), isTrue);
  });

  test('every call goes to the channel under the library name, with its argument', () async {
    await player.load('/sdcard/a.mp3');
    await player.play();
    await player.pause();
    await player.resume();
    await player.stop();
    await player.seekTo(1500);
    await player.setLoopCount(-1);
    await player.setLocalVolume(0.5);
    await player.setPublishVolume(0.25);
    await player.setPublishEnabled(true);
    expect([for (final c in calls) c.method], ['load', 'play', 'pause', 'resume', 'stop', 'seekTo', 'setLoopCount', 'setLocalVolume', 'setPublishVolume', 'setPublishEnabled']);
    expect(calls[0].arguments, {'uri': '/sdcard/a.mp3'});
    expect(calls[5].arguments, {'ms': 1500});
    expect(calls[6].arguments, {'n': -1});
    expect(calls[7].arguments, {'v': 0.5});
    expect(calls[8].arguments, {'v': 0.25});
    expect(calls[9].arguments, {'on': true});
  });

  test('volumes are kept between 0 and 1 (NaN is silence); the position is never negative; the loop count is never below -1', () async {
    await player.setLocalVolume(3);
    await player.setPublishVolume(-1);
    await player.setLocalVolume(double.nan);
    await player.seekTo(-50);
    await player.setLoopCount(-7);
    expect(calls[0].arguments, {'v': 1.0});
    expect(calls[1].arguments, {'v': 0.0});
    expect(calls[2].arguments, {'v': 0.0});
    expect(calls[3].arguments, {'ms': 0});
    expect(calls[4].arguments, {'n': -1});
  });

  test('load refuses an empty address and sends nothing', () async {
    await expectLater(player.load('  '), throwsArgumentError);
    expect(calls, isEmpty);
  });

  test('the readings come from the library: position, duration and the state with its number', () async {
    answers = {'getPositionMs': 1234, 'getDurationMs': 200000, 'getState': 3};
    expect(await player.getPositionMs(), 1234);
    expect(await player.getDurationMs(), 200000);
    expect(await player.getState(), UtdmMusicState.playing);
  });

  test('the states and the errors are numbered as the library numbers them; an unknown number is an error', () {
    expect([for (var i = 0; i < 7; i++) UtdmMusicState.fromCode(i)], UtdmMusicState.values);
    expect(UtdmMusicState.fromCode(3), UtdmMusicState.playing);
    expect(UtdmMusicState.fromCode(99), UtdmMusicState.error);
    expect(UtdmMusicError.fromCode(0), UtdmMusicError.none);
    expect(UtdmMusicError.fromCode(1), UtdmMusicError.unsupportedFormat);
    expect(UtdmMusicError.fromCode(2), UtdmMusicError.openFailed);
    expect(UtdmMusicError.fromCode(3), UtdmMusicError.decoderFailed);
    expect(UtdmMusicError.fromCode(4), UtdmMusicError.engineNotBuilt);
  });

  test('the events of the channel are decoded: state with its error, position, completed; anything else is ignored', () async {
    final seen = <UtdmMusicEvent>[];
    final sub = player.events.listen(seen.add);
    await Future<void>.delayed(Duration.zero);
    events.add({'event': 'state', 'state': 6, 'error': 4});
    events.add({'event': 'position', 'positionMs': 250, 'durationMs': 90000});
    events.add({'event': 'completed'});
    events.add({'event': 'nonsense'});
    events.add('not a map');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(seen, hasLength(3));
    expect(seen[0], isA<UtdmMusicStateChanged>().having((e) => e.state, 'state', UtdmMusicState.error).having((e) => e.error, 'error', UtdmMusicError.engineNotBuilt));
    expect(seen[1], isA<UtdmMusicPosition>().having((e) => e.positionMs, 'ms', 250).having((e) => e.durationMs, 'duration', 90000));
    expect(seen[2], isA<UtdmMusicCompleted>());
    await sub.cancel();
  });

  test('the status follows the events: loaded, playing with its position, completed back at the start, error with its reason', () async {
    player.follow();
    await Future<void>.delayed(Duration.zero);
    events.add({'event': 'state', 'state': 2, 'error': 0});
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(player.status.value.hasMedia, isTrue);
    events.add({'event': 'state', 'state': 3, 'error': 0});
    events.add({'event': 'position', 'positionMs': 4000, 'durationMs': 180000});
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(player.status.value, const UtdmMusicStatus(state: UtdmMusicState.playing, positionMs: 4000, durationMs: 180000));
    events.add({'event': 'completed'});
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(player.status.value.state, UtdmMusicState.stopped);
    expect(player.status.value.positionMs, 0);
    expect(player.status.value.hasMedia, isTrue, reason: 'the file is still loaded after it played to its end');
    events.add({'event': 'state', 'state': 6, 'error': 1});
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(player.status.value.error, UtdmMusicError.unsupportedFormat);
    expect(player.status.value.hasMedia, isFalse);
    events.add({'event': 'state', 'state': 0, 'error': 0});
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(player.status.value, const UtdmMusicStatus());
  });

  group('where the player does not exist', () {
    setUp(() => UtdmMusicPlayer.debugIsAndroid = false);

    test('it says it is not available: load throws, everything else does nothing and answers zero or idle, and no event comes', () async {
      expect(UtdmMusicPlayer.isAvailable, isFalse);
      await expectLater(player.load('x.mp3'), throwsA(isA<UtdmMusicUnavailableException>()));
      await player.play();
      await player.setLocalVolume(0.5);
      expect(calls, isEmpty);
      expect(await player.getPositionMs(), 0);
      expect(await player.getState(), UtdmMusicState.idle);
      expect(await player.events.isEmpty, isTrue);
    });
  });

  test('a build of the plugin without the player does not crash the app', () async {
    messenger.setMockMethodCallHandler(UtdmMusicPlayer.channel, null);
    await player.play();
    expect(await player.getPositionMs(), 0);
  });
}
