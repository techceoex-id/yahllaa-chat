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

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result

/** The Dart side of [UtdmForegroundService]: `start`, `stop`, `isRunning`. */
class UtdmForegroundChannel(private val context: Context, messenger: BinaryMessenger) : MethodCallHandler {
  private val channel = MethodChannel(messenger, CHANNEL).also { it.setMethodCallHandler(this) }

  init {
    // The service tells Dart when the system refused the microphone type, so the app can take the user off the microphone.
    UtdmForegroundService.onMicrophoneRefused = { stillRunning ->
      Handler(Looper.getMainLooper()).post { channel.invokeMethod("microphoneRefused", mapOf("running" to stillRunning)) }
    }
  }

  override fun onMethodCall(call: MethodCall, result: Result) {
    when (call.method) {
      "start" -> result.success(
        UtdmForegroundService.start(
          context,
          title = call.argument<String>("title") ?: "",
          text = call.argument<String>("text") ?: "",
          iconName = call.argument<String>("iconName"),
          channelId = call.argument<String>("channelId"),
          channelName = call.argument<String>("channelName"),
          notificationId = call.argument<Int>("notificationId"),
          microphone = call.argument<Boolean>("microphone") ?: true,
          wakeLockMs = call.argument<Number>("wakeLockMs")?.toLong(),
        ),
      )
      "stop" -> {
        UtdmForegroundService.stop(context)
        result.success(null)
      }
      "isRunning" -> result.success(UtdmForegroundService.running)
      "armLeave" -> {
        val url = call.argument<String>("url")
        val bearer = call.argument<String>("bearer")
        if (url == null || bearer.isNullOrEmpty() || !url.startsWith("https://")) {
          result.success(false)
        } else {
          UtdmForegroundService.leaveRequest = UtdmForegroundService.Companion.LeaveRequest(url, bearer)
          result.success(true)
        }
      }
      "disarmLeave" -> {
        UtdmForegroundService.leaveRequest = null
        result.success(null)
      }
      else -> result.notImplemented()
    }
  }

  fun dispose() {
    UtdmForegroundService.onMicrophoneRefused = null
    channel.setMethodCallHandler(null)
  }

  companion object {
    const val CHANNEL = "utd_media_client/foreground_service"
  }
}
