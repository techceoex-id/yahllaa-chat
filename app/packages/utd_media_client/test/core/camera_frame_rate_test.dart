import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:utd_media_client/src/camera_frame_rate.dart';
import 'package:utd_media_client/utd_media_client.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  Object? answer;

  setUp(() {
    calls.clear();
    answer = true;
    UtdmCameraFrameRate.debugIsAndroid = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(UtdmCameraFrameRate.channel, (call) async {
      calls.add(call);
      if (answer is PlatformException) throw answer! as PlatformException;
      return answer;
    });
  });
  tearDown(() {
    UtdmCameraFrameRate.debugIsAndroid = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(UtdmCameraFrameRate.channel, null);
  });

  test('the three modes send 24, 30 and 0 (0 = leave the choice to WebRTC)', () async {
    expect(CameraFrameRateMode.balanced.minFps, 24);
    expect(CameraFrameRateMode.steady.minFps, 30);
    expect(CameraFrameRateMode.auto.minFps, 0);
    for (final mode in CameraFrameRateMode.values) {
      calls.clear();
      expect(await UtdmCameraFrameRate.apply(mode), isTrue);
      expect(calls.single.method, 'setMinFrameRate');
      expect(calls.single.arguments, {'minFps': mode.minFps});
    }
  });

  test('the default of the camera options is auto (no change for an upgrading app), and copyWith keeps or changes it', () {
    expect(const CameraCaptureOptions().frameRateMode, CameraFrameRateMode.auto);
    const steady = CameraCaptureOptions(frameRateMode: CameraFrameRateMode.steady);
    expect(steady.copyWith(maxFrameRate: 24).frameRateMode, CameraFrameRateMode.steady);
    expect(steady.copyWith(frameRateMode: CameraFrameRateMode.auto).frameRateMode, CameraFrameRateMode.auto);
  });

  test('the constraints sent to getUserMedia do not change with the mode', () {
    final a = const CameraCaptureOptions(frameRateMode: CameraFrameRateMode.auto).toMediaConstraintsMap();
    final b = const CameraCaptureOptions(frameRateMode: CameraFrameRateMode.steady).toMediaConstraintsMap();
    expect(a, b);
  });

  test('a library without the setting answers false, and nothing is thrown', () async {
    answer = false;
    expect(await UtdmCameraFrameRate.apply(CameraFrameRateMode.balanced), isFalse);
    answer = PlatformException(code: 'x');
    expect(await UtdmCameraFrameRate.apply(CameraFrameRateMode.balanced), isFalse);
  });

  test('another platform: no call at all', () async {
    UtdmCameraFrameRate.debugIsAndroid = false;
    expect(await UtdmCameraFrameRate.apply(CameraFrameRateMode.balanced), isFalse);
    expect(calls, isEmpty);
  });

  orderTests();
}

// Order of the calls in LocalTrack.createStream, and the options of a camera flip.
void orderTests() {
  group('createStream', () {
    final log = <String>[];
    setUp(() {
      log.clear();
      UtdmCameraFrameRate.debugIsAndroid = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(UtdmCameraFrameRate.channel, (call) async {
        log.add('native:${call.arguments['minFps']}');
        return true;
      });
      LocalTrack.debugGetUserMedia = (constraints) async {
        log.add('getUserMedia');
        throw StateError('stop here');
      };
    });
    tearDown(() {
      LocalTrack.debugGetUserMedia = null;
      UtdmCameraFrameRate.debugIsAndroid = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(UtdmCameraFrameRate.channel, null);
    });

    test('a camera track sets the minimum BEFORE getUserMedia', () async {
      await expectLater(LocalTrack.createStream(const CameraCaptureOptions(frameRateMode: CameraFrameRateMode.balanced)), throwsStateError);
      expect(log, ['native:24', 'getUserMedia']);
    });

    test('the default is sent as 0 (the WebRTC choice)', () async {
      await expectLater(LocalTrack.createStream(const CameraCaptureOptions()), throwsStateError);
      expect(log, ['native:0', 'getUserMedia']);
    });

    test('a microphone track does not touch the camera setting', () async {
      await expectLater(LocalTrack.createStream(const AudioCaptureOptions()), throwsStateError);
      expect(log, ['getUserMedia']);
    });
  });

  test('flipping the camera keeps the frame-rate mode', () {
    const o = CameraCaptureOptions(frameRateMode: CameraFrameRateMode.steady);
    final flipped = LocalVideoTrackExt.cameraPositionOptions(o, CameraPosition.back);
    expect(flipped.frameRateMode, CameraFrameRateMode.steady);
    expect(flipped.cameraPosition, CameraPosition.back);
  });
}
