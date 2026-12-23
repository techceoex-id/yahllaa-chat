import 'package:flutter_test/flutter_test.dart';
import 'package:utd_media_client/src/audio_processing.dart';
import 'package:utd_media_client/src/support/native.dart';
import 'package:utd_media_client/src/utdm_client.dart';

/// `UtdmClient.initialize` hands the two engine settings to the audio library BEFORE the native engine is built (it is built once per
/// process: a setting that arrives later changes nothing), and sends `softwareVoiceProcessing: true`, never false.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final order = <String>[];
  final configured = <Map<Object?, Object?>>[];
  Map<String, dynamic>? nativeOptions;

  setUp(() {
    order.clear();
    configured.clear();
    nativeOptions = null;
    UtdmClient.debugIsAndroid = true;
    UtdmAudioProcessing.debugIsAndroid = true;
    UtdmClient.debugNativeInitialize = (options) async {
      order.add('native-initialize');
      nativeOptions = options;
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(UtdmAudioProcessing.channel, (call) async {
      if (call.method == 'configureEngine') {
        order.add('configureEngine');
        configured.add(Map<Object?, Object?>.from(call.arguments as Map));
        return {'softwareVoiceProcessing': true, 'fieldTrials': true};
      }
      return null;
    });
  });
  tearDown(() {
    Native.muteKeepsMicDisabled = false;
    UtdmClient.debugIsAndroid = null;
    UtdmClient.debugNativeInitialize = null;
    UtdmAudioProcessing.debugIsAndroid = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(UtdmAudioProcessing.channel, null);
  });

  test('the engine settings reach the audio library before the engine is built, as true and as the sanitized trials', () async {
    await UtdmClient.initialize(mediaAudioProfile: true, fieldTrials: 'UTD-AiNs/Enabled,model:rnnoise,floor:20/Other/On/');
    expect(order, ['configureEngine', 'native-initialize'], reason: 'configureEngine first: the engine is built once');
    expect(configured.single['softwareVoiceProcessing'], true);
    expect(configured.single['fieldTrials'], 'UTD-AiNs/Enabled,model:rnnoise,floor:20/', reason: 'only UTD- keys leave Dart');
    expect(nativeOptions!['softwareVoiceProcessing'], true, reason: 'a fork of the plugin still reads the same keys');
  });

  test('without software voice processing nothing about it is sent, and false is never sent', () async {
    await UtdmClient.initialize();
    expect(configured.single.containsKey('softwareVoiceProcessing'), isFalse, reason: 'only the default AI NS trial goes');
    expect(configured.single['fieldTrials'], UtdmClient.defaultAiNsTrial);
    expect(order, ['configureEngine', 'native-initialize']);
    expect(nativeOptions!.containsKey('softwareVoiceProcessing'), isFalse);
  });

  test('the AI NS kill switch from the server reaches the audio library instead of the default', () async {
    await UtdmClient.initialize(mediaAudioProfile: true, fieldTrials: 'UTD-AiNs/Disabled/');
    expect(configured.single['fieldTrials'], 'UTD-AiNs/Disabled/');
  });

  test('2.12.0: the per-model opt-out (preferPlatformVoiceProcessing) no longer keeps the audio library out', () async {
    await UtdmClient.initialize(mediaAudioProfile: true, preferPlatformVoiceProcessing: true);
    expect(order, ['configureEngine', 'native-initialize']);
    expect(configured.single['softwareVoiceProcessing'], true);
    expect(nativeOptions!['softwareVoiceProcessing'], true);
  });

  test('the trials alone are enough to call the audio library', () async {
    await UtdmClient.initialize(fieldTrials: 'UTD-AiNs/Enabled/');
    expect(configured.single.containsKey('softwareVoiceProcessing'), isFalse);
    expect(configured.single['fieldTrials'], 'UTD-AiNs/Enabled/');
    expect(order, ['configureEngine', 'native-initialize']);
  });

  test('the kill switch sets the Dart flag too (the old mute: the capture stops on a mute); without it the flag is off', () async {
    await UtdmClient.initialize(mediaAudioProfile: true, fieldTrials: 'UTD-AiNs/Enabled/');
    expect(Native.muteKeepsMicDisabled, isFalse);
    await UtdmClient.initialize(mediaAudioProfile: true, fieldTrials: 'UTD-MuteKeepsMic/Disabled/');
    expect(Native.muteKeepsMicDisabled, isTrue);
    await UtdmClient.initialize(mediaAudioProfile: true);
    expect(Native.muteKeepsMicDisabled, isFalse, reason: 'read at every initialize');
  });

  test('the mute kill switch (UTD-MuteKeepsMic/Disabled/) reaches the audio library as it is written', () async {
    await UtdmClient.initialize(mediaAudioProfile: true, fieldTrials: 'UTD-MuteKeepsMic/Disabled/');
    expect(configured.single['fieldTrials'], 'UTD-MuteKeepsMic/Disabled/${UtdmClient.defaultAiNsTrial}');
    expect(order, ['configureEngine', 'native-initialize']);
  });
}
