# Changelog

## 2.14.1

**The FFT library of the audio visualizer now comes from the UTD Stream Maven repository (Android).** `android/build.gradle` asks for `io.utdstream:noise:2.0.0` (the same library file, byte for byte, `com.paramsen.noise`, Apache-2.0) instead of a coordinate from another repository. No API change, no behavior change, nothing to do in an app: the repository `https://maven.udt-stream.com/` is already declared by this plugin for the group `io.utdstream`. A new check, `scripts/check_provider_name.sh`, runs in the CI. Three generated protobuf descriptor files that no code imports (`lib/src/proto/utd_models.pbjson.dart`, `utd_rtc.pbjson.dart`, `utd_metrics.pbjson.dart`) were removed from the package: they were unused and nothing changes for anyone.

## 2.14.0

**The foreground service can take the user out of the room when the app's task is removed (Android).** When the user swipes the app away from the recent apps the system destroys the Flutter engine and kills the process about 150 ms later, so nothing in Dart can leave the room in time (measured on a Samsung, Android 17: the media server then needs about 20 seconds to notice, and a guest keeps the seat for about 34 seconds). New, additive: `UtdmForegroundService.armLeave(url:, bearer:)` and `UtdmForegroundService.disarmLeave()`. While a request is armed, `onTaskRemoved` keeps the service (and so the process) alive for at most 3 seconds and sends one `POST` to the armed https URL with `Authorization: Bearer <bearer>` and no body (one retry on a 5xx), then stops. Measured on a Samsung (Android 17), project 88, an audio room, a guest on a seat, the app's task removed with `am stack remove`: this service answered the engine's `POST /api/v1/rooms/{room}/leave` with 200 about 0.74 seconds after the removal (the engine answers in about 220 ms), and the engine dropped the user at once (`participant_left` with reason `PARTICIPANT_REMOVED` 0.26 s after the request, the seat empty within 3 seconds of the removal at the latest). Without the service the same test took about 20 seconds for the user to leave the room and 33.7 seconds for the seat. Measured on that one phone only; not measured on a release build, on other makers' phones, or on iOS (there is no such moment there).
* Arm it when the user is in the room and again on every renewal of the bearer; disarm it when the user leaves on purpose (the service also forgets it on `stop`). Nothing armed: no change in behavior at all.
* Android only, and only while the foreground service runs (an app that turned it off, or a listener with `keepListening: false`, has no service to do it). iOS: not available (the system gives the app no such moment); the server's own timeout applies.
* The bearer is kept in the memory of the service only and never logged. Only `https` URLs are armed.
* Tests: `test/core/foreground_service_test.dart` (Dart side). The Kotlin side is measured on a device, not by a unit test.

## 2.13.0

**Android: the camera no longer falls to about 16 fps in a dim room.** Additive API (one new option, no signature changed), opt-in. Needs the UTD audio library build that carries patch 0024 (camera frame-rate range): this release pins that build by its exact name (`io.utdstream:rtc:144.7559.01-utd.20261201T074214Z`), so an app picks it up with `flutter pub upgrade`.

* **New: `CameraCaptureOptions.frameRateMode` (`CameraFrameRateMode.balanced`, `steady`, `auto`).** The camera's auto-exposure lengthens the exposure in weak light, and a longer exposure means fewer frames. The range of frame rates it may use is chosen when the camera opens, and WebRTC always chose the one with the lowest minimum (15 to 30 fps), whatever frame rate was requested: a Samsung SM-A175F in a dark room delivered 16 fps on both cameras. `balanced` asks for a minimum of 24 fps (25 fps measured, the noise stays moderate), `steady` for a fixed 30 fps (30 measured; the sensor raises its gain, so the picture is noisier in weak light: ISO 1314 became 4000 on the front camera), `auto` leaves the choice to WebRTC. The minimum is applied when the camera session starts, so it also holds after `switchCamera`, a restart, and the zoom, torch and focus calls. It is process wide: the last camera track created sets it (a track created with the default `auto` puts the setting back to the WebRTC choice for the next camera session, including a later switch or restart of another track).
* **`balanced` follows the ranges the camera offers.** It takes the closest range at or above 24 fps. A phone that lists no 24 to 30 range (the Samsung SM-A175F does not) gets 30 to 30, so there `balanced` and `steady` are the same. Measured on the A175F with the audio library build `144.7559.01-utd.20261201T074214Z` (the one this release pins): front and back camera 16.6 fps with `auto`, 30 fps with the option on.
* **No behavior change by default.** `frameRateMode` defaults to `auto`, which is exactly the behavior of 2.12.2: an app that does not set it is not affected. Opt in with `CameraCaptureOptions(frameRateMode: CameraFrameRateMode.balanced)` (a minimum of 24 fps) or `steady` (30 fps). On iOS, macOS, Windows, Linux and the web the option is ignored for now (see the README, "Camera frame rate"). A coming release of `utd_video_effects_kit` is planned to ask for `balanced` itself while its effects run; nothing in this release does that. `setCameraPosition` keeps the mode when the camera is flipped.
* **Upgrade guide:** nothing changes unless you set the option. To adopt it, make sure the app resolves the new audio library (it does by itself after `flutter pub upgrade`: the plugin pins it). To compare the three modes in your own app, set `frameRateMode` on the options you pass to `LocalVideoTrack.createCameraTrack` or to the room's `defaultCameraCaptureOptions`.

## 2.12.2

Patch: nothing public changes, no code changes. The CHANGELOG wording of three older entries is neutral, and the package archive no longer carries the development `Makefile`.

## 2.12.1

Patch (nothing public changes, no signature added or removed).

* **Fix: `MediaStreamTrack has been disposed` no longer reaches the app as an unhandled async error.** Setting `mediaStreamTrack.enabled` is a fire-and-forget platform call, so the `try/catch` around it
  caught only a synchronous throw; a track the native side had already disposed (a remote participant's track stopped on a participant update after its native track was gone) answered with an async
  `PlatformException` that nobody could catch. `Track.enable()`, `Track.disable()` (and so `RemoteTrack.stop()`, which calls it) and the restart of a muted track now ignore that answer (a track that is gone
  needs no mute); any other async error is still told to the zone of the caller, and a synchronous throw of the setter is still thrown to the caller. The helper (`setNativeEnabled`) is `@internal`: it is
  not part of the API. Found by the end-to-end test of the SDK (about half of the first runs after an install).

## 2.12.0

**The Android build now uses the UTD audio library** (`io.utdstream:rtc`, native library `libutdstream_rtc.so`) instead of the stock
`io.github.webrtc-sdk:android` AAR, and **the AI noise suppression and the software echo canceller no longer need a fork of
`flutter_webrtc`.** (2.11.0 was prepared but never published: everything in it is in this release.) Until now 2.10.0 declared the stock
library, so the audio improvements built into ours (AI noise suppression, the music mode, the audio-chain patches) were never in an app's
build, and `UtdmClient.initialize` handed `softwareVoiceProcessing` and `fieldTrials` (the `UTD-AiNs` flag) to the engine only through
our fork of the plugin: the official `flutter_webrtc` from pub.dev ignores both. They now go to the audio library itself, before the native
engine is built, through `UtdmAudioProcessing.configureEngine`. Additive: no existing signature changed, and the options map `initialize`
sends to the plugin is unchanged, so a fork keeps working.

* **New (Android): `UtdmMusicPlayer`, the music player of the audio library.** The host plays a song into the room (MP3, AAC, M4A, WAV; a file path, a `content://` URI or an `http(s)://` URL). The song goes into the reference of the echo canceller, so it does not come back as an echo; `setPublishEnabled(true)` also mixes it into the audio that everybody hears (off by default, with a limiter in front of the mix so it cannot clip); the local and the published volumes are independent (`setLocalVolume`, `setPublishVolume`, 0 to 1). While a song plays, the AI noise suppression of the microphone moves to its music mode by itself. API: `UtdmMusicPlayer.instance` (one per process: the audio engine is built once), `load(uri)`, `play`, `pause`, `resume`, `stop`, `seekTo(ms)`, `setLoopCount(n)` (0 once, -1 for ever), `getPositionMs`, `getDurationMs`, `getState`, the stream `events` (`UtdmMusicStateChanged`, `UtdmMusicPosition` every 250 ms while playing, `UtdmMusicCompleted`) and the `status` notifier a screen can draw from. States: idle, loading, ready, playing, paused, stopped, error; errors: none, unsupported format, open failed, decoder failed, engine not built. `load` answers at once and the result comes through the events. **Additive: nothing changed for an app that does not use it.** Not available on other platforms (`UtdmMusicPlayer.isAvailable` is false and `load` throws `UtdmMusicUnavailableException`). The server can switch it off with the field trial `UTD-MusicPlayer/Disabled/` (`load` then ends in the error state, engine not built). **A muted host still sends the song (the mute is not told to the server while a song is sent).** While a song is sent to the room (`setPublishEnabled(true)` and a song playing or paused), `LocalTrack.mute()` on the microphone disables the native track as before (the audio library then zeroes the microphone and mixes only the song) and `muted` stays true here, but the server is NOT told a track mute: a muted track stops the audio of the track, and the song with it. The new event `TrackMuteHoldChangedEvent(held)` and `LocalTrack.muteHeldFromServer` say so, so an app can tell the room who is muted (`utd_stream_sdk` 0.5.4 and the kits do, with the data topic `utd.mic_state`). When the song stops, is paused for good, ends or the sending is switched off while the user is still muted, the track mute is sent then; when a song starts while the user is already muted for the server, the track is opened for the server again and the native track stays disabled; the unmute is told to the server only if the mute was. A mute that comes FROM the server or an admin (`SignalRemoteMuteTrackEvent`) is a full mute: the server is told, nothing is held, and the song that was sent stops. The native track is disabled before the muted state is announced and enabled before the unmuted one, and a restart of a muted microphone (a device change) opens its new capture disabled. The reconcile after a participant update and the publish request after a restart do not tell the server the held mute. The `MicCaptureGuard` does NOT release a muted capture in the background while a song is sent (the song runs on the pulse of the capture, and the microphone itself stays silenced in the audio library): the system microphone indicator stays on while the song is sent, and the guard works as before when the song stops. **In the background the song needs a foreground service of type microphone** (`UtdmForegroundService`, which the UTD kits start on a seat): the song is sent on the pulse of the capture, and without that service Android silences the capture of an app in the background, so the room stops hearing the song (measured on a Samsung A17 with the service on: the song kept reaching the room in the background while the host was muted, and when it ended the microphone was released and the indicator went off). **Copyright is the app developer's:** UTD Stream does not check or license the songs; the developer is responsible for the licenses of what users play into a room. Needs the audio library build that carries the player. **Known limit:** while a song plays from the loudspeaker and is NOT published, the room hears a faint echo of it from the host's open microphone (measured on a Samsung A17: about −45 dBFS at the listeners, against about −17 dBFS for the same song when it is published); the echo canceller removes music less than speech.
* **Fix (privacy): `Track.disable()` now disables the native track even when the track has not been started yet.** It did nothing before the track was started, and a track is started by its publish, so a track that an app disabled and then published (to publish it muted) was published ENABLED and sent the microphone until the mute that followed. Now `disable()` then publish sends silence from the first frame, and starting does not enable the track. `enable()` is unchanged. Test: `test/track/disable_before_start_test.dart`.

* **Behavior change: mute keeps the microphone open (the ZEGO-style mute), the only mute of the microphone, for every app that upgrades.** It is NOT opt-in: an app whose pubspec has a caret (`^2.10.1`, or a kit or `utd_stream_sdk` that depends on it)
  gets this on its next `pub upgrade`. A mute disables the track: it stays published and the far end receives silence, while the capture and the echo
  canceller keep running, so an unmute is instant and does not bring an echo burst with it. In the audio library (build `20261123T150003Z`,
  patch 0013 `UTD-MuteKeepsMic`, on by default) a mute no longer stops and restarts the Android recording (that fast stop/start could crash the
  recording thread, `AudioRecordJavaThread`). **What the user sees: the system microphone indicator (the green dot) stays on for as long as the
  user is muted in the foreground.** That is by design; say so in your privacy policy and in the Play Store Data safety form.
  **The microphone is closed for real in two cases:** the track is muted AND the app goes to the background (a guard inside `Room`:
  `LocalTrack.releaseCapture()` lets the sender go of the track and stops it, so the native library closes the recording; when the app is back
  `LocalTrack.reacquireCapture()` puts a new track back, disabled, still muted), and when the track is unpublished or the room is left. A
  paused or inactive state that is only a permission dialog or the app switcher (`inactive`) is not the background. This is Android: on iOS
  `releaseCapture` stops the track only and the OS indicator is not measured.
  **New public API:** `LocalTrack.releaseCapture()`, `LocalTrack.reacquireCapture()`, `LocalTrack.captureReleased`. `mute`, `unmute`,
  `releaseCapture`, `reacquireCapture` and `restartTrack` of one track now run one at a time (an unmute during a release, or during a reacquire,
  used to leave a dead capture or open two). **Fix:** `AudioCaptureOptions.copyWith` dropped `stopAudioCaptureOnMute`, `voiceIsolation` and
  `processor`; it keeps them now (an app that called `copyWith(...)` while relying on the old default must check).
  **There is no option for the app to go back to the old mute (`AudioCaptureOptions.stopAudioCaptureOnMute` is removed, see Removed below).** Only UTD Stream can, from the server, with the field trial
  `UTD-MuteKeepsMic/Disabled/` in `UtdmClient.initialize(fieldTrials: ...)` (read once, when the engine is built: it needs a new process). With it on, the
  audio library stops and restarts the recording on a mute as before, and Dart does the same: a mute of a microphone track lets go of the sender
  (`replaceTrack(null)`) and stops the capture, an unmute opens a new capture and puts it back, and the background guard does nothing.
  The switch is set only by `UtdmClient.initialize(fieldTrials: ...)`: calling `UtdmAudioProcessing.configureEngine(fieldTrials: ...)` directly passes the trial to the audio library but does NOT set the Dart side, so always go through `initialize`.
* **Removed: `AudioCaptureOptions.stopAudioCaptureOnMute`** (the field, the constructor parameter and the `copyWith` parameter). The mute of a microphone is always the keep-open mute and the app has no choice of it. **Upgrade step: delete `stopAudioCaptureOnMute:` from your code** (any `AudioCaptureOptions(...)` or `copyWith(...)` that passes it; the code does not compile until you do). Only UTD Stream can bring the old mute back, from the server, with the field trial `UTD-MuteKeepsMic/Disabled/`.
* **Echo cancellation and noise suppression are ours on every Android phone.** On the media audio profile (`mediaAudioProfile: true`,
  what the UTD room kits use), the phone's own echo canceller and noise suppressor are switched off and the audio library's echo
  canceller (AEC3) and noise suppression run instead, the same on every device, whatever the phone advertises.
  `UtdmClient.initialize(preferPlatformVoiceProcessing: true)` (the per-model opt-out the kits used, e.g. for `M2004J7AC`) is now
  ignored on Android; the parameter stays so existing callers compile. iOS keeps Apple's voice-processing unit.
* **Fix: the echo when the audio moves to another device (a Bluetooth headset taken off, the loudspeaker, the earpiece).**
  The echo canceller kept the old device's echo path until it found the new one by itself: on a Samsung A17, taking
  a Bluetooth headset off let the far end hear the room's own echo for about 6 s (up to −27 dBFS). The audio library
  (patch 0019 `UTD-RouteRealign`, on by default) now hears the change from the system (the playout device and the
  communication device) and the echo canceller starts again on the new path at once: the delay is estimated again
  and it is careful until it holds, while the noise suppression and the rest keep their state and the microphone is
  not reopened. A device that changes back and forth re-aligns once, after it settles (300 ms), never twice within
  2 s, and a session where nobody touches the audio never re-aligns (10 minutes measured: none). **Cost, on a switch
  TO the earpiece only:** the microphone moves with it to its in-ear path, much louder, so the room hears nothing
  from the microphone for about 4 s after that switch (it comes back over 250 ms); a song that is being sent keeps
  playing. Any other switch (loudspeaker, Bluetooth, wired) loses nothing of what the user says. Measured on a
  Samsung A17 with the far end talking, the echo after the switch: to the earpiece 0.25 to 0.75 s at −16 to −40 dBFS
  in 6 runs of 6 (without the fix 1 to 2.75 s at −6.5 to −9 dBFS); to the loudspeaker none in 5 of 6 and 0.5 s in
  one (without it 0.5 to 1.25 s). The server turns it off with the field trial `UTD-RouteRealign/Disabled/` (read
  once, when the engine is built). The Bluetooth headset itself is not measured yet (the switch measured is the
  loudspeaker / earpiece one from the app).
* **AI noise suppression on by default (Android).** `UtdmClient.initialize` now always asks the audio library for its AI noise
  suppression with the settings measured against ZEGO (`UTD-AiNs/Enabled,model:rnnoise,floor:30/`), unless the field trials already
  carry a `UTD-AiNs` key: the server turns it off with `UTD-AiNs/Disabled/` (kill switch, read once when the engine is built) or sends
  other settings of its own. Nothing to do in the app.
* **AI residual-echo suppressor on by default on 64-bit ARM Android (`UTD-AiRes`): the short echo of the first
  microphone opening is mostly gone.** Until now an unmute in the first seconds after taking a seat could let up to a
  second of echo through while the echo canceller was still learning the device; what is left is, in some runs, a
  quarter of a second at the very instant the microphone opens. `UtdmClient.initialize` now also asks the audio
  library for its AI residual-echo suppressor (`UTD-AiRes/Enabled,t:300,s:500,gate:1/`) when the AI noise suppression is
  on and the app runs as 64-bit ARM (the ABI of the app's process, not what the phone supports; never on 32-bit ARM).
  Measured on a Samsung A17 (Android 17) with this release's defaults (AI noise suppression floor 30), the far end
  talking and the user silent, the first 14.5 s after the microphone opens, 10 runs each way: echo above −45 dBFS at the
  listeners in 1 of 10 runs with it (a single 0.25 s burst at −36 dBFS at the very instant the microphone opened) against
  8 of 10 without it (`UTD-AiRes/Disabled/`: up to 1.5 s, up to −28 dBFS); a first check of 4 runs on the same build had
  one such 0.25 s burst too (−32 dBFS, at the instant the microphone opened). The user's own voice is not removed (the
  double-talk loss is about 4.4 dB, the same as with the noise suppression alone). Cost per 10 ms of audio: about
  130 µs at the core's maximum clock, 391 µs raw at the clock it really ran at (about 32 % of the maximum). **A CPU guard** in the audio library turns it off for the rest of the
  process on a phone too slow for it (two 5 s windows in a row over 400 µs per 10 ms at the core's maximum clock, or over
  1.5 ms whatever the clock); the echo canceller then goes on with its own estimate in place, with no echo burst.
  **In the music/singing mode** (`UtdmAudioProcessing.setMusicMode(true)`, and while `UtdmMusicPlayer` plays a song) it is
  bypassed like the AI noise suppression and comes back when the mode ends (host-tested; on a Samsung A17 its state was seen switching to bypassed while a song
  played, the sound itself is not measured on a phone yet). **Off:** the server sends
  `UTD-AiRes/Disabled/` (kill switch, read once when the engine is built), and `UTD-AiNs/Disabled/` turns both off.
  Measured on one phone model so far; an unmute right after the app was in the background while muted (the capture
  starts anew there; before, up to a second of echo) is not measured with it yet.
* **New: `UtdmAudioProcessing.configureEngine({softwareVoiceProcessing, fieldTrials})`** answers, per setting, whether the audio library took
  it (`{}` on another platform or an older library), and **`UtdmAudioProcessing.engineConfig()`** returns what the library holds now. They
  need the audio library build that has `setUtdSoftwareVoiceProcessing` / `setUtdFieldTrials` (patch 0010); this release pins
  `io.utdstream:rtc` build `20261123T150003Z` (AAR sha256 `af693047fcd58c6134a4f94e36e8f58fa7acd3365d6a043f99af6907ca3cbf67`), which has
  them. With the stock library or an older build the calls answer "not available" and
  nothing else happens.
* **Same classes, different native library.** The Java API is the stock one (`org.webrtc.*`) plus fourteen static methods on
  `ExternalAudioProcessingFactory` (`setUtdMusicMode`, `getUtdAiNsState`, `getUtdAiNsCpuUs`, `getUtdAiNsModel`, `getUtdAiResCpuUs`, `getUtdAiNsCpuRawUs`, `getUtdAiNsClockPercent`, `setUtdSoftwareVoiceProcessing`, `getUtdSoftwareVoiceProcessing`, `setUtdFieldTrials`, `getUtdFieldTrials`, `getUtdAiResCpuRawUs`, `getUtdAiResClockPercent`, `getUtdAiResState`); a comparison of the two libraries found no
  other change in the Java API or in the exported native symbols, so code that compiled against the stock library compiles and links
  against ours. The native library is loaded as `utdstream_rtc` instead of `jingle_peerconnection_so`. Its size is about 10 % larger per
  ABI. The library is built from the same WebRTC revision as the stock one (M144, `ec20be4f`), by us, with our patches
  (licences: see the `NOTICE` inside the AAR).
* **How an app gets it: nothing to do.** The plugin adds the repository (`https://maven.udt-stream.com/`, asked for the group
  `io.utdstream` only) to the app's build and replaces the stock `io.github.webrtc-sdk:android` dependency, which `flutter_webrtc` brings,
  with ours, so the APK holds ONE copy of `org.webrtc`. **A Flutter app cannot use `RepositoriesMode.FAIL_ON_PROJECT_REPOS`** (Flutter's own Gradle plugin adds a project repository, so the build fails before it reaches us); with `RepositoriesMode.PREFER_SETTINGS`, which ignores project repositories, add these two lines to the
  `dependencyResolutionManagement { repositories { ... } }` block of your `settings.gradle` (`flutter_webrtc` needs the first, we need the second):
  `maven { url = uri("https://jitpack.io") }` and
  `exclusiveContent { forRepository { maven { url = uri("https://maven.udt-stream.com/") } }; filter { includeGroup("io.utdstream") } }`.
  The first build downloads the AAR (all four ABIs, about 53 MB; the APK keeps only the ABIs it targets); builds without network access need the artifact in your own mirror.
  If your app has a dependency override on the webrtc-utd fork of flutter_webrtc, you can keep it or remove it: both build
  and use the UTD Stream library with 2.12.0; the fork is no longer required.
* **What an app sees.** A different native library name inside the APK (`libutdstream_rtc.so`). An app that referenced the stock library
  file by name (`jingle_peerconnection_so`), or that keeps ProGuard rules for it, must follow; the Java classes are unchanged, so the
  usual `-keep class org.webrtc.**` rules still apply.
* **Checked on clean apps (Flutter's current Gradle, AGP 9.0.1) and on a handset (Samsung A17), for the build and `aiNsState()` only (the mute behavior has its own measurements, in the release notes of the audio library build):** the build passes without a duplicate `org.webrtc` class, the APK holds
  `libutdstream_rtc.so` and no `libjingle_peerconnection_so`, and `UtdmAudioProcessing.aiNsState()` answers a number. Not yet checked: an app that
  closes its repositories.
* **How to check that you have it:** `UtdmAudioProcessing.aiNsState()` answers an integer instead of null on Android.


## 2.10.2

**Fix: a room whose full restart could not re-publish a local track stayed "reconnecting" for ever.** After the engine rebuilds the connection it re-publishes the local tracks and only then emits `RoomReconnectedEvent`. A re-publish that threw (the microphone track was already gone: `addTransceiver(): track is null`) ended the handler before the event, so the room never said it was back although both peer connections were connected; an app that waits for the event (`utd_stream_sdk` does) stayed on "reconnecting" until it was closed (measured on a handset, more than 100 s). The failure is now logged (warning) and `RoomReconnectedEvent` is emitted either way. **New, additive: `RoomReconnectedEvent.republishFailed`** (a list of `TrackSource`, empty by default and after a resume) names the local tracks that could NOT be published again after a full restart (`[TrackSource.unknown]` when the re-publish itself threw); a track that fails no longer stops the ones after it (`LocalParticipant.lastRepublishFailures`). A track listed there is not published: publish it again (`setMicrophoneEnabled(true)`) or show it as off. `utd_stream_sdk` 0.5.3 does that for the microphone by itself. Nothing else changed on the success path. Test: `test/core/restart_republish_test.dart`.

## 2.10.1

**Fix: an app created with the current Flutter (Android Gradle Plugin 9) did not build with this plugin.** The plugin compiled against
Android 34 while `connectivity_plus`, `device_info_plus`, `flutter_webrtc` and `androidx.core` 1.18 require 36, so the app failed at
`:utd_media_client:checkReleaseAarMetadata`. The plugin now compiles against 36. Nothing else changed: no Dart API, no manifest, no
`minSdk`. If you pinned `compileSdk` for the app, nothing to do; if your build failed with that message, upgrade to 2.10.1.

## 2.10.0

No public API was removed or changed: an app on `^2.9.9` that upgrades keeps compiling. **It is NOT a drop-in upgrade for the
Android manifest, though:** this version's plugin manifest is merged into EVERY app that depends on it, whether or not the app
ever calls `UtdmForegroundService.start`. See "Android manifest merge" below, and read it before you upgrade an app that
targets Android 14 (API 34).

* **Android manifest merge (read before upgrading).** The plugin's `AndroidManifest.xml` now adds to every app that uses this
  package the permissions `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MICROPHONE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`,
  `POST_NOTIFICATIONS` and `WAKE_LOCK`, and a `<service>` of type `microphone|mediaPlayback` (`io.utd.media.plugin.UtdmForegroundService`,
  not exported). Nothing runs until Dart calls `start`, but the declarations are in the app regardless. **An app that targets
  API 34 and declares a foreground service must complete the foreground-service declaration in the Play Console (Microphone
  and Media playback types), even if it never starts this service; without it the upload can be rejected.** If you do not want
  any of it (your app has its own service, or does not use a foreground service), remove it in your app's
  `android/app/src/main/AndroidManifest.xml`:
  `<service android:name="io.utd.media.plugin.UtdmForegroundService" tools:node="remove" />` and a
  `<uses-permission android:name="..." tools:node="remove" />` line for each of the five permissions above (add
  `xmlns:tools="http://schemas.android.com/tools"` to `<manifest>`). Apps on the UTD kits (`utd_audio_room_kit` 3.15.0 and
  `utd_stream_sdk` 0.4.0) start the service for you by default; see their changelogs.

* **New: `UtdmForegroundService` (Android).** `start([UtdmForegroundServiceConfig])` / `stop()` / `isRunning` for a foreground service of
  type `microphone|mediaPlayback` with an ongoing, low-importance notification whose title, text, small icon, channel and id are the
  app's. Android 9+ silences the microphone of a backgrounded app without one, and Android 14+ requires the type and
  `FOREGROUND_SERVICE_MICROPHONE`; the plugin's manifest declares the permissions and the service (see "Android manifest merge" above for the Play Console
  declaration and how to remove them). Nothing runs until Dart calls `start`; on other platforms the calls do nothing and answer false.
  **`UtdmForegroundServiceConfig(microphone: false)`** starts the same service as `mediaPlayback` only, for a user who listens to a
  room and is not on the microphone (the app needs no `RECORD_AUDIO` for it). Calling `start` again on the running service with
  `microphone: true` switches it to `microphone|mediaPlayback` and back, inside the same service: Android 12+ does not allow a
  foreground service to be STARTED from the background, but a running one can change its type. **While it runs the service holds a
  partial wake lock and a Wi-Fi lock** (`WAKE_LOCK`): the wake lock keeps the CPU awake with the screen off; the low-latency Wi-Fi lock
  is applied by Android only while the screen is on, so it may do nothing in the background; both are released
  with the service, and the wake lock has a timeout as a safety net (11 hours by default, or `UtdmForegroundServiceConfig.wakeLockTimeout`;
  calling `start` again restarts it). An app that removed `WAKE_LOCK` from its manifest runs without them. **A refused microphone type no
  longer ends a running listener service:** when Android refuses the switch to `microphone|mediaPlayback` (the app is in the background,
  or `RECORD_AUDIO` is missing) the service stays as `mediaPlayback` and `UtdmForegroundService.microphoneRefused` fires (true: still
  running; false: it stopped), so the app takes the user off the microphone while they keep hearing the room. A `stop()` that arrives before
  the system delivered the `start` is served right after `startForeground` (stopping first crashed the app with
  `ForegroundServiceDidNotStartInTimeException`); if the system never delivers that start, the stop is carried out after 10 seconds.
* **Fix (Android, media audio profile): the room no longer falls to the earpiece when a speaker leaves a seat.** On the media profile
  (`UtdmClient.initialize(mediaAudioProfile: true)`) the audio configuration is re-applied each time the number of audio tracks changes
  (a speaker takes or leaves a seat, you included). It used the stock `media` preset, which has `forceHandleAudioRouting` off, so each
  change switched the library's device handling off and the output fell back to the earpiece: a listener heard the room low from the
  ear piece after somebody stepped down, and a charger plugged in moved the sound to the loudspeaker for a moment and back. The profile now
  uses the same preset with `forceHandleAudioRouting` on, and after each change the output is put back on the loudspeaker (a connected
  Bluetooth or wired headset first) unless the app chose otherwise with `Hardware.setSpeakerphoneOn(false)`. The communication profile (calls,
  and a publisher without `mediaProfileWhilePublishing`) is unchanged. **Tested on a handset: the loudspeaker route. The Bluetooth /
  wired-headset preference is reviewed in the code (it is the library's own `setSpeakerphoneOnButPreferBluetooth`) but was not tested with a
  real headset.** Apps on `^2.9.9` with `mediaAudioProfile: true` get the fix by
  upgrading this package alone.
* **New: `UtdmAudioProcessing` (Android), the controls of the AI noise suppression of the UTD audio library.**
  `setMusicMode(bool)` tells the noise suppression that a singing or music seat is speaking, so it leaves the voice alone (the
  speech-oriented model would clip a song; without the call a singer is processed as speech); `aiNsState()` and `aiNsCpuUs()` give
  the state of the suppression and the microphone-path time it takes per 10 ms, for a quality report. They call three static methods of
  `org.webrtc.ExternalAudioProcessingFactory` that exist only in a build of the audio library that carries the noise-suppression stage
  (found by name when called): on any other build, and on every other platform, each call answers false / null and changes nothing, so
  nothing breaks with the audio library you already use. The field trial that turns the suppression on is `UtdmClient.initialize(fieldTrials:)`
  with `UTD-AiNs/Enabled,model:rnnoise,floor:N/` (the SDK and the kits set it from the engine's per-device audio profile). New with this library: `UtdmAudioProcessing.aiNsModel()` (which
  model runs) and `aiResCpuUs()` (what the layer after the echo canceller costs), both null on a library without them. And, for telling a slow phone clock from a slow model: `aiNsCpuRawUs()` (the processor time of the suppression thread per 10 ms at the clock the cores really ran at; `aiNsCpuUs()` is that time scaled to the maximum clock) and `aiNsClockPercent()` (the mean clock of those cores as a percentage of their maximum); both are null when the library has none or cannot read `cpufreq` (it answers -1).
* **The ICE state and the network type, for telemetry.** `Room.events` now carries `RoomIceStateChangedEvent` (`state`, `previous`, `isPublisher`, `restarts`: lower-case `new`, `checking`, `connected`, `completed`, `disconnected`, `failed`, `closed`; `restarts` counts the ICE restarts a resume started), and `UtdmNetwork` (`await UtdmNetwork.ensureStarted()`, then `UtdmNetwork.type` = `wifi`, `cellular`, `ethernet`, `other` or `none`, and `UtdmNetwork.changedWithin()`) reads the connectivity events the engine already used. Additive: nothing existing changes, no new permission, no polling.
* **Fix: an unanswered publisher offer no longer hangs every publish behind it.** While the publisher waits for the answer to its
  offer (`have-local-offer`), later negotiations only wait behind it; an answer that never comes (sent on a signal socket that was
  dying during a resume: measured once in eight network-cut runs on a handset) left the microphone dead until the user left. An
  offer now has 6 seconds; if it is still unanswered the engine starts ONE full reconnect (the same rule as the engine's own web client). A reconnect
  that is already running owns the recovery on its own schedule: the watchdog never stands behind a watchdog, and re-arms only
  on a new offer. `UtdmClient.negotiationTimeouts` counts the unanswered offers of the process, and each one is logged at warning
  level. Behavior change only for sessions that would have hung.
* **Fix: `setLoggingLevel` threw `Unsupported operation`** unless the app had enabled hierarchical logging; it enables it itself now.
* **New: `UtdmClient.initialize(fieldTrials:)`.** WebRTC field trials for the engine (`Key/Value/Key2/Value2/`), sent in the same
  options map as `softwareVoiceProcessing` and `androidAudioConfiguration` and applied once, when the native engine is built. Only
  keys that start with `UTD-` leave Dart (`UtdmClient.sanitizeFieldTrials` drops the rest and any key without a value); null or
  empty sends nothing, so an app that does not pass it sends exactly the map it sent before. Needs the plugin build that reads
  `options['fieldTrials']`; an older one ignores the key.
* **New: stable error codes.** `UtdmErrorCode` lists the codes the UTD Stream engine sends in the `code` field of a
  refusal (`{"message": "...", "code": "...", "retryable": false}`), spelled as the engine sends them (including
  `rate_limited` and `media_update_failed`). `UtdmException.code` carries one (`String?`), and `ConnectException`
  gets it when a refused connect is explained by the answer of the media server's `/rtc/validate` check. **That
  answer comes from the media server (or the proxy in front of it), not from the engine, and in the usual case it
  is plain text such as `access denied`, so against a real media server `ConnectException.code` is `null`** (measured: a 401 with a plain-text body). Do not rely on this package to surface UTD Stream engine error codes; take them from the engine's own REST answers (the kits' error catalog does that). It is filled only if that answer happens to be JSON
  and contains a string `code`; any other body (plain text, HTML, empty, malformed, a non-string `code`) leaves it
  `null` and changes nothing else. Branch on `code`, never on `message`: the text is free and can be reworded. A code
  this version does not know is passed through as-is. `UtdmErrorCode.fromBody(String?)` parses a body and never
  throws. No constructor changed incompatibly: the new parameter is optional and named.
* **New, opt-in: `UtdmClient.initialize(mediaProfileWhilePublishing: true)` keeps a speaker on the media profile (Android).**
  Until now, with `mediaAudioProfile: true`, anyone holding a local microphone track was moved to the communication
  profile (`MODE_IN_COMMUNICATION`, voice-call stream) and everyone else stayed on `MODE_NORMAL`. With the new flag the
  speaker stays on `MODE_NORMAL` + the music stream too, so a room is never a phone call. Default `false`: an app that
  does not pass it behaves exactly as on 2.9.x (pinned by tests). It needs `mediaAudioProfile: true` (or
  `bypassVoiceProcessing`) and changes no native option. **Trade-off to know before turning it on:** the echo
  canceller then has to cope with the music-path output delay by itself; the 2026-09-20 measurement that led to the
  communication profile for speakers was about exactly that. Check ERL/ERLE per handset after enabling.
  Also pinned by a test: the default mute (`stopAudioCaptureOnMute: true`) stops and disposes the native track and
  stream, it does not only silence an open microphone (whether the platform then releases the recorder is the engine's
  behavior, verify on a device).
* **`restartConnection` does not send LEAVE (unchanged on purpose).** The signal connection is closed with no
  LEAVE, exactly as in 2.9.9. A LEAVE would reach every existing app and the engine reads it as the participant
  leaving for good, which can end a live or free a seat before the same identity rejoins. A test now pins this.
* **Internal rename (no public API change):** the generated protocol files under `lib/src/proto` are now
  `utd_rtc`, `utd_models` and `utd_metrics` instead of their earlier vendor-prefixed names. They are not exported. The protobuf package name
  in the generated code (the `PackageName` constants and the `.package.Type` names) is now `utdstream`, so the earlier vendor name is no
  longer in a built app; the wire format is unchanged (the package name is not part of the binary messages the engine sends and
  reads; only `Any` type URLs and reflection use it, and this package uses neither). The base64-encoded file descriptors in `utd_rtc.pbjson.dart` still carry the old package name inside their bytes (the `.pbjson` type-name maps
  were renamed, the descriptors were not regenerated); nothing reads them at runtime.
* **`isCloudUrl` always answers `false`.** Region discovery only ever applied to hosts of a third-party hosted
  cloud (not UTD Stream); it is off now. Every UTD Stream host, and every other host, is unchanged. Only an app that
  points this package at such a third-party cloud host loses region discovery.

* **Fix: a refused connect whose answer is not valid UTF-8 now still raises `ConnectException`.** Reading the answer's text
  threw a `FormatException` that replaced the `ConnectException` (also in 2.9.9). The text is now decoded leniently in that
  case; a normal answer is read exactly as before.

Upgrading from 2.9.9: bump to `^2.10.0`; nothing else is needed.

Not part of this package: the engine's `/ws` signaling closes (4001/4003/4006/4008) are read by `utd_stream_sdk`
and `utd_signaling`, not by this package, which talks to the media server only.

## 2.9.9

* **`DataReceivedEvent.senderIdentity` (new, optional): the identity the packet itself names, even when the
  room has no participant for it.** `DataReceivedEvent.participant` is looked up by the packet's identity, so it is
  `null` whenever the room has no entry for the sender at that moment (his first packets before he was registered,
  a packet that arrives just after he left, a participant list being rebuilt), and that `null` looked exactly like
  data sent from the Server API. A receiver that has to decide something about the sender (who to mute, whose chat
  to drop) could not tell "a participant I cannot resolve" from "the server", and a payload can name anyone.
  `senderIdentity` is the identity the server stamped on the packet; it is `null` only for data sent from the
  Server API, which carries none.

  Nothing else changes: `participant` is resolved exactly as before, the constructor parameter is optional (existing
  code that builds a `DataReceivedEvent` compiles unchanged), and no event, field or default moves.

## 2.9.8

* **The beauty filter survives a recovery re-publish.** 2.9.7 added a fallback
  that re-publishes the source when un-mute fails, but it built the new track
  bare — so the processor `restartTrack` carefully preserves on the normal path
  was dropped on exactly the un-mute that had already gone wrong. The camera came
  back plain and nothing said why. The processor is now carried across, and a
  processor that refuses to re-attach is logged rather than allowed to sink the
  recovery: a camera back without its filter still beats a camera that never
  comes back.

## 2.9.7

**Un-muting a track could fail and leave it muted for the rest of the session,
silently.**

* With `stopOnMute` (the default) un-mute runs `restartTrack()`, which throws
  outright when `sender == null` — after a reconnect takes the sender with it,
  for instance — and can also throw from `getUserMedia` when the OS has not
  finished releasing the capture device. Inside `LocalTrack.unmute` that throw
  skipped both `enable()` and `updateMuted(false)`: the track stayed stopped, the
  server was never told, and the UI showed a live microphone publishing nothing.

  Measured on a production host: after a `DUPLICATE_IDENTITY` reconnect, the mic
  was un-muted and the participant then sat in their own live stream for **365
  seconds having published zero seconds of audio** — inaudible to their entire
  room, not only to a PK opponent. The camera showed the same shape in the same
  session (6 seconds published out of 365).

  `setSourceEnabled` now catches a failed un-mute, drops the dead publication and
  re-publishes the source from a fresh track, which does not depend on the old
  sender. The failure is logged at SEVERE instead of vanishing.

# CHANGELOG

## 2.9.6

* **A resume that does not hold is no longer treated as a recovery.**

  A subscriber peer connection can fail while the `resume` that answers it
  succeeds at the signalling layer. The engine then cleared the pending reconnect,
  which zeroes `reconnectAttempts` — and `defaultRetryDelaysInMs[0]` is **0 ms**.
  So the next failure retried instantly, from a zeroed counter, and the backoff
  could never grow to reach the full-reconnect escalation.

  Measured on a live room (2026-09-22, Samsung SM-A175F): **263 successful resumes
  in four minutes, one every 0.88 s**, every one carrying `RR_SUBSCRIBER_FAILED`,
  until the user closed the room by hand. Audio dropped on every cycle. The session
  recovered the moment a *new* connection replaced it — which is now automatic:
  three resumes that fail again inside ten seconds force a full reconnect.

* **The video renderer has one writer for its track instead of five.**

  `_attach()` awaits in the middle, and `srcObject` was written from the attach
  itself, the stream-updated listener, `didUpdateWidget`, the iOS platform-view
  callback and `disposeRenderer`. Overlapping attaches resumed out of order, so the
  loser of the race wrote last. From the same session: the track was attached and
  then cleared again **16 ms later**, leaving the camera black for the remote side
  until the whole room was rebuilt. Every write now carries the attach generation it
  was issued under and stale writers are dropped.

* **Focus and exposure taps no longer throw into the app's error handler.**

  On Android these reach `CameraUtils.setFocusPoint`, which dereferences the device
  orientation enum — null before the orientation manager attaches, so it throws
  `NullPointerException: 'int java.lang.Enum.ordinal()'`. Unawaited, that surfaced as
  an unhandled async error, four times in one second on a single preview tap. Focus
  is a convenience; a handset that refuses it is now logged, not raised.

## 2.9.5

* **`preferPlatformVoiceProcessing`** — hand echo cancellation to the device on
  handsets where ours measurably does not run.

  Measured on a Xiaomi M2004J7AC (Android 12), with our webrtc fork active and
  the media profile confirmed applied on every sample: ERL frozen at -29.1 dB
  and ERLE frozen at 0.18 across 24 consecutive reports — **one distinct value**,
  which is an instantiated canceller that never processed anything. On the same
  build, in the same room, a Samsung SM-A175F reported nine distinct ERLE values
  and removed up to 12 dB.

  Nothing is left to configure on such a device: hardware cancellation is off,
  the call capture path is kept, software cancellation is requested and confirmed
  delivered. It does not run. So that handset gets the platform's canceller —
  which is what cleaned its audio in the field — and the caller decides per
  model.

  Media ROUTING is unchanged either way: a listener is still never put in the
  telephony profile.

## 2.9.4

* **Asks for the one audio configuration that works on every handset**, through
  an option our fork of the webrtc plugin adds:
  [webrtc-utd](https://github.com/UTD-Stream-Engine/webrtc-utd).

  Upstream exposes a single switch that reaches the Android audio device module,
  and it bundles five decisions: hardware AEC off, hardware NS off, stereo in,
  stereo out, and a raw MIC capture source instead of VOICE_COMMUNICATION. We
  need the first two and none of the last three — the capture source is what
  breaks software cancellation, because AEC3 aligns the microphone against what
  was played inside a bounded delay window and VOICE_COMMUNICATION is the
  low-latency path Android tunes for exactly that.

  Measured on 2026-09-21 across one live room, three handsets, one build: a
  Samsung SM-A175F cancelling 8-12 dB, a Redmi Note 9 at 0.18-1.3 dB — nothing —
  and a third reporting no stats at all. The two failing devices also never went
  quiet on the wire while their user was silent, sending 15-58 kbps of room noise
  continuously, because the noise suppressor lives in the same module and was not
  running either.

  Handing the job to the platform is not the safe answer: hardware cancellation
  is broken on a long tail of devices that advertise it (Signal ships a device
  blacklist for this), and ZEGO's own documentation says the system canceller is
  weaker on some Android handsets — which is why their default mode uses their
  own.

  **A build without the fork ignores the unknown option and falls back to the
  platform canceller**, so this is safe to send unconditionally. To pick it up:

  ```yaml
  dependency_overrides:
    flutter_webrtc:
      git:
        url: https://github.com/UTD-Stream-Engine/webrtc-utd.git
  ```

## 2.9.3

* **The platform's own echo canceller does the work again — on the path where
  it actually runs.**

  2.9.1 broke a deadlock from the software side: the Android module announces a
  built-in canceller on Android 10+, libwebrtc's AEC3 stands down for it, and
  the built-in one never engaged because the media profile is `MODE_NORMAL`.
  Sending `bypassVoiceProcessing` stopped the module claiming it, so AEC3 could
  run.

  It ran on some handsets. Measured across one live room on 2026-09-21, three
  phones on the same build: a Samsung SM-A175F cancelling 8-12 dB, a Redmi
  M2004J7AC frozen at 0.77 dB — AEC3 present and never converging — and a third
  reporting no audio-source stats at all. Software cancellation has to align the
  microphone against what was played inside a bounded delay window, and that
  window is a property of the device's audio path. Some devices fit it. Some
  never will, and no amount of tuning on our side changes that.

  So the deadlock is broken from the other side instead. Since 2.9.2 a publisher
  runs in `MODE_IN_COMMUNICATION` — the built-in canceller's home — so the
  module keeps its hardware AEC **and its hardware noise suppressor**, and the
  platform cancels on the path every phone vendor tests for its own call app.
  Where a device reports no built-in canceller, the module does not enable one
  and AEC3 runs as before: every device ends up with exactly one canceller, and
  the device's own declaration picks which.

  The cost, stated plainly: where the hardware canceller takes over, the
  software one stands down and stops reporting, so `echoReturnLoss` arrives null
  on those devices. Null now means "the platform is handling it". The device
  model that ships with every quality report is what identifies a handset that
  claims a canceller and cancels nothing.

## 2.9.2

* **The Android audio profile now follows the MICROPHONE, not the session.**
  2.9.1 let the software echo canceller run again, and on one handset it did:
  ERL ~20 dB, ERLE 6-9 dB, cancelling. On a second handset in the same live
  battle, on the same build, it sat at ERL -28 dB and ERLE 0.18 dB for the whole
  session — running, seeing the microphone far louder than the reference it was
  given, subtracting nothing. When that user muted, the other side was clean:
  the loop closed at the microphone of the device whose canceller never
  converged.

  The reason is the media profile itself. `MODE_NORMAL` plays out over the music
  path — buffered, high latency, and latency that varies by device. The
  canceller aligns the microphone against what it played inside a bounded delay
  window; past that window it cannot subtract anything. One device fits, another
  does not, and nothing in the app can tell which.

  So a publisher now gets `MODE_IN_COMMUNICATION` — Android's low-latency voice
  route, with a delay the canceller can align to — and a listener keeps the
  media profile, which is what the profile was for: no telephony state, no
  earpiece routing, other apps keep the microphone. The switch happens as the
  local audio track appears and reverses when the last one goes, so a listener
  who takes the microphone mid-session gets it too. That path used to run on iOS
  only: an Android session kept whatever profile it was given at connect for its
  entire life.

  The loudspeaker is re-asserted on every switch — the communication profile
  routes to the earpiece by default, and a broadcaster must not be moved there.

## 2.9.1

* **The media audio profile left Android 10+ with NO echo canceller at all.**
  `mediaAudioProfile` kept the software APM on at the track, as 2.9.0 intended
  — but the native audio module is built with
  `setUseHardwareAcousticEchoCanceler(SDK_INT >= Q)`, so on Android 10+ it
  announced a built-in AEC and libwebrtc's AEC3 stood down in its favour, while
  the built-in one never engaged under the profile's `MODE_NORMAL` + music
  stream. Each canceller stepped aside for the other.

  Measured on a live PK broadcast on 2026-09-20: 112 quality samples, the media
  profile applied on every one, the microphone live (`audioLevel` up to 0.85),
  and `echoReturnLoss` / `echoReturnLossEnhancement` reported on **zero** of
  them. Both sides heard themselves come back.

  The module builder exposes no "hardware AEC off, software APM on" switch, so
  on **Android only** the media profile now passes the plugin's
  `bypassVoiceProcessing` option to the ENGINE — the module stops claiming a
  built-in AEC — while `Native.bypassVoiceProcessing` stays false so capture
  constraints keep requesting echoCancellation / noiseSuppression /
  autoGainControl. AEC3 then runs. The rest of that option's bundle comes with
  it: raw MIC capture source, stereo input/output, no hardware NS.

  iOS is untouched: there the same option would bypass the voice-processing
  unit, which IS the canceller and does engage under the `playAndRecord` +
  `videoChat` recipe.

  Verification is the telemetry, not a listening test: ERL/ERLE arriving at all
  means a canceller is running.

## 2.9.0

* **Asking for media-style ROUTING was also switching every echo canceller
  off.** `mediaAudioProfile: true` exists for one thing: keep the app out of
  the OS telephony profile so a LISTENER is never "in a call" — other apps keep
  the microphone (a WhatsApp voice note works with the room open), playout
  routes like music instead of to the earpiece, and the volume buttons move
  media volume. It was implemented by also passing `bypassVoiceProcessing` to
  the native engine, which on Android bundles five audio-device-module build
  settings (hardware AEC off, hardware NS off, stereo input, stereo output, and
  `MediaRecorder.AudioSource.MIC` in place of `VOICE_COMMUNICATION`), on iOS
  bypasses the voice-processing IO unit, and — through `AudioCaptureOptions`
  being overridden in `options.dart` — also forces WebRTC's own software APM
  (AEC/NS/AGC) off. A user on the mic and on the loudspeaker was therefore
  publishing a raw, unprocessed microphone, and the room heard itself come
  back.

  Routing and processing are two different decisions and are now spelled
  separately. `mediaAudioProfile` declares only the Android media audio
  attributes; `bypassVoiceProcessing` keeps its exact previous meaning for
  callers who ask for it explicitly. Nothing about the listener behaviour the
  profile exists for changes.

* **Known limit, Android only.** A device that advertises a built-in AEC makes
  libwebrtc's APM stand down in its favour, and a built-in AEC may not engage
  under `MODE_NORMAL`. Keeping the software APM while suppressing only the
  hardware advertisement needs an ADM switch flutter_webrtc does not expose,
  and the Android audio MODE cannot be changed once a room is live:
  `setAndroidAudioConfiguration` writes cached fields, and
  `AudioManager.setMode` runs only inside AudioSwitch's one-time `activate()`,
  which is not reachable again until every peer connection is disposed. On iOS
  there is no such limit — the voice-processing unit is back and cancelling.

## 2.8.5

* **Uplink audio quality was invisible: every speaker looked perfect.**
  `packetsLost`, `jitter` and `roundTripTime` are not fields of `outbound-rtp`
  — they are what the REMOTE end reports about what it received, and live in
  the linked `remote-inbound-rtp` entry. The audio sender read all three off
  `outbound-rtp`, where they are always null, and the caller turned that null
  into a zero. Measured on production: 802,417 quality reports with round-trip
  time null in ALL of them and loss reported as 0.0000 throughout — a speaker
  losing a fifth of their packets was indistinguishable from a flawless one.
  Now resolved through `remoteId`, the same way the video sender already did.
  With no linked report yet the values stay NULL, so "not known" stays
  distinguishable from "no loss".

## 2.8.4

* **A replaced subscriber data channel no longer keeps delivering.** When the
  server opened a data channel for a label it had already opened (a subscriber
  renegotiation), the field was overwritten but the previous channel stayed
  OPEN with its message handler attached — so from then on every message on
  that label was handled once per still-attached channel, silently duplicating
  the room's own state updates and anything an app sends, for the rest of the
  session. The replaced channel is now detached and closed.
* **Fixed an unbounded listener leak on the same path.** The subscriber
  channel's state-change handler registered ANOTHER listener on the publisher
  channel every time it fired, so both the listener count and the emitted
  `SubscriberDataChannelStateUpdatedEvent`s grew without bound. It now
  subscribes once, reports the subscriber channel's own state (it previously
  reported the publisher's), and the subscription is cancelled when the
  channel is replaced or the connection is torn down.

## 2.8.3

* **Loud failure when the audio profile can no longer be applied.** The native
  engine is built once per process and flutter_webrtc builds it implicitly
  (call profile, no options) on the first native call of any kind — device
  enumeration, a video renderer, a speakerphone toggle, another kit. A
  `UtdmClient.initialize(mediaAudioProfile: true)` that arrives after that was
  silently a no-op: the room then ran in the call profile for the rest of the
  process, with no runtime way back. `initialize` now detects it and logs a
  SEVERE, unmistakable message instead; `UtdmClient.engineHasMediaAudioProfile`
  exposes the applied profile so a kit can assert it. Rule for integrators:
  the kit that owns the audio profile must be the first thing in the app to
  touch the media engine.

## 2.8.2

* **Android: a listener's first join no longer plays through the earpiece.**
  Under the media profile (`mediaAudioProfile` / `bypassVoiceProcessing`) the
  audio device module was still built with WebRTC's default
  `USAGE_VOICE_COMMUNICATION` playout attributes. Android routes that usage
  with the phone strategy, so under `MODE_NORMAL` — with nothing having forced
  the speaker — playout went to the earpiece on a large share of devices until
  something activated device routing (which only happens once a local audio
  track exists). Leaving and re-entering "fixed" it, which is exactly how it
  was reported. `initialize` now passes media attributes
  (`USAGE_MEDIA` / `CONTENT_TYPE_SPEECH`) so playout routes like music —
  speaker, A2DP, wired — by platform policy from the first frame. No API
  change; the call-profile initialize is untouched.

## 2.8.1

* Fix compile error on older Dart front-ends: `publishOptions` accesses inside the
  video `negotiate()` closure relied on flow-analysis promotion that older SDKs
  reject after an `await` ("could not be promoted due to an 'await' or 'yield'").
  Read the options once into a non-nullable local instead.

## 2.8.0

* Add `mediaAudioProfile` to `UtdmClient.initialize`: keeps the OS audio session in
  the media profile (Android `MODE_NORMAL` + `music` stream on connect, no Apple
  voice-processing IO unit — same native layer as `bypassVoiceProcessing`) while
  the software audio processing (echoCancellation / noiseSuppression /
  autoGainControl) keeps following `AudioCaptureOptions` instead of being forced
  off. Fixes degraded speaker audio (no AEC/NS/AGC at all) in media-mode rooms.
  `bypassVoiceProcessing` semantics are unchanged: media profile AND raw,
  unprocessed microphone.
* Fix `AudioCaptureOptions.toMediaConstraintsMap()`: the `voiceIsolation`
  constraint was populated from `noiseSuppression` instead of the
  `voiceIsolation` field.

## 2.7.1

* Fix iOS/macOS build failure: `ios/Classes` and `macos/Classes` Swift sources were published as
  symlink path stubs (plain-text files containing `../../shared_swift/...`) instead of real code,
  breaking `pod install` builds with "Expressions are not allowed at the top level". Sources are
  now real files.

## 2.7.0

* Realtime audio, video and data channels for Flutter across iOS, Android, Web, macOS, Windows and Linux.
* Adaptive stream and dynacast for efficient bandwidth usage.
* Screen sharing on all supported platforms.
* End-to-end encryption for audio/video.
* Declarative, event-driven room and participant APIs.