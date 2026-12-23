import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:utd_media_client/src/audio_processing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  Object? answer;

  setUp(() {
    calls.clear();
    answer = true;
    UtdmAudioProcessing.debugIsAndroid = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(UtdmAudioProcessing.channel, (call) async {
      calls.add(call);
      return answer;
    });
  });
  tearDown(() {
    UtdmAudioProcessing.debugIsAndroid = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(UtdmAudioProcessing.channel, null);
  });

  test('music mode is sent as on/off and answers whether the audio library took it', () async {
    expect(await UtdmAudioProcessing.setMusicMode(true), isTrue);
    expect(calls.single.method, 'setMusicMode');
    expect(calls.single.arguments, {'on': true});
    answer = false;
    expect(await UtdmAudioProcessing.setMusicMode(false), isFalse, reason: 'a library without the control answers false');
  });

  test('the state and the processor time come back as integers, or null when the library has none', () async {
    answer = 3;
    expect(await UtdmAudioProcessing.aiNsState(), 3);
    answer = 412;
    expect(await UtdmAudioProcessing.aiNsCpuUs(), 412);
    answer = null;
    expect(await UtdmAudioProcessing.aiNsState(), isNull);
  });

  test('the model and the echo-layer time come back as integers, or null', () async {
    answer = 2;
    expect(await UtdmAudioProcessing.aiNsModel(), 2);
    expect(calls.last.method, 'aiNsModel');
    answer = 130;
    expect(await UtdmAudioProcessing.aiResCpuUs(), 130);
    expect(calls.last.method, 'aiResCpuUs');
    answer = null;
    expect(await UtdmAudioProcessing.aiResCpuUs(), isNull);
  });

  test('the AiRes state comes back as an integer; its raw time and clock: -1 means not available', () async {
    answer = 2;
    expect(await UtdmAudioProcessing.aiResState(), 2);
    expect(calls.last.method, 'aiResState');
    answer = 0;
    expect(await UtdmAudioProcessing.aiResState(), 0, reason: '0 is a state, not "none"');
    answer = 700;
    expect(await UtdmAudioProcessing.aiResCpuRawUs(), 700);
    expect(calls.last.method, 'aiResCpuRawUs');
    answer = 55;
    expect(await UtdmAudioProcessing.aiResClockPercent(), 55);
    expect(calls.last.method, 'aiResClockPercent');
    answer = -1;
    expect(await UtdmAudioProcessing.aiResCpuRawUs(), isNull);
    expect(await UtdmAudioProcessing.aiResClockPercent(), isNull);
    answer = null;
    expect(await UtdmAudioProcessing.aiResState(), isNull);
  });

  test('the raw processor time and the clock percentage: -1 means not available', () async {
    answer = 1180;
    expect(await UtdmAudioProcessing.aiNsCpuRawUs(), 1180);
    expect(calls.last.method, 'aiNsCpuRawUs');
    answer = 38;
    expect(await UtdmAudioProcessing.aiNsClockPercent(), 38);
    expect(calls.last.method, 'aiNsClockPercent');
    answer = -1;
    expect(await UtdmAudioProcessing.aiNsCpuRawUs(), isNull);
    expect(await UtdmAudioProcessing.aiNsClockPercent(), isNull);
    answer = null;
    expect(await UtdmAudioProcessing.aiNsClockPercent(), isNull);
  });

  test('the two engine settings go to the audio library, only the ones given, and the answer says which it took', () async {
    answer = {'softwareVoiceProcessing': true, 'fieldTrials': false};
    final r = await UtdmAudioProcessing.configureEngine(softwareVoiceProcessing: true, fieldTrials: 'UTD-AiNs/Enabled/');
    expect(calls.single.method, 'configureEngine');
    expect(calls.single.arguments, {'softwareVoiceProcessing': true, 'fieldTrials': 'UTD-AiNs/Enabled/'});
    expect(r, {'softwareVoiceProcessing': true, 'fieldTrials': false}, reason: 'a library without the trials setter says false');
    calls.clear();
    await UtdmAudioProcessing.configureEngine(softwareVoiceProcessing: true);
    expect(calls.single.arguments, {'softwareVoiceProcessing': true}, reason: 'a null setting is not sent');
    calls.clear();
    expect(await UtdmAudioProcessing.configureEngine(), isEmpty);
    expect(calls, isEmpty, reason: 'nothing to set: nothing is sent');
  });

  test('the engine settings as the library holds them, and nothing on another platform or without the plugin', () async {
    answer = {'softwareVoiceProcessing': true, 'fieldTrials': 'UTD-AiNs/Enabled/'};
    expect(await UtdmAudioProcessing.engineConfig(), {'softwareVoiceProcessing': true, 'fieldTrials': 'UTD-AiNs/Enabled/'});
    UtdmAudioProcessing.debugIsAndroid = false;
    calls.clear();
    expect(await UtdmAudioProcessing.configureEngine(softwareVoiceProcessing: true), isEmpty);
    expect(await UtdmAudioProcessing.engineConfig(), isEmpty);
    expect(calls, isEmpty);
    UtdmAudioProcessing.debugIsAndroid = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(UtdmAudioProcessing.channel, null);
    expect(await UtdmAudioProcessing.configureEngine(softwareVoiceProcessing: true), isEmpty);
  });

  test('on another platform nothing reaches the channel', () async {
    UtdmAudioProcessing.debugIsAndroid = false;
    expect(await UtdmAudioProcessing.setMusicMode(true), isFalse);
    expect(await UtdmAudioProcessing.aiNsState(), isNull);
    expect(calls, isEmpty);
  });

  test('a plugin that is not there answers not available, never an error', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(UtdmAudioProcessing.channel, null);
    expect(await UtdmAudioProcessing.setMusicMode(true), isFalse);
    expect(await UtdmAudioProcessing.aiNsCpuUs(), isNull);
  });
}
