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

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import java.lang.reflect.Method
import java.lang.reflect.Proxy

/**
 * The Dart side of the audio library's music player (`org.webrtc.UtdMusicPlayer`, A-08). By reflection, so this plugin
 * also builds and runs against an audio library without the player: every call then answers `notImplemented` (Dart sees
 * a MissingPluginException). Events go to `utd_media_client/music_events` on the main thread:
 * `{event: state, state, error}`, `{event: position, positionMs, durationMs}` (every 250 ms while playing),
 * `{event: completed}`.
 */
class UtdmMusicChannel(messenger: BinaryMessenger) : MethodCallHandler, EventChannel.StreamHandler {
  private val channel = MethodChannel(messenger, CHANNEL).also { it.setMethodCallHandler(this) }
  private val events = EventChannel(messenger, EVENTS).also { it.setStreamHandler(this) }
  private val main = Handler(Looper.getMainLooper())
  @Volatile private var sink: EventChannel.EventSink? = null

  private val playerClass: Class<*>? = try {
    Class.forName("org.webrtc.UtdMusicPlayer")
  } catch (e: Throwable) {
    null
  }
  private val player: Any? by lazy {
    try {
      playerClass?.getMethod("get")?.invoke(null)
    } catch (e: Throwable) {
      null
    }
  }
  private var listenerInstalled = false

  override fun onMethodCall(call: MethodCall, result: Result) {
    val cls = playerClass
    val p = player
    if (cls == null || p == null) {
      result.notImplemented()
      return
    }
    installListener(cls, p)
    try {
      when (call.method) {
        "load" -> invoke(cls, p, "load", String::class.java, call.argument<String>("uri") ?: "")
        "play", "pause", "resume", "stop" -> cls.getMethod(call.method).invoke(p)
        "seekTo" -> invoke(cls, p, "seekTo", Long::class.javaPrimitiveType!!, (call.argument<Number>("ms") ?: 0).toLong())
        "setLoopCount" -> invoke(cls, p, "setLoopCount", Int::class.javaPrimitiveType!!, (call.argument<Number>("n") ?: 0).toInt())
        "setLocalVolume" -> invoke(cls, p, "setLocalVolume", Float::class.javaPrimitiveType!!, volume(call))
        "setPublishVolume" -> invoke(cls, p, "setPublishVolume", Float::class.javaPrimitiveType!!, volume(call))
        "setPublishEnabled" -> invoke(cls, p, "setPublishEnabled", Boolean::class.javaPrimitiveType!!, call.argument<Boolean>("on") ?: false)
        "getPositionMs", "getDurationMs" -> {
          result.success((cls.getMethod(call.method).invoke(p) as Long).toInt())
          return
        }
        "getState" -> {
          result.success(cls.getMethod("getState").invoke(p) as Int)
          return
        }
        else -> {
          result.notImplemented()
          return
        }
      }
      result.success(null)
    } catch (e: Throwable) {
      result.error("music", (e.cause ?: e).toString(), null)
    }
  }

  private fun volume(call: MethodCall): Float = (call.argument<Number>("v") ?: 1.0).toFloat()

  private fun invoke(cls: Class<*>, p: Any, name: String, type: Class<*>, arg: Any) {
    val m: Method = cls.getMethod(name, type)
    m.invoke(p, arg)
  }

  // One listener for the process (the player is a singleton); it forwards to whoever listens on the event channel.
  private fun installListener(cls: Class<*>, p: Any) {
    if (listenerInstalled) return
    listenerInstalled = true
    val listenerType = Class.forName("org.webrtc.UtdMusicPlayer\$Listener")
    val proxy = Proxy.newProxyInstance(listenerType.classLoader, arrayOf(listenerType)) { _, method, args ->
      when (method.name) {
        "onStateChanged" -> emit(mapOf("event" to "state", "state" to args!![0] as Int, "error" to args[1] as Int))
        "onPosition" -> emit(
          mapOf(
            "event" to "position",
            "positionMs" to (args!![0] as Long).toInt(),
            "durationMs" to (args[1] as Long).toInt(),
          ),
        )
        "onCompleted" -> emit(mapOf("event" to "completed"))
        "hashCode" -> return@newProxyInstance System.identityHashCode(this)
        "equals" -> return@newProxyInstance args?.get(0) === this
        "toString" -> return@newProxyInstance "UtdmMusicChannel.listener"
      }
      null
    }
    cls.getMethod("setListener", listenerType).invoke(p, proxy)
  }

  private fun emit(event: Map<String, Any>) {
    main.post { sink?.success(event) }
  }

  override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
    sink = events
  }

  override fun onCancel(arguments: Any?) {
    sink = null
  }

  fun dispose() {
    channel.setMethodCallHandler(null)
    events.setStreamHandler(null)
    sink = null
  }

  companion object {
    const val CHANNEL = "utd_media_client/music"
    const val EVENTS = "utd_media_client/music_events"
  }
}
