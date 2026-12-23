/*
 * Copyright 2026 UTD Software Solutions.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */


package io.utd.media.plugin

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result

/**
 * The camera frame-rate minimum (`CameraCaptureOptions.frameRateMode`).
 *
 * WebRTC chooses the camera's auto-exposure frame-rate range itself, with the lowest minimum it can (usually 15 to 30 fps), so in weak
 * light the camera runs at about 16 fps. The UTD audio library has a static setting for the minimum, read when a camera session starts
 * (`org.webrtc.CameraEnumerationAndroid.setUtdMinFramerate`). It is looked up by name when called, so this plugin compiles and runs against
 * any library: when the setting is not there the answer is false and the camera opens as it always did.
 */
class UtdmCameraChannel(messenger: BinaryMessenger) : MethodCallHandler {
  private val channel = MethodChannel(messenger, CHANNEL).also { it.setMethodCallHandler(this) }

  override fun onMethodCall(call: MethodCall, result: Result) {
    when (call.method) {
      "setMinFrameRate" -> result.success(setMinFrameRate(CAMERA_CLASS, call.argument<Int>("minFps") ?: 0))
      else -> result.notImplemented()
    }
  }

  fun dispose() {
    channel.setMethodCallHandler(null)
  }

  companion object {
    const val CHANNEL = "utd_media_client/camera"
    private const val CAMERA_CLASS = "org.webrtc.CameraEnumerationAndroid"
    private const val SETTER = "setUtdMinFramerate"

    /** True when [className] has `setUtdMinFramerate(int)` and it took [minFps] (0 = leave the choice to WebRTC); false otherwise, never throws. */
    fun setMinFrameRate(className: String, minFps: Int): Boolean {
      return try {
        Class.forName(className).getMethod(SETTER, Integer.TYPE).invoke(null, minFps)
        true
      } catch (e: Throwable) {
        // A missing class or method (an older library) or any native failure must never reach the room: the setting is optional.
        false
      }
    }
  }
}
