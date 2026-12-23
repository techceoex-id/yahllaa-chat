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

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.net.wifi.WifiManager
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.atomic.AtomicBoolean

/**
 * A foreground service that keeps the app's microphone alive while the user is speaking in a room.
 *
 * Since Android 9 the system silences the microphone of an app that is in the background and has no foreground service
 * (`isClientSilenced`), and since Android 14 that service has to declare the `microphone` type and hold
 * `FOREGROUND_SERVICE_MICROPHONE`. Without it a user who switches to another app for a few seconds comes back to a dead
 * microphone, a muted playback and closed sockets. The service holds nothing itself: it only exists, with its notification,
 * so the process keeps its microphone and its network.
 *
 * It is started and stopped from Dart ([UtdmForegroundChannel]); the text and the icon of the notification come from the app.
 */
class UtdmForegroundService : Service() {

  override fun onBind(intent: Intent?): IBinder? = null

  override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
    if (intent?.action == ACTION_STOP) {
      leaveRequest = null
      releaseLocks()
      stopForegroundCompat()
      stopSelf()
      running = false
      return START_NOT_STICKY
    }
    // This start is being served: from now on a stop can call stopService safely.
    if (pendingStarts > 0) pendingStarts--
    val notification = buildNotification(intent)
    val microphone = intent?.getBooleanExtra(EXTRA_MICROPHONE, true) ?: true
    val wakeMs = intent?.getLongExtra(EXTRA_WAKE_LOCK_MS, DEFAULT_WAKE_LOCK_MS) ?: DEFAULT_WAKE_LOCK_MS
    val wasRunning = running
    try {
      enterForeground(notificationId(intent), notification, microphone)
      running = true
      acquireLocks(wakeMs)
    } catch (e: Exception) {
      // Android 14: the microphone type needs RECORD_AUDIO granted, and a start from the background is refused.
      if (wasRunning && microphone) {
        // The service was already up (a listener): losing it would also lose the sound of the room. Stay as mediaPlayback and tell
        // Dart, which takes the user off the microphone.
        try {
          enterForeground(notificationId(intent), notification, false)
          running = true
          acquireLocks(wakeMs)
          onMicrophoneRefused?.invoke(true)
        } catch (e2: Exception) {
          running = false
          stopRequested = false
          releaseLocks()
          stopSelf()
          onMicrophoneRefused?.invoke(false)
          return START_NOT_STICKY
        }
      } else {
        // Nothing to hold on to: stop, and let Dart know it did not start.
        running = false
        stopRequested = false
        releaseLocks()
        stopSelf()
        if (microphone) onMicrophoneRefused?.invoke(false)
        return START_NOT_STICKY
      }
    }
    // A stop that arrived while this start was still on its way: startForeground has been called (Android requires it once
    // startForegroundService was), so the service can leave now. Without this the system kills the app with
    // ForegroundServiceDidNotStartInTimeException.
    if (stopRequested && pendingStarts == 0) {
      stopRequested = false
      releaseLocks()
      stopForegroundCompat()
      stopSelf()
      running = false
    }
    // Not sticky: if the system kills the process, nobody is in a room any more.
    return START_NOT_STICKY
  }

  override fun onTaskRemoved(rootIntent: Intent?) {
    // A leave request is armed (the user is in a room): stay alive up to LEAVE_CEILING_MS and send it. The system kills the process
    // about 150 ms after a removed task once nothing keeps it, and Dart is gone by then.
    val armed = leaveRequest
    if (armed != null) {
      leaveRequest = null
      runLeaveOnTaskRemoved(armed)
      super.onTaskRemoved(rootIntent)
      return
    }
    // The app was swiped away: the room is gone with it.
    releaseLocks()
    stopForegroundCompat()
    stopSelf()
    running = false
    super.onTaskRemoved(rootIntent)
  }

  /** Sends [req] from a worker thread and stops the service when it is answered or after [LEAVE_CEILING_MS]. One retry, on a 5xx only. */
  private fun runLeaveOnTaskRemoved(req: LeaveRequest) {
    val t0 = SystemClock.elapsedRealtime()
    val done = AtomicBoolean(false)
    Thread {
      try {
        var attempt = 0
        while (attempt < 2 && SystemClock.elapsedRealtime() - t0 < LEAVE_CEILING_MS - 500) {
          attempt++
          val c = URL(req.url).openConnection() as HttpURLConnection
          try {
            c.requestMethod = "POST"
            // The bearer must go to the armed host only: a redirect would carry it somewhere else.
            c.instanceFollowRedirects = false
            c.connectTimeout = 2000
            c.readTimeout = 2000
            c.setRequestProperty("Authorization", "Bearer " + req.bearer)
            c.setRequestProperty("Accept", "application/json")
            c.doOutput = true
            c.setFixedLengthStreamingMode(0)
            c.outputStream.close()
            val code = c.responseCode
            Log.i(TAG, "leave answered http=$code at +${SystemClock.elapsedRealtime() - t0}ms")
            if (code < 500) break
          } finally {
            c.disconnect()
          }
        }
      } catch (e: Exception) {
        Log.w(TAG, "leave failed at +${SystemClock.elapsedRealtime() - t0}ms: ${e.javaClass.simpleName}")
      } finally {
        done.set(true)
      }
    }.start()
    val handler = Handler(Looper.getMainLooper())
    handler.post(object : Runnable {
      override fun run() {
        val elapsed = SystemClock.elapsedRealtime() - t0
        if (!done.get() && elapsed < LEAVE_CEILING_MS) {
          handler.postDelayed(this, 100)
        } else {
          releaseLocks()
          stopForegroundCompat()
          stopSelf()
          running = false
        }
      }
    })
  }

  override fun onDestroy() {
    running = false
    releaseLocks()
    super.onDestroy()
  }

  /**
   * Calls startForeground with the service type for [microphone]. A listener runs as mediaPlayback only; taking the microphone calls
   * it again with the microphone type, from inside this running service (a service cannot be STARTED from the background, but its
   * type can change; Android may refuse the microphone type from the background, which the caller handles).
   */
  private fun enterForeground(id: Int, notification: Notification, microphone: Boolean) {
    if (Build.VERSION.SDK_INT >= 30) {
      startForeground(
        id,
        notification,
        if (microphone) {
          ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE or ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
        } else {
          ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
        },
      )
    } else if (Build.VERSION.SDK_INT >= 29) {
      startForeground(id, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
    } else {
      startForeground(id, notification)
    }
  }

  private var wakeLock: PowerManager.WakeLock? = null
  private var wifiLock: WifiManager.WifiLock? = null

  /**
   * Keeps the CPU and the Wi-Fi radio awake for as long as the service runs. A foreground service keeps the process and the
   * microphone, but with the screen off the CPU can still sleep between packets and the Wi-Fi radio can drop to power save, which
   * stalls the audio threads and the signal pings of a long session. Released with the service. Best-effort: an app that removed
   * `WAKE_LOCK` from its manifest simply runs without them.
   */
  private fun acquireLocks(timeoutMs: Long) {
    try {
      if (wakeLock == null) {
        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "utd_media:room_audio").apply {
          setReferenceCounted(false)
        }
      }
      // A safety net above the app's own time limit: a service that hangs for any reason cannot hold the CPU forever. Calling this
      // again (Dart does when a new background stint starts) restarts the timeout. 0: no timeout.
      if (timeoutMs > 0) wakeLock?.acquire(timeoutMs) else wakeLock?.acquire()
    } catch (e: Exception) {
      wakeLock = null
    }
    try {
      if (wifiLock == null) {
        val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
        val mode = if (Build.VERSION.SDK_INT >= 29) WifiManager.WIFI_MODE_FULL_LOW_LATENCY else @Suppress("DEPRECATION") WifiManager.WIFI_MODE_FULL_HIGH_PERF
        wifiLock = wifi?.createWifiLock(mode, "utd_media:room_audio")?.apply {
          setReferenceCounted(false)
          acquire()
        }
      }
    } catch (e: Exception) {
      wifiLock = null
    }
  }

  private fun releaseLocks() {
    try {
      wakeLock?.let { if (it.isHeld) it.release() }
    } catch (e: Exception) {
      // already released
    }
    wakeLock = null
    try {
      wifiLock?.let { if (it.isHeld) it.release() }
    } catch (e: Exception) {
      // already released
    }
    wifiLock = null
  }

  private fun stopForegroundCompat() {
    if (Build.VERSION.SDK_INT >= 24) stopForeground(STOP_FOREGROUND_REMOVE) else @Suppress("DEPRECATION") stopForeground(true)
  }

  private fun notificationId(intent: Intent?): Int = intent?.getIntExtra(EXTRA_NOTIFICATION_ID, DEFAULT_NOTIFICATION_ID) ?: DEFAULT_NOTIFICATION_ID

  private fun buildNotification(intent: Intent?): Notification {
    val channelId = intent?.getStringExtra(EXTRA_CHANNEL_ID) ?: DEFAULT_CHANNEL_ID
    val channelName = intent?.getStringExtra(EXTRA_CHANNEL_NAME) ?: DEFAULT_CHANNEL_NAME
    val title = intent?.getStringExtra(EXTRA_TITLE) ?: ""
    val text = intent?.getStringExtra(EXTRA_TEXT) ?: ""
    val iconName = intent?.getStringExtra(EXTRA_ICON)

    val builder: Notification.Builder
    if (Build.VERSION.SDK_INT >= 26) {
      val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
      if (manager.getNotificationChannel(channelId) == null) {
        // Low importance: no sound, no heads-up. It is a presence, not an alert.
        manager.createNotificationChannel(NotificationChannel(channelId, channelName, NotificationManager.IMPORTANCE_LOW))
      }
      builder = Notification.Builder(this, channelId)
    } else {
      @Suppress("DEPRECATION")
      builder = Notification.Builder(this)
    }
    builder
      .setContentTitle(title)
      .setContentText(text)
      .setSmallIcon(resolveIcon(this, iconName))
      .setOngoing(true)
      .setOnlyAlertOnce(true)
      .setCategory(Notification.CATEGORY_CALL)

    // Tapping the notification brings the app back.
    val launch = packageManager.getLaunchIntentForPackage(packageName)
    if (launch != null) {
      val flags = if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0
      builder.setContentIntent(PendingIntent.getActivity(this, 0, launch, flags))
    }
    return builder.build()
  }

  companion object {
    const val TAG = "UtdmLeave"

    /** The longest the service outlives a removed task to send the armed leave request. */
    const val LEAVE_CEILING_MS = 3000L

    /** The request armed by Dart (https, bearer, no body): one POST when the task is removed. Memory only, never logged. */
    class LeaveRequest(val url: String, val bearer: String)

    @Volatile
    var leaveRequest: LeaveRequest? = null

    const val ACTION_START = "io.utd.media.plugin.FOREGROUND_START"
    const val ACTION_STOP = "io.utd.media.plugin.FOREGROUND_STOP"
    const val EXTRA_TITLE = "title"
    const val EXTRA_TEXT = "text"
    const val EXTRA_ICON = "iconName"
    const val EXTRA_CHANNEL_ID = "channelId"
    const val EXTRA_CHANNEL_NAME = "channelName"
    const val EXTRA_NOTIFICATION_ID = "notificationId"
    const val EXTRA_MICROPHONE = "microphone"
    const val EXTRA_WAKE_LOCK_MS = "wakeLockMs"

    /** The wake lock timeout when the app says nothing: a little over the default 10-hour background limit. */
    const val DEFAULT_WAKE_LOCK_MS = 11L * 60 * 60 * 1000

    /** How long a stop waits for a start the system has not delivered, before it stops the service anyway. */
    const val PENDING_START_GRACE_MS = 10_000L

    /** Told when the microphone type was refused; the argument is whether the service is still running (as mediaPlayback). */
    @Volatile
    var onMicrophoneRefused: ((Boolean) -> Unit)? = null
    const val DEFAULT_CHANNEL_ID = "utd_media_room_audio"
    const val DEFAULT_CHANNEL_NAME = "Voice room"
    const val DEFAULT_NOTIFICATION_ID = 41207

    /** Starts handed to the system whose onStartCommand has not run yet. */
    @Volatile
    private var pendingStarts = 0

    /** A stop asked for while a start was pending: served by onStartCommand after its startForeground. */
    @Volatile
    private var stopRequested = false

    /** True between a successful start and the stop. */
    @Volatile
    var running = false
      private set

    /** The app's own drawable or mipmap named [name], else the launcher icon. */
    fun resolveIcon(context: Context, name: String?): Int {
      if (!name.isNullOrEmpty()) {
        for (type in arrayOf("drawable", "mipmap")) {
          val id = context.resources.getIdentifier(name, type, context.packageName)
          if (id != 0) return id
        }
      }
      return context.applicationInfo.icon
    }

    /** Starts the service. False when the system refuses (no microphone permission, a start from the background). */
    fun start(
      context: Context,
      title: String,
      text: String,
      iconName: String?,
      channelId: String?,
      channelName: String?,
      notificationId: Int?,
      microphone: Boolean = true,
      wakeLockMs: Long? = null,
    ): Boolean {
      val intent = Intent(context, UtdmForegroundService::class.java).apply {
        action = ACTION_START
        putExtra(EXTRA_TITLE, title)
        putExtra(EXTRA_TEXT, text)
        if (iconName != null) putExtra(EXTRA_ICON, iconName)
        if (channelId != null) putExtra(EXTRA_CHANNEL_ID, channelId)
        if (channelName != null) putExtra(EXTRA_CHANNEL_NAME, channelName)
        if (notificationId != null) putExtra(EXTRA_NOTIFICATION_ID, notificationId)
        putExtra(EXTRA_MICROPHONE, microphone)
        if (wakeLockMs != null) putExtra(EXTRA_WAKE_LOCK_MS, wakeLockMs)
      }
      stopRequested = false // a start after a stop wins
      pendingStarts++
      return try {
        if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent) else context.startService(intent)
        true
      } catch (e: Exception) {
        if (pendingStarts > 0) pendingStarts--
        false
      }
    }

    fun stop(context: Context) {
      leaveRequest = null
      if (pendingStarts > 0) {
        // The system has not delivered the start yet: stopService now would end the service before startForeground and the
        // app would be killed. onStartCommand does the stop right after it.
        stopRequested = true
        running = false
        // If the system never delivers that start (it refused after startForegroundService returned), the stop must not wait for
        // ever: the service and its wake lock would be left behind.
        Handler(Looper.getMainLooper()).postDelayed({
          if (stopRequested && pendingStarts > 0) {
            pendingStarts = 0
            stopRequested = false
            try {
              context.stopService(Intent(context, UtdmForegroundService::class.java))
            } catch (e: Exception) {
              // already gone
            }
          }
        }, PENDING_START_GRACE_MS)
        return
      }
      try {
        context.stopService(Intent(context, UtdmForegroundService::class.java))
      } catch (e: Exception) {
        // already gone
      }
      running = false
    }
  }
}
