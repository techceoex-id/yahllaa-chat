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

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// How low the camera may let its frame rate fall in dim light (Android).
///
/// The camera's auto-exposure lengthens the exposure when the light is weak, and a longer exposure means fewer frames. The range of frame
/// rates it may use is chosen when the camera opens. By default the native WebRTC library picks the range with the LOWEST minimum (usually
/// 15 to 30 fps): in a dim room the camera then runs at about 16 fps, even though 30 was requested. This option asks for a higher minimum.
///
/// The cost of a higher minimum is a shorter exposure, so the sensor raises its gain (ISO) and the picture is noisier in weak light. Measured
/// on a Samsung SM-A175F in a dark room (front camera, 960x720): [auto] 16 fps at ISO 1314, [balanced] 25 fps at ISO 1395, [steady] 30 fps at
/// ISO 4000.
///
/// Only Android reads it, and only when the app runs on a UTD audio library build that carries the camera setting; on iOS, on the web and
/// on an older build it changes nothing. The default is [auto]: an app that does not set it behaves exactly as before.
enum CameraFrameRateMode {
  /// A minimum of 24 fps: the camera keeps 24 to 30 fps in dim light (about 25 measured) and the noise stays moderate.
  balanced(24),

  /// A fixed 30 fps: the smoothest picture, and the most noise in dim light.
  steady(30),

  /// Leave the choice to WebRTC (the behavior of media_client 2.12.2 and earlier, and the default): the lowest minimum, so about 16 fps in a dim room and the
  /// least noise.
  auto(0);

  const CameraFrameRateMode(this.minFps);

  /// The minimum frame rate asked of the camera, or 0 when the choice is left to WebRTC.
  final int minFps;
}

/// Hands the camera frame-rate minimum to the native library, before a camera track is created. Internal: an app sets
/// [CameraCaptureOptions.frameRateMode] instead.
class UtdmCameraFrameRate {
  UtdmCameraFrameRate._();

  /// Test seam.
  @visibleForTesting
  static MethodChannel channel = const MethodChannel('utd_media_client/camera');

  /// Test seam: pretend to be on Android.
  @visibleForTesting
  static bool? debugIsAndroid;

  static bool get _android => debugIsAndroid ?? (!kIsWeb && Platform.isAndroid);

  /// Sets the minimum for the next camera session (process wide: the last value wins, and a camera switch or restart uses the value
  /// current at that moment). True when the native library took it; false on another platform, on a library without the setting, or on any
  /// error: the camera then opens as it always did, and nothing reaches the app.
  static Future<bool> apply(CameraFrameRateMode mode) async {
    if (!_android) return false;
    try {
      return await channel.invokeMethod<bool>('setMinFrameRate', {'minFps': mode.minFps}) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
