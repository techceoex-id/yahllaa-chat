import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:utd_media_client/src/hardware/hardware.dart';
import 'package:utd_media_client/src/support/native.dart';
import 'package:utd_media_client/src/track/audio_management.dart';

/// After the audio configuration is re-applied on the media profile, the output goes back to the loudspeaker (or a connected
/// Bluetooth / wired headset), never to the earpiece by itself, unless the app chose otherwise.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <String>[];

  setUp(() {
    calls.clear();
    Native.bypassVoiceProcessing = false;
    Native.useMediaAudioProfile = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('FlutterWebRTC.Method'), (call) async {
      calls.add(call.method);
      if (call.method == 'getSources') return <String, dynamic>{'sources': <dynamic>[]};
      return null;
    });
  });
  tearDown(() {
    Native.useMediaAudioProfile = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('FlutterWebRTC.Method'), null);
  });

  test('on the media profile the room is put back on the speaker / headset route', () async {
    await reassertMediaRoute();
    expect(calls.where((c) => c.startsWith('enableSpeakerphone')), ['enableSpeakerphoneButPreferBluetooth']);
  });

  test('without the media profile (a call) nothing is touched', () async {
    Native.useMediaAudioProfile = false;
    await reassertMediaRoute();
    expect(calls.where((c) => c.startsWith('enableSpeakerphone')), isEmpty);
  });

  test('an app that chose the earpiece keeps it', () async {
    Hardware.instance.debugPreferSpeakerOutput = false;
    addTearDown(() => Hardware.instance.debugPreferSpeakerOutput = true);
    calls.clear();
    await reassertMediaRoute();
    expect(calls.where((c) => c.startsWith('enableSpeakerphone')), isEmpty);
  });
}
