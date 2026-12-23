import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:utd_media_client/src/foreground_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  var answer = true;

  setUp(() {
    calls.clear();
    answer = true;
    UtdmForegroundService.debugIsAndroid = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(UtdmForegroundService.channel, (call) async {
      calls.add(call);
      if (call.method == 'start') return answer;
      if (call.method == 'isRunning') return answer;
      if (call.method == 'armLeave') return answer;
      return null;
    });
  });
  tearDown(() {
    UtdmForegroundService.debugIsAndroid = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(UtdmForegroundService.channel, null);
  });

  test('start sends the notification the app chose, and answers whether it started', () async {
    final ok = await UtdmForegroundService.start(const UtdmForegroundServiceConfig(
      title: 'In the room',
      text: 'Mic on',
      iconName: 'ic_stat',
      channelId: 'room',
      channelName: 'Room audio',
      notificationId: 7,
    ));
    expect(ok, isTrue);
    expect(calls.single.method, 'start');
    expect(calls.single.arguments, {
      'title': 'In the room',
      'text': 'Mic on',
      'iconName': 'ic_stat',
      'channelId': 'room',
      'channelName': 'Room audio',
      'notificationId': 7,
    });
  });

  test('the wake lock timeout is sent only when the app chose one', () async {
    await UtdmForegroundService.start(const UtdmForegroundServiceConfig(wakeLockTimeout: Duration(hours: 11)));
    expect((calls.single.arguments as Map)['wakeLockMs'], const Duration(hours: 11).inMilliseconds);
  });

  group('native leave on task removal', () {
    test('armLeave sends the url and the bearer to the service, and answers true', () async {
      final ok = await UtdmForegroundService.armLeave(url: 'https://engine.example.com/api/v1/rooms/r1/leave', bearer: 'tok');
      expect(ok, isTrue);
      expect(calls.single.method, 'armLeave');
      expect(calls.single.arguments, {'url': 'https://engine.example.com/api/v1/rooms/r1/leave', 'bearer': 'tok'});
    });

    test('a second armLeave replaces the first (a renewed token)', () async {
      await UtdmForegroundService.armLeave(url: 'https://e.example.com/a/leave', bearer: 'old');
      await UtdmForegroundService.armLeave(url: 'https://e.example.com/a/leave', bearer: 'new');
      expect(calls.map((c) => (c.arguments as Map)['bearer']), ['old', 'new']);
    });

    test('only https urls and a non-empty bearer are armed', () async {
      expect(await UtdmForegroundService.armLeave(url: 'http://e.example.com/a/leave', bearer: 't'), isFalse);
      expect(await UtdmForegroundService.armLeave(url: 'https://e.example.com/a/leave', bearer: ''), isFalse);
      expect(await UtdmForegroundService.armLeave(url: '', bearer: 't'), isFalse);
      expect(calls, isEmpty);
    });

    test('disarmLeave tells the service', () async {
      await UtdmForegroundService.disarmLeave();
      expect(calls.single.method, 'disarmLeave');
    });

    test('off Android nothing is sent and armLeave answers false', () async {
      UtdmForegroundService.debugIsAndroid = false;
      expect(await UtdmForegroundService.armLeave(url: 'https://e.example.com/a/leave', bearer: 't'), isFalse);
      await UtdmForegroundService.disarmLeave();
      expect(calls, isEmpty);
    });

    test('a missing plugin or a refusal is not an error', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(UtdmForegroundService.channel, null);
      expect(await UtdmForegroundService.armLeave(url: 'https://e.example.com/a/leave', bearer: 't'), isFalse);
      await UtdmForegroundService.disarmLeave();
    });
  });

  test('the native refusal of the microphone type reaches Dart, with whether the service still runs', () async {
    final seen = <bool>[];
    final sub = UtdmForegroundService.microphoneRefused.listen(seen.add);
    await UtdmForegroundService.handleNativeCall(const MethodCall('microphoneRefused', {'running': true}));
    await UtdmForegroundService.handleNativeCall(const MethodCall('microphoneRefused', {'running': false}));
    await Future<void>.delayed(Duration.zero);
    expect(seen, [true, false]);
    await sub.cancel();
  });

  test('the listener service (no microphone type) says so, and only then', () async {
    await UtdmForegroundService.start(const UtdmForegroundServiceConfig(microphone: false));
    expect((calls.single.arguments as Map)['microphone'], false);
  });

  test('the defaults carry no optional key and say nothing about a product', () async {
    await UtdmForegroundService.start();
    final args = calls.single.arguments as Map;
    expect(args.keys, ['title', 'text']);
    expect(args['title'], 'Voice room');
  });

  test('a refusal from the system is false, not an exception', () async {
    answer = false;
    expect(await UtdmForegroundService.start(), isFalse);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        UtdmForegroundService.channel, (call) async => throw PlatformException(code: 'SECURITY'));
    expect(await UtdmForegroundService.start(), isFalse);
    await UtdmForegroundService.stop();
  });

  test('stop and isRunning reach the platform', () async {
    await UtdmForegroundService.stop();
    expect(await UtdmForegroundService.isRunning, isTrue);
    expect(calls.map((c) => c.method), ['stop', 'isRunning']);
  });

  test('off Android nothing is called and the answers are false', () async {
    UtdmForegroundService.debugIsAndroid = false;
    expect(await UtdmForegroundService.start(), isFalse);
    await UtdmForegroundService.stop();
    expect(await UtdmForegroundService.isRunning, isFalse);
    expect(calls, isEmpty);
  });
}
