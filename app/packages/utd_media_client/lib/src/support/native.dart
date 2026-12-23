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

import 'dart:async';

import 'package:flutter/services.dart' show MethodChannel, MethodCall;

import 'package:meta/meta.dart';

import '../logger.dart';
import '../managers/broadcast_manager.dart';
import 'native_audio.dart';

// Method channel methods to call native code.
class Native {
  @internal
  static final channel = _createChannel();

  static MethodChannel _createChannel() {
    final channel = MethodChannel('utd_media_client');
    channel.setMethodCallHandler(_handleMethodCall);
    return channel;
  }

  @internal
  static bool bypassVoiceProcessing = false;

  /// True when the engine was initialized with the field trial `UTD-MuteKeepsMic/Disabled/` (the server-side kill switch of the keep-open
  /// mute): the native library then stops the capture on a mute again, and Dart does the same (a mute of the microphone stops the track and the
  /// background guard does nothing). It is the ONLY way back to that behavior: an app has no option for it. Read at `UtdmClient.initialize`, like every engine option: a change needs a new process.
  @internal
  static bool muteKeepsMicDisabled = false;

  /// When true, the automatic Android audio configuration applied on connect
  /// uses the media profile (`MODE_NORMAL` + `music` stream) instead of the
  /// communication profile, exactly like [bypassVoiceProcessing] does — but
  /// WITHOUT disabling WebRTC's software audio processing: capture constraints
  /// (echoCancellation / noiseSuppression / autoGainControl) keep following
  /// [AudioCaptureOptions]. Use this for media-style rooms that must stay out
  /// of the OS telephony profile but still need software AEC/NS/AGC on the mic.
  @internal
  static bool useMediaAudioProfile = false;

  /// When true (and the media profile is on), a participant who holds a local
  /// microphone track STAYS on the media profile (`MODE_NORMAL` + music stream)
  /// instead of being switched to the communication profile. Set through
  /// `UtdmClient.initialize(mediaProfileWhilePublishing: true)`; off by default
  /// so an app that does not ask keeps the behavior it was published with.
  @internal
  static bool mediaProfileWhilePublishing = false;

  @internal
  static Future<bool> configureAudio(NativeAudioConfiguration configuration) async {
    try {
      final result = await channel.invokeMethod<bool>(
        'configureNativeAudio',
        configuration.toMap(),
      );
      return result == true;
    } catch (error) {
      logger.warning('configureNativeAudio did throw $error');
      return false;
    }
  }

  @internal
  static Future<bool> startVisualizer(
    String trackId, {
    bool isCentered = true,
    int barCount = 7,
    String visualizerId = '',
    bool smoothTransition = true,
  }) async {
    try {
      final result = await channel.invokeMethod<bool>(
        'startVisualizer',
        <String, dynamic>{
          'trackId': trackId,
          'isCentered': isCentered,
          'barCount': barCount,
          'visualizerId': visualizerId,
          'smoothTransition': smoothTransition,
        },
      );
      return result == true;
    } catch (error) {
      logger.warning('startVisualizer did throw $error');
      return false;
    }
  }

  @internal
  static Future<void> stopVisualizer(String trackId, {required String visualizerId}) async {
    try {
      await channel.invokeMethod<void>(
        'stopVisualizer',
        <String, dynamic>{
          'trackId': trackId,
          'visualizerId': visualizerId,
        },
      );
    } catch (error) {
      logger.warning('stopVisualizer did throw $error');
    }
  }

  @internal
  static Future<bool> startAudioRenderer({
    required String trackId,
    required String rendererId,
    required Map<String, dynamic> format,
  }) async {
    try {
      final result = await channel.invokeMethod<bool>(
        'startAudioRenderer',
        <String, dynamic>{
          'trackId': trackId,
          'rendererId': rendererId,
          'format': format,
        },
      );
      return result == true;
    } catch (error) {
      logger.warning('startAudioRenderer did throw $error');
      return false;
    }
  }

  @internal
  static Future<void> stopAudioRenderer({
    required String rendererId,
  }) async {
    try {
      await channel.invokeMethod<void>(
        'stopAudioRenderer',
        <String, dynamic>{
          'rendererId': rendererId,
        },
      );
    } catch (error) {
      logger.warning('stopAudioRenderer did throw $error');
    }
  }

  /// Returns OS's version as a string
  /// Currently only for iOS, macOS
  @internal
  static Future<String?> osVersionString() async {
    try {
      return await channel.invokeMethod<String>(
        'osVersionString',
        <String, dynamic>{},
      );
    } catch (error) {
      logger.warning('appleOSVersionString did throw error: ${error}');
    }
    return null;
  }

  static Future<dynamic> _handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case 'broadcastStateChanged':
        if (call.arguments is! bool) {
          logger.warning('broadcastStateChanged did not receive bool');
          return null;
        }
        _broadcastStateChanged(call.arguments as bool);
        return null;
      default:
        logger.warning('Method ${call.method} is not implemented.');
        return null;
    }
  }

  static void _broadcastStateChanged(bool isBroadcasting) {
    BroadcastManager().broadcastStateChanged(isBroadcasting);
  }

  @internal
  static Future<void> broadcastRequestActivation() async {
    try {
      await channel.invokeMethod('broadcastRequestActivation', <String, dynamic>{});
    } catch (error) {
      logger.warning('broadcastRequestActivation did throw error: ${error}');
    }
  }

  @internal
  static Future<void> broadcastRequestStop() async {
    try {
      await channel.invokeMethod('broadcastRequestStop', <String, dynamic>{});
    } catch (error) {
      logger.warning('broadcastRequestStop did throw error: ${error}');
    }
  }
}

// Initialize the channel before first reference so method calls can be handled.
// ignore: unused_element
final _channelInitializer = Native.channel;
