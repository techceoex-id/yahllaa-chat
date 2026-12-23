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
 * The Dart side of the audio-processing controls the UTD audio library adds: the music mode of the AI noise suppression and its state.
 *
 * The functions are static methods of `org.webrtc.ExternalAudioProcessingFactory` that exist only in a build of the audio library
 * that carries the noise-suppression stage. They are looked up by name when called, so this plugin compiles and runs against any audio
 * library: when the method is not there, the answer is "not available" (null / false) and nothing else happens.
 */
class UtdmAudioProcessingChannel(messenger: BinaryMessenger) : MethodCallHandler {
  private val channel = MethodChannel(messenger, CHANNEL).also { it.setMethodCallHandler(this) }

  override fun onMethodCall(call: MethodCall, result: Result) {
    when (call.method) {
      "setMusicMode" -> {
        val on = call.argument<Boolean>("on") ?: false
        result.success(invoke("setUtdMusicMode", arrayOf(java.lang.Boolean.TYPE), arrayOf(on)) != NOT_AVAILABLE)
      }
      "aiNsState" -> result.success(invoke("getUtdAiNsState", emptyArray(), emptyArray()).takeIf { it != NOT_AVAILABLE })
      "aiNsCpuUs" -> result.success(invoke("getUtdAiNsCpuUs", emptyArray(), emptyArray()).takeIf { it != NOT_AVAILABLE })
      "aiNsModel" -> result.success(invoke("getUtdAiNsModel", emptyArray(), emptyArray()).takeIf { it != NOT_AVAILABLE })
      "configureEngine" -> {
        // The two engine settings the official flutter_webrtc ignores: set on the audio library BEFORE the engine is built (it is
        // built once per process). Each answer is true when the audio library has the setter and took the value.
        val software = call.argument<Boolean>("softwareVoiceProcessing")
        val trials = call.argument<String>("fieldTrials")
        val answer = HashMap<String, Boolean>()
        if (software != null) {
          answer["softwareVoiceProcessing"] =
            invoke("setUtdSoftwareVoiceProcessing", arrayOf(java.lang.Boolean.TYPE), arrayOf(software)) != NOT_AVAILABLE
        }
        if (trials != null) {
          answer["fieldTrials"] = invoke("setUtdFieldTrials", arrayOf(String::class.java), arrayOf(trials)) != NOT_AVAILABLE
        }
        result.success(answer)
      }
      "engineConfig" -> {
        val software = invoke("getUtdSoftwareVoiceProcessing", emptyArray(), emptyArray()).takeIf { it != NOT_AVAILABLE }
        val trials = invoke("getUtdFieldTrials", emptyArray(), emptyArray()).takeIf { it != NOT_AVAILABLE }
        result.success(mapOf("softwareVoiceProcessing" to software, "fieldTrials" to trials))
      }
      "aiNsCpuRawUs" -> result.success(invoke("getUtdAiNsCpuRawUs", emptyArray(), emptyArray()).takeIf { it != NOT_AVAILABLE })
      "aiNsClockPercent" -> result.success(invoke("getUtdAiNsClockPercent", emptyArray(), emptyArray()).takeIf { it != NOT_AVAILABLE })
      "aiResCpuUs" -> result.success(invoke("getUtdAiResCpuUs", emptyArray(), emptyArray()).takeIf { it != NOT_AVAILABLE })
      "aiResState" -> result.success(invoke("getUtdAiResState", emptyArray(), emptyArray()).takeIf { it != NOT_AVAILABLE })
      "aiResCpuRawUs" -> result.success(invoke("getUtdAiResCpuRawUs", emptyArray(), emptyArray()).takeIf { it != NOT_AVAILABLE })
      "aiResClockPercent" -> result.success(invoke("getUtdAiResClockPercent", emptyArray(), emptyArray()).takeIf { it != NOT_AVAILABLE })
      else -> result.notImplemented()
    }
  }

  private fun invoke(name: String, types: Array<Class<*>>, args: Array<Any>): Any? {
    return try {
      val cls = Class.forName(FACTORY_CLASS)
      cls.getMethod(name, *types).invoke(null, *args)
    } catch (e: ClassNotFoundException) {
      NOT_AVAILABLE
    } catch (e: NoSuchMethodException) {
      NOT_AVAILABLE
    } catch (e: Throwable) {
      // A native failure must never reach the room: the controls are optional.
      NOT_AVAILABLE
    }
  }

  fun dispose() {
    channel.setMethodCallHandler(null)
  }

  companion object {
    const val CHANNEL = "utd_media_client/audio_processing"
    private const val FACTORY_CLASS = "org.webrtc.ExternalAudioProcessingFactory"
    private val NOT_AVAILABLE = Any()
  }
}
