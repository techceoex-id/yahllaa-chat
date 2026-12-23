# Staying alive in the background (microphone, notification, store)

A user in a voice room switches to another app, or locks the phone, and comes back. Without a foreground service Android
**silences the microphone of an app in the background** (Android 9 and later), mutes its playback and closes its sockets after a few
seconds; the room then has to reconnect, and the echo canceller starts again from nothing. The SDK therefore runs a foreground
service **for as long as the user is in the room**: as a `mediaPlayback` service while they only listen (notification "Listening in the
room"), and as `microphone|mediaPlayback` while they are on the microphone, switching between the two inside the same running service.
A user on the microphone or listening keeps being heard and keeps hearing the room for hours with the app in the background or the
screen off, up to a limit you choose (10 hours by default, see "The background limit"). The service stops when they leave, are
removed, swipe the app away or the room is disposed, and it stays up through a network recovery (stopping it there would make
Android 14 refuse the restart from the background).

This is on by default for **audio rooms**. A live stream or a 1:1 call does not start it unless you turn it on.

## What the SDK does for you

| | |
|---|---|
| Manifest | The `utd_media_client` plugin's manifest is merged into your app: `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MICROPHONE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `POST_NOTIFICATIONS`, `WAKE_LOCK`, and the service declared with `android:foregroundServiceType="microphone|mediaPlayback"`. |
| Start / stop | Started when the user is connected to the room (the app is in the foreground: they just joined); `mediaPlayback` while they listen, `microphone|mediaPlayback` while the microphone is on, back to `mediaPlayback` when they step down. Stopped when they leave, are removed, or on a force-exit. Never STARTED during a recovery (a running one is kept). |
| CPU and Wi-Fi | While it runs the service holds a partial wake lock (keeps the CPU awake with the screen off, for the audio threads and the signal pings) and a Wi-Fi lock (low latency; Android applies it only while the screen is on). Released with the service. |
| Notification | A low-importance ongoing notification (no sound, no pop-up). Tapping it brings the app back. |
| iOS | Nothing to start: add the audio background mode (below). |

## What you must do

### 1. Request the permissions at the right moment
* `RECORD_AUDIO`: **before** the user takes a seat. Android 14 refuses to start a `microphone` service without it.
* `POST_NOTIFICATIONS` (Android 13+): ask before the first room. Without it the service still runs, but the notification is hidden.
* The service must be started from the **foreground**: the SDK starts it when the microphone turns on, which is a user action in
  your UI. Do not turn the microphone on from a background task.

### 2. Change the notification and the limit (optional)

```dart
// With the kit
UTDAudioRoom(
  config: UTDAudioRoomConfig(
    foregroundService: UTDForegroundServiceConfig(
      title: 'On stage',
      text: 'Your microphone is on',
      listeningTitle: 'Voice room',
      listeningText: 'Listening in room 7',   // the listener notification
      iconName: 'ic_stat_room',   // a drawable or mipmap of YOUR app; null = the launcher icon
      channelName: 'Room audio',  // what the user sees in the system settings
    ),
  ),
  // ...
);

// With the SDK alone
final client = UTDStreamClient(
  appId: '...', tokenProvider: myTokenProvider,
  foregroundService: const UTDForegroundServiceConfig(title: 'On stage', text: 'Your microphone is on'),
);
// or, on a room that already exists
session.room.foreground.config = session.room.foreground.config.copyWith(text: 'Speaking');
```

Use a small monochrome icon (an Android status-bar icon): a full-colour launcher icon is shown as a white square on some versions.

### The background limit

`UTDForegroundServiceConfig(maxDuration: Duration(hours: 10))` is the default. The time is counted from the moment the app goes to
the background and starts again each time it does; a user in the app never reaches it. When it runs out the SDK turns the microphone
off, frees the seat, takes the user out of the room, removes the notification and tells you, so you can decide what to show:

```dart
// SDK
session.room.foreground.onBackgroundLimitReached = () { /* show: removed after 10 hours in the background */ };
session.room.foreground.limitReached.listen((_) { /* the same, as a stream */ });
// Kit
controller.onBackgroundLimitReached = () { /* close the room screen, show a message */ };
```

`UTDForegroundServiceConfig(maxDuration: Duration(hours: 4))` shortens it; `copyWith(noMaxDuration: true)` removes it. A listener who
should not keep hearing the room in the background: `keepListening: false` (the service then runs only on the microphone).

The limit is a Dart timer. It is exact as long as the service holds its wake lock; an app that removed `WAKE_LOCK` from its manifest
(`tools:node="remove"`) lets the CPU sleep, and a sleeping timer fires late, so the real limit can be longer.

If Android refuses the microphone type while the user is listening (the app is in the background, or `RECORD_AUDIO` is missing), the
service stays as `mediaPlayback`, the SDK turns the microphone off and you are told: `room.foreground.onMicrophoneRefused` /
`microphoneRefused` (SDK), `controller.onBackgroundMicrophoneRefused` (kit). Ask the user to come back to the app and try again.

### 3. If your app runs its own foreground service

Turn the SDK's off, and remove its manifest entries so your Play declaration is not widened:

```dart
UTDAudioRoomConfig(foregroundService: UTDForegroundServiceConfig.disabled)   // kit
UTDStreamClient(/* ... */ foregroundService: UTDForegroundServiceConfig.disabled) // SDK
```

```xml
<!-- android/app/src/main/AndroidManifest.xml -->
<manifest xmlns:android="http://schemas.android.com/apk/res/android" xmlns:tools="http://schemas.android.com/tools">
  <application>
    <service android:name="io.utd.media.plugin.UtdmForegroundService" tools:node="remove" />
  </application>
  <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MICROPHONE" tools:node="remove" />
  <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK" tools:node="remove" />
  <uses-permission android:name="android.permission.WAKE_LOCK" tools:node="remove" /> <!-- only if you want no wake lock at all -->
</manifest>
```

(Keep `FOREGROUND_SERVICE` and the permissions your own service needs.)

### 4. iOS

Add the audio background mode to `ios/Runner/Info.plist`, or the app is suspended with the room open:

```xml
<key>UIBackgroundModes</key>
<array>
  <string>audio</string>
</array>
```

Also keep the microphone usage description (`NSMicrophoneUsageDescription`).

### 5. The Play Console declaration (Android 14+)

An app that targets Android 14 (API 34) and uses a foreground service must declare it under **App content, Foreground service
permissions**. For the SDK's service:

| Play Console asks | Answer |
|---|---|
| Foreground service type | **Microphone** and **Media playback** |
| What does the user do that needs it | "The user is in a live voice room, listening or speaking. Without a foreground service Android mutes the microphone as soon as the app is in the background and closes the connection, so other people stop hearing the user and the user stops hearing the room." |
| Is it user-initiated | Yes: it starts when the user joins the room and stops when they leave (or after the time limit you set, 10 hours by default). |
| What happens if it is deferred or stopped by the system | "The microphone is silenced and the room connection is dropped; the user is heard by nobody until they return to the app." |
| Video | A short screen recording: open a room, turn the microphone on, press Home, show the notification, return to the app, leave the room (the notification disappears). |

If your store listing or privacy policy lists permissions, add the microphone and notification ones.

## When the user swipes the app away (Android)

When the user removes the app from the recent apps the system destroys the Flutter engine and kills the process about 150 milliseconds later. Nothing written in Dart can run in that time, so the room only learns about it when the media server's own timeout fires (about 20 seconds; a guest keeps the seat even longer). The foreground service is the one part still alive, so the SDK arms it: while recovery is on, the service holds one request, `POST {engine}/api/v1/rooms/{room}/leave` with the user's bearer, and sends it when the task is removed, staying alive for at most 3 seconds. The room then drops the user at once, seat and picture included. The SDK re-arms it with the newest bearer on every renewal and redial and disarms it when the session ends. You do nothing.

This needs the foreground service (the default for audio rooms) and Android. If your app disabled the service, or a listener runs with `keepListening: false`, there is nothing alive to send it and the server's timeout applies. iOS gives an app no such moment: the same timeout applies.

## How to check it works

1. Join a room, take a seat, turn the microphone on: a notification appears.
2. Press Home for 60 seconds: another participant still hears you, and you still hear the room. As a listener (no microphone) you
   still hear the room, and the notification says "Listening in the room".
3. Return: no reconnect banner, no echo burst.
4. Step down (or mute and leave the seat): the notification stays as "Listening"; leave the room and it disappears.
5. Leave the room, or swipe the app away: the notification disappears.
6. Turn the network off for 20 seconds while speaking in the background: the notification stays while the SDK recovers.

## Limits

* **Time.** Android 15 puts a time limit on the `dataSync` and `mediaProcessing` foreground service types. `microphone` and
  `mediaPlayback` have none in the Android documentation, so the only time limit is yours (`maxDuration`, 10 hours by default).
  A device manufacturer can still add its own rules.
* **Battery savers.** A foreground service keeps the app out of the normal background restrictions, but the manufacturers' "deep
  sleep" lists (Samsung "Sleeping apps" / "Deep sleeping apps", Xiaomi, Huawei, Oppo) can kill even that. If your users report that
  the voice stops after a long time in the background, ask them to set the app's battery use to **Unrestricted** (Samsung: Settings,
  Apps, your app, Battery, Unrestricted) and to remove it from the sleeping lists. The SDK does not ask for the battery-optimization
  exemption itself: Google Play restricts that permission.
* **CPU and Wi-Fi.** The SDK holds a partial wake lock and a Wi-Fi lock while the service runs. The wake lock keeps the CPU awake with the
  screen off (that is the one that matters in the background); Android applies the low-latency Wi-Fi lock only while the screen is on
  and the app is in the foreground, so with the screen off it may do nothing. Both are released the moment the service stops.
* Android 14 does not allow a `microphone` service to be started from the background, so a user who is moved back to the
  listener role and takes the microphone again must do it from the app (which is the normal case).
* The SDK cannot tell whether your app has already declared the foreground-service types in the Play Console: declare them before you
  upload a build that targets API 34.
