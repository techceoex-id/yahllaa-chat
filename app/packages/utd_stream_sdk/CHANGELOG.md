# Changelog

## 0.11.1

* **Docs: the token endpoint example.** `doc/upgrade-0.5.0-token-provider.md` and the `UTDTokenRequest` documentation now copy only the allowed fields of the device's request to the engine, and set the user, the role and the room's owner on your server. If your endpoint forwards the device's body as it is, change it the same way. No change in the SDK besides its version number.
* **Package contents.** The archive no longer ships `example/integration_test/`, the end-to-end rig of the repository. It was never part of the SDK's API.

## 0.11.0

**New: `UTDForceExitReason.serviceSuspended`.** When a project is suspended (the free minutes and the wallet are used up, or the balance is below the limit) the engine now removes everybody in its rooms in the same moment and sends each person `{"type":"_removed","reason":"service_suspended"}` first (engine guide, "The service is suspended"). The SDK maps that message to the new reason and ends the session: no redial (a new token is refused with `403 project_suspended` until the project is active again). Show a "service suspended" state; the cause is never in the message.

* **Additive.** Nothing is removed or renamed. Like `refused` in 0.4.0, the new value means a `switch` over `UTDForceExitReason` that has no default must add the case; that is why this is a minor release of a 0.x package.
* **Older SDKs and older engines.** SDK 0.10.x reads the same message as `kicked` (the session ends, nothing breaks). An engine that does not send the reason is unchanged.
* **A reason the SDK does not know** stays `kicked`, as before.
* **The city too: KICK 13.** The city shard closes a session of a suspended project with KICK 13 (`city/PROTOCOL.md`). `KickReason.suspended = 13` is now known, `kickAction(13)` ends the session with the new `CityEndReason.serviceSuspended` and the client never reconnects by itself. An SDK older than 0.11.0 counts 13 as an unknown reason (`server`), retries once, is refused by the engine (`403 project_suspended`) and ends as `refused`: nothing breaks.
* Docs: README section "The service is suspended", and the KICK rules in `doc/spaces.md`.
* Tests: `test/service_suspended_test.dart`, the new case in `test/utd_data_router_test.dart`, and the KICK 13 cases in `test/spaces/client_test.dart` and `test/spaces/rooms_wire_test.dart`.

## 0.10.0

**Closing the app takes the user out of the room at once (Android).** When the user swipes the app away the system destroys the Flutter engine and kills the process about 150 ms later, so the leave frame and the seat release the kits send on `detached` never got out (measured on a Samsung, Android 17: the media server needed about 20 seconds to notice, a guest kept the seat about 34 seconds). With recovery on, the session now sets the request on the room's foreground service (`UTDForegroundService.setLeaveRequest`, also public for a kit that owns its token flow; the service arms it in the native side whenever it runs, again after every restart), which holds `POST {engine}/api/v1/rooms/{room}/leave` and the user's bearer. The service stays alive for at most 3 seconds after the task is removed and sends it; the engine then drops the user: seat and picture go away at once. Measured with an earlier request (the seat leave) on the same phone: the request was answered 200 1.7 seconds after the removal and the seat was empty 2.5 seconds after it.
* Nothing to call and nothing changes in the API. The request is armed when recovery starts and re-armed with the newest bearer on every renewal and redial; it is disarmed when the session ends (leave, force-exit, dispose).
* **The bearer must carry the device (`did`).** The engine's leave route accepts a token with a session (`sid`), or one without a `sid` whose `did` is the device of the live session of the same identity. A token your server mints with the `device_id` the kit sends in the request has the `did`; a server that drops `device_id` when it forwards the request gets a 401 `session_required` from the leave route (handled quietly: the media server's timeout applies, as before). Forward the whole `request.toJson()['body']`.
* Android only, and only while the foreground service runs (`UTDForegroundServiceConfig.enabled`, and a listener needs `keepListening`). iOS: the system gives no such moment, the server's timeout applies as before.
* An engine without the `/leave` route answers 404 and the request is dropped quietly: behavior as today.
* Tests: `test/leave_on_task_removed_test.dart`.
## 0.9.0

**Camera frame rate with video effects (Android).** Needs `utd_media_client` 2.13.0 or newer (the dependency is now `>=2.13.0 <2.14.0`; run `flutter pub upgrade`).

* **When the app gives `UTDVideoOptions` a `processorFactory` (video effects), the camera now asks for `CameraFrameRateMode.balanced`:** a minimum of 24 fps, so a dim room no longer drops the camera to about 16 fps while the effects run (measured on a Samsung SM-A175F: 16 fps before, 25 fps with the mode). The cost is a noisier picture in weak light. On a phone whose camera lists no 24 to 30 range the camera gets a fixed 30 fps. Other platforms ignore it.
* **No behavior change without effects:** with no `processorFactory` the mode stays `auto`, exactly as in 0.8.x.
* The capture is still capped by the tier's `maxFrameRate`, but the camera range now starts at 24 fps, so with effects the camera may produce more frames than the encoder keeps (the surplus is dropped).
* `utdSdkVersion` reports 0.9.0.

### Upgrading

Run `flutter pub upgrade` so the app resolves `utd_media_client` 2.13.0 (it also resolves the new audio library build the plugin pins). An app that uses no effects needs no code change. To keep the old camera behavior with effects, pass your own `RoomOptions` instead of `UTDVideoOptions`.

## 0.8.1

Patch: nothing public changes, no behavior changes. The package archive no longer carries the repository's end-to-end rig (`example/e2e/`) and test suite (`test/`). `utdSdkVersion` reports 0.8.1.

## 0.8.0

**UTD Spaces: people seen through the window of a room.** Additive and opt-in: nothing of 0.7.1 is removed or changes for an app that does not set the new parameter (HELLO `caps` is the same, the shard sends the same). Everything outside `package:utd_stream_sdk/spaces.dart` is untouched.

* **New, opt-in: `UTDCityClient(windows: true)`.** Says HELLO `caps` bit 6 (`WireCaps.windows`, 64). A shard that knows windows then shows the players of a room the street people inside the cone of an open window of that room. Default `false`: a client that does not say bit 6 is never shown such a person.
* **New: `CityEntity.isViaWindow`** (bit 1 of `flags`, `EntityFlags.viaWindow`). True for a person who stands in the street and is seen through a window: draw them outside the room. The same `id`, `gen` and `publicId` as in the street. They leave with a DESPAWN when the window closes or they leave the cone. `UTDSpacesClient` is the same class, so it has the same parameter.
* **Not in the SDK:** opening and closing a window (`PUT .../windows/{window}`) is a call of your server with the project secret, never of the app. See `doc/spaces.md`.
* Three new golden vectors of the engine (`spawn_via_window`, `delta_via_window`, `hello_windows`), byte for byte both ways; 10 new tests (`test/spaces/windows_test.dart`) and 11 new mutants (`tool/spaces/voice_mutants.txt`, run them with `MUTANTS_ONLY='^(windows_|via_window_|delta_without_flags|delta_flags_not|sampled_entity|copy_with_drops|caps_bit_is_not_64|flag_is_not_bit_1)' sh tool/spaces/mutate_voice.sh`). The default `clientVersion` of HELLO says `utd_stream_sdk-spaces/0.8.0`.
* **Upgrade guide:** from 0.7.1 change nothing. To use windows: set `windows: true` and read `isViaWindow` where you draw. It only has an effect against an engine that has windows (the engine's `city/PROTOCOL.md`, Windows) and a map that has them.

## 0.7.1

**A fix of the video options of a live stream: the join and the session now take `videoOptions`.** In 0.7.0 `UTDRoom(videoOptions: ...)` worked, but `joinLiveStream` and `UTDLiveStreamSession` had no `videoOptions` parameter and built their room with the old options, so an app that joined through the SDK could not reach them; the 0.7.0 line "`UTDRoom` (and so a session)" was wrong for a session built by the SDK. Nothing is removed and nothing changes for an app that does not pass the new parameter: the room of the session is the one 0.7.0 built.

* **New, optional: `videoOptions` on `UTDStreamClient.joinLiveStream`, `UTDStreamClient.joinLiveStreamWithToken` and `UTDLiveStreamSession`.** `client.joinLiveStream(identity: 'u1', roomName: 'show', asHost: true, videoOptions: UTDVideoOptions(quality: UTDStreamVideoQuality.sd))`. The session builds its `UTDRoom` with them (the reconnection schedule of the client is kept). Without it, the same room as 0.7.0. See `doc/live-video-options.md`. `UTDStreamClient.connectLiveRoom` is public only as a test seam: do not set it.
* **Correction of 0.7.0:** the video options reach a session only through this parameter (or an app that builds its own `UTDRoom`). The audio room has no video options.

## 0.7.0

**Live streams, phase 3: video options, the camera and its processor, the video quality sample, PK battles, the kill switches of every room answer, and a token request that is asked again.** Nothing was removed from the public API: every class, method and parameter of 0.6.0 is still there with the same signature (the new parameters are optional and the new entry points are new files). Two things can change what an existing app sees, both listed below: the `utd_media_client` constraint is narrower (`>=2.12.0 <2.13.0`), and a failing `tokenProvider` of `joinLiveStream` is now asked up to three times before its error reaches the app. Everything else is opt-in (`videoOptions`, `package:utd_stream_sdk/pk.dart`) or invisible. The feature order below is the order of the cards: LV-20 and LV-21 (video options, camera and processor), LV-22 (quality sample), LV-23 (tests only: the live session; no change in `lib`), LV-24 (PK), LV-25 (kill switches), LV-27 (token retry).

**Upgrade guide:**
* Nothing to change in your code to stay on the old behavior, except the dependency: if your app pins `utd_media_client` to `^2.12.0` it resolves to 2.12.x as before (2.12.1 is the latest); a constraint that asks for `utd_media_client` 2.13 or newer cannot resolve with this SDK until the PK adapter has been reviewed against it (see the PK bullet).
* If you wrapped `joinLiveStream` in your own retry, remove it (see the token bullet): the kit asks again after 400 ms and 1200 ms.
* To use video options: `UTDRoom(videoOptions: UTDVideoOptions(quality: UTDStreamVideoQuality.sd))`. To use PK: `import 'package:utd_stream_sdk/pk.dart'` (do not import it next to the live kit's own PK classes without a `show`/`hide`: the kit 4.x defines `UTDPkBattle` itself).
* Tested here with `utd_media_client` 2.12.0 and 2.12.1. The PK publish in the opponent room (`lib/src/pk/pk_media_backend.dart`) was not tried on a device yet; the four measurements are in `doc/live-pk.md`.

* **New, opt-in: `UTDVideoOptions` (live video options).** `UTDRoom(videoOptions: UTDVideoOptions(quality: UTDStreamVideoQuality.sd))`: the tiers `low`/`sd`/`hd`/`fullHd`/`auto` with the numbers of the live kit 4.0.3, simulcast layers, H.264 with a VP8 backup, adaptive stream and dynacast, a processor factory for the camera. `UTDStreamDeviceClass` decides `auto`. The room puts the video processor back after a camera flip, a camera turned on again and a redial, and (opt-in with `videoOptions`) pauses the remote video while the app is in the background (`pauseVideoInBackground`, `inPictureInPicture`). Without `videoOptions` nothing changes. See `doc/live-video-options.md`.
* **New: the video sample of the quality report (`UTDQualityVideoSample`).** The reporter adds `video` (`direction` send/receive, bitrate, fps, packet loss, size, `quality_limit`, frozen frames; `source_fps`, `freeze_count`, `total_freeze_ms` when the media client reports them) to a report that has video; a report without video is unchanged. `UTDQualityApi.report` is unchanged (the video travels in `extraTop`). See `doc/live-video-quality-sample.md`.
* **New: `package:utd_stream_sdk/pk.dart` (PK battles, stage 1: the REST calls and the model).** `UTDPkApi` and `UTDPkBattle`, moved from the live kit. A separate entry point so that an app that imports the kit does not get an `ambiguous_import`. No score call (points come from your server). **Dependency: `utd_media_client` is now `>=2.12.0 <2.13.0` (was `^2.12.0`).** The PK publish leans on an internal member of the media client (`markDetached`) and an internal constructor; a newer minor could remove them and break the compile of your app. **Any upgrade of `utd_media_client` needs a review of `lib/src/pk/pk_media_backend.dart` first.** Stage 3: the publish of the host camera and microphone in the opponent room (`UTDPkMediaPublisher`; not tried on a device, see `doc/live-pk.md`), and `UTDRoom.createRoomListener()`. Stage 2: `UTDLiveStreamSession.battles` (`UTDPkController`): invite, answer, end, the random match, the host-only rule, the `_pk_*` messages. See `doc/live-pk.md`.
* **The kill switches of the engine (`audio_profile.disabled_trials`) are read from EVERY room answer of a live stream, the redial's included.** Before, only an answer that came before the audio library was built counted: an answer after it (a second room, a redial) was dropped, so a switch the server turned on waited for a start that never saw a first answer. Now such an answer changes nothing for the running process but is kept for the next start, and what was kept is cleared only by an answer that says so (`audio_profile: {}` or `disabled_trials: []`), never by an answer with no `audio_profile` at all (an engine that does not send it, a failure that is passing), and the field trials are not touched once the engine has begun to initialise. No API removed; `UTDAudioMode.applyDeviceProfile` has the optional `explicitlyEmpty`, `UTDTokenResponse.audioProfileIsEmpty` and `UTDDeviceAudioProfile.killSwitchesGiven` are new.
* **The token request of a live stream is asked again when it fails (`UTDStreamClient.joinLiveStream`).** Before, your `tokenProvider` was asked once and a failure (a timeout, a 5xx, a dropped connection) was the user's failure. Now a failed ask is asked again after each of `UTDStreamClient.tokenRetryDelays` (400 ms, then 1200 ms: two retries, the same as `UTDAudioRoom` of the audio kit), and then YOUR provider's own error reaches the app. A final answer is not asked again: a ban, a suspended project or any 403, a room that does not exist (404), a validation error (422) and a `StateError` from your provider come out at once. Do not add retries of your own around `joinLiveStream`: the retries are the kit's. See `doc/live-token.md`. After `UTDStreamClient.dispose()` no retry is asked and the error of the last ask is the one thrown. A 401 and a 2xx answer with an empty token are asked again too. No API removed; `tokenRetryDelays` is new. `requestLiveToken` is public only as a test seam: do not call it.

## 0.6.0

**UTD Spaces moves into the SDK.** Nothing of the existing API changes. New, additive:

* `package:utd_stream_sdk/spaces.dart`: the client of the UTD Stream city engine (shared worlds: people moving and talking by distance), moved from the kit `utd_city_kit` (release candidate 3, plus its fix for `CityEntity.profileRef` while an entity moves) with the same names. `UTDSpacesClient` is the same class as `UTDCityClient`. Guide: `doc/spaces.md`.
* `package:utd_stream_sdk/spaces_voice.dart`: the media side of the Spaces voice (`MediaClientVoiceDriver`).
* `spaces_flame/` (`utd_spaces_flame`, not published): the Flame components.
* Moving from `utd_city_kit` is changing the import; nothing else.
* Voice, blocks between users: HELLO says `caps` bit5 (`WireCaps.blockedPlans`) when `voice: true`; the plan of a building room without `open` (with `subscribe` and `allow_from`) is acted on in the place the city said, and a change of the same room between open and a list is a leave and a join with the right auto-subscribe.

* **Addresses from the shard are checked (`CityUrlPolicy`).** The `ws_url` of `TRAVEL_OK` and the `url` of `VOICE_PLAN` are opened only when encrypted (`wss`, `https` for the media server), with no user name or password, and either the host of your join address (or a host under it) or in `allowedHosts` (default `*.udt-stream.com`). Anything else is refused: `CityMoveRefused(CityBuildingRefusal.untrustedAddress)` and the event `CityUntrustedAddress` for a travel; `CityVoicePlanFailed` and `CityVoiceUnavailable` for a voice plan. New parameter `urlPolicy` on `UTDCityClient` and `CityVoice` (give the same policy to both). **If your shards or media server are on a host that is neither your join host (or under it) nor `*.udt-stream.com`, set `allowedHosts`** (a sibling such as `shard2.city.example.com` after joining on `shard1.city.example.com` needs it); for local development `allowInsecureLoopback: true`. See `doc/spaces.md`.
* A voice room is judged by the city too: a room of another city is not joined, whatever the shard says.
* The token of a voice plan, room, `HELLO`, `TRAVEL_OK` and `CityJoin` is printed as `<hidden>` by `toString`; do not log the voice events field by field.
* The epoch of a voice plan still starts again at 1 on every connection (unchanged).

It includes the security fix of 0.5.6 (below): the engine's `_` messages are accepted from the server only. A participant of a Spaces city has no such message: the city speaks to the shard, not to the room's data channel.

## 0.5.6

**Security fix: the internal messages of the engine are now verified as coming from the server. Upgrade recommended.** A patch on 0.5.5: no API is added or removed.

What you may notice:
* The message types that start with `_` (the engine's own: roles, bans, seats, chat lock, ...) are reserved for the engine and are accepted from the server only: a message that has a sender, or a REST `send-data` message stamped by the engine with the sender's identity, never reaches `UTDRoom.dataStream`, `UTDRoom.dataFrames` or the router. If your app sends its own message types that start with `_` from one participant to the others, **rename them** (a type that does not start with `_` is not affected).
* What a participant may still send: the SDK's room commands (`_utd_cue`, and `_utd_gift` of the older package), **in his own name only** (`sender_id` must be the sender the room proved, and `count` at most 999: a message from a server may carry any), and `_cosmetic_update` about himself. Do not build anything that matters (money, rewards) on a command a participant sent: send it from your server.
* Tests: `test/security_regression_test.dart`.

## 0.5.5

Two fixes found by running the end-to-end voice-room test against a real engine for the first time (no API removed, nothing you must change).

* **A seat the host muted now reads `UTDSeat.muted == true`.** The engine sends the seat's `admin_muted` flag, and the SDK only looked at `is_muted` / `muted`, which the engine does not send, so a muted seat never showed as muted. A user who muted himself (`self_muted`) is still not "force-muted".
* **A kick is reported as `UTDForceExitReason.kicked`, not `banned`.** Two causes, both fixed. (1) The engine now tells the user why before removing him: a `_removed` data message with `reason: kicked` (an engine that does not send it keeps the old behavior). The SDK maps `_removed` to `kicked` (`reason: banned` to `banned`; a `_kicked` message keeps meaning "signed in on another device"). (2) A removal whose reason has not arrived yet used to be reported as `banned` at once; it now waits up to 1.5 s (`UTDRoom.removalReasonGrace`) for the data message that names the reason, and only then falls back to `banned`. A removal with no reason at all is reported 1.5 s later than before, never earlier, and never after the user has left: `disconnect()` and `dispose()` cancel the wait.
* Tests: `test/utd_seat_test.dart` (admin_muted), `test/utd_data_router_test.dart` (`_removed`), `test/utd_rejoin_test.dart` (the grace and the kick that lands after the removal; both fail without the change).
* The example's end-to-end scenario: every user has its own `deviceId` (the engine allows one token per device), the run installs with the microphone permission granted, and three steps were corrected to match the engine (an approval seats the requester; `setupSeats` clears the seats; a ban from your server is a `UTDBannedException`). `example/e2e/README.md` says how to set the media server for an emulator.

## 0.5.4

**Read this before you upgrade: this release REMOVES public API** (see Removed; an app on `^0.5.x` gets it on its next `pub upgrade`, and the app does not compile until it deletes the lines), adds two methods, and changes how the microphone is muted (through `utd_media_client` 2.12.0). **Needs `utd_media_client ^2.12.0`** (0.5.3 asked for `^2.10.1`): the mic state of a host who plays a song reads `TrackMuteHoldChangedEvent`, which exists from 2.12.0.

* **New: `UTDRoom.publishMicrophoneMuted()` and `UTDRoom.releaseMicrophone()`.** `publishMicrophoneMuted` publishes the microphone track disabled and muted (the capture is open, the far end gets silence from the first frame) after the server's publish grant, so the echo canceller learns before the user opens the microphone; `micEnabled` stays false, and `setMicrophone(true)` then unmutes the track already open. A user who may not publish gets `publishDenied` and nothing is published. `releaseMicrophone` unpublishes the track and stops the capture (the system microphone indicator goes off). `utd_audio_room_kit` 4.0.5 uses them. **The track is silent from the very first frame:** the native track is disabled before the publish (a media client before the fix of `Track.disable()` did nothing on a track that was not started, which would have sent the microphone until the mute).
* **Removed:** `UTDAudioMode.builtInPlatformEchoCancellerModels`, `UTDAudioMode.extraPlatformEchoCancellerModels`, `UTDAudioMode.usePlatformEchoCanceller` and the `preferPlatformVoiceProcessing` argument that was passed to `UtdmClient.initialize`. UTD Stream's own echo canceller and noise suppression now run on every handset with no exception (owner decision 2026-11-23), so an app has no choice of the device's canceller any more. **Upgrade step: if your app uses any of them (for example `UTDAudioMode.extraPlatformEchoCancellerModels.add('SM-A045F')`), delete that line.** The only built-in entry was the Redmi Note 9 (`M2004J7AC`), which now runs ours too. `UTDAudioMode.aecPath` always reports `software`.
* **Microphone operations are serialized:** `setMicrophone`, `publishMicrophoneMuted` and `releaseMicrophone` run one at a time, so an unmute that arrives while the muted capture is being published waits for it (no second microphone track, and the microphone is shown as open only after the unmute really ran). `releaseMicrophone` unpublishes every microphone track.
* **New: `UTDRoom.mutedByMessage`, the mic state of a host who plays a song.** While a song is sent to the room through the microphone (`utd_media_client` 2.12.0, `UtdmMusicPlayer`), a mute is NOT told to the media server as a track mute (the server would stop the audio of the track, and the song with it); the microphone is silenced in the audio library. The SDK tells the room: the data topic `utd.mic_state` is RESERVED for this (a message `{"muted": true|false}`, reliable): the host sends it each time the state changes (at most about three times a second) and sends it again, to that participant alone, to anybody who joins while it is true; the receiver believes it only from the participant the server stamped on the packet and only about that participant (a message cannot mark somebody else, and the server API cannot inject one); it never reaches the app's data stream, its events or the chat. `mutedByMessage` is the set of remote identities that said so; a participant is muted when its track is muted OR its identity is in the set. The set never holds the local participant (the local state is the native flag) and a participant that leaves is removed. The SDK reads `TrackMuteHoldChangedEvent` of the media client to know when the local microphone is held; an app that does not play songs sees no change.
* **New: `UTDDeviceAudioProfile.disabledTrials`.** **The server's kill switches reach the audio engine.** The token answer's `audio_profile.disabled_trials` (a list; every element exactly `UTD-<Name>/Disabled/`, for `UTD-AiRes`, `UTD-AiNs`, `UTD-MuteKeepsMic`, `UTD-MusicPlayer`, `UTD-RouteRealign`) is put into the field trials BEFORE the audio engine is built, and it beats any default or `Enabled` value of the same key (the noise suppression of the device profile included). It is read from every token answer (join, renew, redial), but the engine is built once per process, so only the answer that comes before the first dial counts; a key that cannot be applied is not an error. Anything in the list that is not exactly `UTD-<Name>/Disabled/` (another prefix, an `Enabled` value, extra pairs, a non-string, a non-list) is dropped, at most 16 keys: the server cannot put another trial into the engine through it. The list of the latest answer is also kept on the device (`shared_preferences`, key `utd_disabled_trials`) and read when the engine is built before any answer of that process, so the lock starts, at the latest, the next time the app is opened; an answer with no list, or with no `audio_profile` at all, clears it (that is the engine's contract: no field means no lock). **During a staged deploy of the engine, an answer from an older node that does not send the field lifts the lock until the next answer from a newer node.** The engine build waits for that read (a few milliseconds). A project that sends none changes nothing. `UTDAudioMode.applyDeviceProfile` applies it; apps that apply the profile themselves get it with no change.
* **Known limit:** if the user opens the microphone in the first five seconds or so after sitting down, a short echo (under a second) can still be heard: the echo canceller has not finished learning. The same short echo can follow an unmute right after the app comes back from the background while muted. Not fixed in this release; it is measured on a handset and being worked on.
* Tests: `test/mic_muted_publish_test.dart` (the grant wait, `publishDenied`, no second track, the unmute and the muted publish in both orders, the release of every track, `micEnabled` stays false); `test/audio_mode_engine_init_test.dart` changed (no per-model choice of canceller).

## 0.5.3

**Fixes aimed at the time the room takes to come back after the network returns, and at a room that stayed `reconnecting` on a working network (not yet measured on a handset: compare the numbers below after the upgrade).** No API change; nothing to do on your side. New dependency, already in your tree through `utd_media_client`: `connectivity_plus ^7.0.0`.

Measured on an Android APK (2026-11-22, cuts of 18 s and 80 s, the network restored by hand): the room was `connected` again 2.2 s, 17.4 s, 14.7 s, 15.7 s and 15.9 s after the network came back, and once it stayed `reconnecting` for more than 100 s (until the app was restarted). The causes, from the timing of the media engine's own events: (1) the engine retries a lost signal with waits of 0, 0.3, 1.2, 2.7, 4.8, then 7 s (plus up to 1 s), and an attempt made while the network is dead hangs for seconds, so the network could come back just after an attempt began and wait for the next; (2) a resume whose first peer connection came up but whose second did not waits 10 s for ICE, then the engine rebuilds the connection (2 to 3 s more); (3) when the engine rebuilds the connection itself, it republishes the microphone BEFORE it says it is back; a republish that fails (the local track was already gone) leaves the room `reconnecting` for ever although the media connection is up.

* **The network coming back is acted on.** While the room is `reconnecting`, an "online" event of the platform (Wi-Fi back, mobile data back, a switch from one to the other) does: (a) if the SDK's own redial is waiting between attempts, the wait is cut short after 1 s (`UTDRoom.networkSettle`; a network that just came up is not usable in its first moments); (b) if the media engine is still resuming and its signal is NOT connected, it gets 3 s (`UTDRoom.networkResumeGrace`); after that the SDK dials the room itself, at once, with a fresh token. A resume whose signal is already connected (it is waiting for ICE) is never cut by the grace: the rule below is its limit. A resume that finishes inside the 3 s is left alone (it keeps the seat and the microphone untouched). The first redial of such a recovery has no wait, the next two wait 2 s and 4 s (a network that just came up often fails the first call: DNS, the radio), then the published table carries on from its second step (10 s, 20 s, 40 s, 60 s). `UTDRejoinCoordinator(networkBack: true)` is that table.
* **A kick is no longer lost while a dial is in flight.** `UTDRejoinCoordinator.kick()` (the app back in the foreground, `retryNow`, the network back) used to end only a wait that was running; one that arrived during a dial or a mint was dropped, and if that dial failed the redial paid the table's next wait (10 s, 20 s ...). It is kept now: the next wait is skipped, once.
* **A room whose engine is back but silent no longer waits for ever.** When the media engine's signal is connected and the room is still `reconnecting` for 25 s (`UTDRoom.engineStuckAfter`), the SDK dials the room itself. 25 s because after a full restart the engine waits up to 10 s for the peer connection and then re-publishes the local tracks one after the other, each publish waiting up to 10 s (a microphone and a camera can take 20 s) before it says it is back. An engine that is NOT connected (a real outage) is never touched by this check.
* **Every takeover can be seen.** `UTDRoom.takeovers` emits a `UTDRecoveryTakeover` each time the SDK dials instead of waiting for the engine: `reason` (`networkBack` or `engineStuck`), `engineWasResuming`, `engineSignalConnected`, `sinceDrop`, `sinceNetworkBack` (debug builds also print it). Count them against your drops to see how often the engine's own resume would have worked.
* **The microphone after the engine's own recovery.** When the engine says it is back and the microphone is on in `micEnabled` but no audio track is published (a full restart whose re-publish failed, see `utd_media_client` 2.10.2), the SDK publishes it again once; if that fails `micEnabled` goes to false, so the UI never says "on" on a silent microphone.
* Nothing changes with `UTDReconnectSchedule.disabled`, with a room that cannot be redialed (nothing to mint, nothing to replay), or after `stopRecovery()` / a leave (tests for the first and the last).
* **What is NOT sped up, stated plainly.** A resume whose signal is already connected and that waits for ICE (the c18 round: the signal back at once, one peer connection up, the other never, 17.4 s in total) is deliberately left to the engine: the grace does not cut it, so it still costs the engine's 10 s wait and then its full restart (about 10 s more). What is sped up is a recovery whose signal is NOT connected when the network returns (the engine's backoff and its hung attempts). Measure c18 again after the upgrade before expecting it to change.
* What this does not promise: "connected in under 3 s" on every network. A resume that works takes about 2 s (measured); a network that comes back but cannot carry media for a few seconds (ICE gathering took 4.5 s in one measurement) still costs those seconds. The numbers above are what to compare after the upgrade. The 80 s cuts (14.7 to 15.9 s measured) are mostly an engine attempt that hangs on the dead network and a first dial that fails just after the network returns; the early kick, the 2 s and 4 s retries and the kept kick aim at that, but it is NOT proven yet: measure it (`UTDRoom.takeovers` and the time from the network back to `connected`) before relying on it.
* Tests: `test/network_back_recovery_test.dart` (a resume finishing inside the grace is left alone; a resume that does not finish is replaced at once; a sleeping redial is cut short; a resume whose signal is connected is not cut by the grace; the stuck engine is taken over after 25 s and not before; a real outage is never taken over; `takeovers` reports reason and engine state; recovery switched off and `stopRecovery()` change nothing; a kick during a dial is kept; the microphone is published again when the engine's recovery lost it (and the UI goes off when that fails); the table of the first redials).

## 0.5.2

**Behavior change (a fix): the room says `reconnecting` from the first moment the media engine starts to save the session, not 45 to 50 seconds later.** Until now `connectionState` stayed `connected` while the engine tried to resume a lost signal (about 10 attempts over 45 to 50 s), and went `reconnecting` only when it gave up (or restarted fully): an app's "reconnecting..." bar came late, actions on a dead session failed instead of waiting, and a drop the engine did resume re-read nothing. Now `RoomResumingEvent` and `RoomAttemptReconnectEvent` (both in `utd_media_client` 2.10.1) set `reconnecting` at once and open the outage clock; the tiered sync runs when the session is back (light under 15 s, full after: the seats are re-read). `rejoinNow()` during that resume waits for it (true when the session is back) instead of starting a second dial that would tear down the session being saved. With `UTDReconnectSchedule.disabled` the state is left as it was. Both events are now on `room.events`. A media-engine RESUME shorter than 2 s (`UTDRoom.minOutageForSync`) closes without the tiered sync, so a flapping network does not cost a read per blip: a resume keeps the peer connections and the reliable data channel alive, so nothing was missed. A FULL restart (`RoomReconnectingEvent`: participants and room state reset) always syncs, however short. Resume events while the room is connecting, disconnected, force-exited or already in a recovery change nothing. Tests: `test/early_reconnecting_test.dart` (drops of 0.3, 3, 5, 18 and 80 s, and the state guards; red on 0.5.1).

## 0.5.1

Docs-only patch on 0.5.0. No code change, nothing to do on your side. The 0.5.0 heading below said "not yet published to pub.dev"; 0.5.0 is on pub.dev.

## 0.5.0

**Breaking: `tokenProvider` is required; app_key minting removed.** The token comes from ONE place, your server. The SDK holds no app key and has no route that mints with one: `UTDStreamClient(appId:, tokenProvider:)` replaces `UTDStreamClient(appId:, appKey:, tokenBaseUrl:)`, and `UTDApiClient` has no `appKey`, no mint host and no `mintPost`. Upgrade guide (starts with what stopped working): `doc/upgrade-0.5.0-token-provider.md`.

- **New: `UTDTokenProvider = Future<UTDTokenResponse> Function(UTDTokenRequest)` and `UTDTokenRequest`.** What the SDK needs from your server: a join, a redial (`rejoin`, `joinOnly`) or a light session renewal (`isSession`). `request.toJson()` is what to post to your server (`kind`, `rejoin`, `path`, `body`); `toTokenBody()` / `toSessionBody()` / `engineHeaders` are the engine call. The SDK collects the device facts itself (`device`).
- **`authenticate(identity:)` stays, now through the provider** (a session request). `joinAudioRoom` / `joinLiveStream` ask the provider for the first token, for every redial and for every renewal.
- **`joinAudioRoomWithToken` / `joinLiveStreamWithToken`: `tokenProvider:` (optional, no-arg) is replaced by `request:` (required).** The client's provider does the redials; `request` says what the first token was minted for. A session that could not redial would drop for good.
- **`session.enableRecovery(...)`: `tokenProvider:` is now a `UTDTokenProvider` and `rejoinRequest:` is required.** `UTDApi.refreshSession` takes the provider; `mintRoomToken` / `mintSessionToken` are gone.
- **An empty `appId` is refused when the client is created.** `UTDApiClient.defaultTokenBaseUrl` is gone.
- Tests: `test/no_app_key_test.dart` fails if any file of `lib/` names an app key, `X-App-Key` or a mint on the SDK side.
- The example app takes the URL of your token endpoint instead of an app key; the E2E run plays that server with the Server Secret.

The SDK carries what the 4.0 kit needs to be a thin layer over it: the redial pacer and the connect budget, the engine's final answer,
`room.sendCommand` / `room.onCommand`, the seat-mode resize, the chat-bans metadata and the expired-invitation event. Everything of 0.4.0
is in it (the published 0.4.0 follows below). Needs `utd_media_client ^2.10.1` (published): **the `connection` block of the quality report (ICE state and network type) and the new noise-suppression numbers need `utd_media_client` 2.12.0 and come back in 0.6.0 with it.**

- **`UTDRoomState`: the live state of a room, usable without a session.** The seat grid, chat lock, roles, the order guard for seat snapshots and the REST re-read after a reconnect now live in one class (`lib/src/session/room_state.dart`) that follows a `UTDRoom`. `UTDAudioRoomSession` uses it; its public members (`seats`, `chatLocked`, `roles`, `seatActions`) behave exactly as before. A UI that runs its own connection can read the same state instead of parsing the data channel itself.
- **`UTDJoinFlow`: the order of a join, for any UI.** A leave during the token request cancels the join, asking for the room you are already in resumes the session in hand (no eviction, no audio drop) and falls back to a fresh join after `resumeTimeout`, the teardown of the previous room and of your own live session are bounded (2 s), and a leave during the dial cancels the result. `join()` returns `cancelled`, `resumed` or `joined`; the UI-only steps are hooks. `UTDRoom` and the sessions are unchanged.
- **`UTDTokenSource<Req, Res>` and the token expiry rules.** The replay of the last mint, `canMint`, the final-refusal hook and `mintFresh` for a UI that mints its own room tokens, plus `utdIsTokenExpiredResponse` (is this 401 an expired user token) and `utdProactiveRefreshDelay` (renew at 80% of the life).
- **The dial of the room is paced, budgeted and can be stopped for good (S-12 d, kit 4.0).** `UTDRoom.connect(url, token, roomName:)`
  now does what the UIKit's room manager always did. **Behavior change for an SDK-only app:** (1) repeated dials of the SAME
  room wait 1 s, 2 s, 4 s ... up to 30 s (`UTDRedialPacer`, `UTDReconnectPolicy`; time already spent counts; a different room
  starts at zero; a dial that connects clears it); (2) the first attempt gives its signal phase 4 s, the retries 7 s, the other
  phases 10 s (`UTDRoom.connectOptionsFor`, `UTDConnectBudget`), each attempt is bounded by 25 s (was 15 s) and the wait between
  attempts is the pacer's (1 s, then 2 s) instead of a flat 500 ms; (3) `stopDialing(refusal)` / `resumeDialing()` /
  `dialingStoppedBy`: after the engine's FINAL answer (a suspended project, a ban, a product type never enabled) `connect`
  rethrows it and dials nothing, until the app resumes; the recovery sets it by itself when it ends in `refused`. A leave during
  a dial cancels it quietly (`cancelDial()`, `disconnect()`), no retry and never `connected`. New: `rejoinNow()` (gets back now
  and answers true/false), `stopRecovery()`, `dialTrace`, and `UTDRoom.events` also carries `TrackPublishedEvent`.
  `rejoinNow()` answers false and does nothing after `stopRecovery()` (a leave, a ban) and after `stopDialing` (the engine's final
  answer); a `connect()` cancels a recovery in progress (no double dial) and its waiters get that connect's outcome; the
  engine's own refusal is never overwritten in `dialingStoppedBy`. `UTDRoom.schedule` can be replaced on a live room (the next
  recovery uses it, and the give-up of the next outage).
- **Seat state, three gaps closed (S-12 a).** A change of seat mode (`_mode_change`) gives the seats list its new length at once
  (`UTDSeatGrid.withSeatCount`: the first seats kept, new ones empty, the extra ones cut) instead of keeping the old list until the next
  `_seat_update`; the room metadata's `_chat_bans` is passed to `UTDStreamEventHandler.onChatBansChanged` (also when it is cleared); and
  `_speaker_invitation_expired` is a typed `UTDSpeakerEvent` (`UTDSpeakerEventKind.invitationExpired`), sent to the invitee and the inviter.
- **New: room commands, `room.sendCommand(...)` and `room.onCommand`.** One general message for the whole room, or for a list of people in
  it. `sendCommand(commandId:, count:, to:, extra:)` answers whether the room accepted the message (false when there is no room, the
  user has not joined, the arguments are invalid, the message is over 15,000 bytes or the send failed; it never throws), and
  `onCommand` delivers decoded `UTDRoomCommand`s in the order the room delivered them, the sender's own included once. A server sends
  the same message in the user's name (`UTDRoomCommands.encode` gives the exact shape: `{"type": "_utd_cue", "cue_id": ...}`) and that
  user sees it too; a client send is spoofable, so a charge must never rest on it. A malformed message is dropped without breaking the
  listener. Repeated deliveries of one engine message are dropped by the room's data layer; a client-sent message has no id and is
  delivered as it arrives. Messages of the earlier `utd_gift_kit` 0.1.0 (`_utd_gift`, `gift_id`) are read, never written. The SDK
  plays nothing: what a command means and how to show it is the app's. The earlier `utd_gift_kit` 0.1.0 (a gift-animation package on
  pub.dev, discontinued; nothing depends on it) is replaced by this. Contract for every platform: `doc/contract-room-commands.md`.
- **A foreground service keeps the microphone alive in the background (Android).** While the user is connected with the microphone on,
  an audio room runs a foreground service (`microphone|mediaPlayback`, a low-importance notification) and stops it when they step down,
  leave or the room ends; it stays up through a recovery. Android 9+ silences the microphone of a backgrounded app without one, and
  Android 14+ requires the type and `FOREGROUND_SERVICE_MICROPHONE`; both are declared by the media client plugin's manifest, which
  Gradle merges into your app. `UTDForegroundServiceConfig` (title, text, icon, channel; `disabled` for an app with its own service),
  on `UTDStreamClient(foregroundService:)`, `UTDAudioRoomSession(foregroundService:)` and `room.foreground.config`. On by default for
  audio rooms only. **Behavior change for an app that targets Android 14:** its Play Console needs the foreground-service declaration
  (Microphone), see `docs/staying-alive-in-the-background.md`. Also: after a recovery the SDK re-applies the audio routing (the
  Bluetooth configuration is lost with the old audio session), once the microphone is back.

## 0.4.0

Reconnection and token renewal move into the SDK (S-01, S-02). Public API additions only, with THREE behavior changes (no force-exit after 60 s, quality telemetry on by default, seat actions wait and repeat).

- **Behavior change: no more force-exit after 60 s of outage.** The SDK redials the room by itself after the media
  engine gives up, with a fresh token each time, on a published table: waits of 4, 10, 20, 40 s, then 60 s, each
  multiplied by a random 0.5-1.5, doubling after a 429/5xx/timeout (cap 120 s); about 22 redials, and
  `UTDForceExitReason.reconnectTimeout` only 20 minutes after the first drop. **Opt out:**
  `UTDStreamClient(reconnectSchedule: UTDReconnectSchedule.disabled)` (or per `join*WithToken`) gives back the 0.3.x
  behavior: no redial, `disconnected` when the media engine gives up, force-exit after 60 s of a long outage.
  `UTDReconnectionHandler` (internal, not exported) keeps the clock from the FIRST drop: a flap no longer restarts it.
- New `UTDForceExitReason.refused`: the engine gave a final answer to the redial (forbidden, room not found,
  credentials refused twice). A `switch` over `UTDForceExitReason` without a default must add the case.
- `UTDReconnectSchedule` (the table as constants: `delays`, `steadyDelay`, `giveUpAfter`, `jitterMin/Max`, `maxWait`,
  `duplicateWait`, `enabled`, `plan()`), `UTDStreamClient(reconnectSchedule:)`.
- `UTDRoom.rejoinTokenProvider`, `retryNow()`, `rejoinProgress`, `isRejoining`, `lastRejoinError`. `joinAudioRoom` /
  `joinLiveStream` wire the provider; `join*WithToken` take an optional `tokenProvider:` (without one the old token is
  replayed at most 3 times).
- `DUPLICATE_IDENTITY`: one redial after 30 s; the second within 10 minutes (or a `session_cooldown` refusal of the
  mint, now read from the engine's `code`) ends with `signedInElsewhere`.
- A ban, forbidden, not-found or validation answer on the redial ends recovery at once; a 401 is final the second time
  in a row.
- When the app returns to the foreground (`session.onAppResumed()`, automatic with a Flutter binding) a due token is
  renewed and the current redial wait is cut short.
- Token renewal: `UTDTokenResponse.userTokenExpiresIn`, `UTDTokenRenewal`, `UTDTokenRenewalEvent`,
  `session.tokenEvents`, `session.enableRecovery(identity:, tokenProvider:, ...)`. Renews through the light
  `/api/v1/auth/session` (not a room join) at 80% of the life (at least 45 s before the end); 5 retries (5, 10, 20, 40,
  60 s) then once a minute; single-flight; `expiringSoon` / `failed` (once per chain) / `lifetimeUnknown` events; a 401
  on a privileged call renews once and repeats it; stops on leave, force-exit and dispose.
- **Behavior change: quality telemetry is ON by default (S-11).** Every audio room and live stream session now posts a
  connection-quality report to `POST /api/v1/quality` every 15 s after the join. **Privacy:** the report holds numbers
  only (packet loss, jitter, round-trip time, bitrate, the mic level and echo figures, the audio route category, the
  handset model and OS version). No audio, no content, no names of headsets or users. **Opt out:**
  `UTDStreamClient(qualityReports: UTDQualityConfig.disabled)`. Add a line about it to your privacy notice if your
  policy lists what the app sends.
  `UTDQualityReporter`, `UTDQualityApi`, `UTDQualityEnvironment`, `UTDQualityConfig`, `UTDRoom.transportRttMs()`.
  The audio room and live stream sessions start it for you (`session.startQualityReports(...)`; a call session does
  not). It reads the stats of the local sender (or of all remote receivers for a listener), backs off after failures
  (x2 up to 5 minutes), stops on disconnect, leave, force-exit and dispose, and starts again when the session is
  connected again. **The wire is byte-for-byte the one the UIKit sends** (golden files, compared by a test in both
  repos); no field was added. Facts only the app or the audio layer knows (echo-canceller path, audio profile, route)
  come in through `UTDQualityEnvironment`; until the UIKit sits on this SDK (S-12) a session of the SDK reports
  `aec_path` and `profile_is_media` as null. `extraAudio` / `extraTop` are the place for telemetry v2 (merged after the
  existing keys, never replacing one, empty today). A report is a background request: a 401 on it is never repeated and
  never asks for a new token. `UTDApiClient.postWith(..., background:, headers:, timeout:)` is the new internal POST
  with options. **Known until S-12:** an app that runs this SDK and the UIKit on the same identity sends each report
  twice and the engine refuses the extra one with 429 (harmless, the first is stored).
- **Seats with understood errors (S-07). Behavior changes: take and move wait for the connection; take / leave / move
  repeat themselves.** Every seat action (take, leave, move, request, cancel, approve, reject, invite, accept,
  decline, lock, unlock, kick, mute, unmute) now publishes why it failed on `UTDAudioRoomSession.seatError` and throws
  the same exception as before (`UTDBannedException` for a ban stays), now with `UTDStreamException.engineCode` (the
  engine's `code`, verbatim) and the getter `e.seatError` (`UTDSeatError`: `code`, `message`, `messageAr`,
  `retryable`; `UTDSeatErrorCode` has the codes). For an engine that sends no `code`, the same code is worked out from
  the message and the status (the table is the engine's own, pinned by a test). Take, move and leave send an
  `Idempotency-Key` and repeat twice (0.4 s, 1.2 s, inside 14 s) after no answer or 408/500/502/503/504, never after a
  4xx or 429; the repeat's network timeout is cut to the budget left. **Behavior change:** take and move wait up to 8 s
  for a connecting or reconnecting session and then throw `connecting` / `not_connected` instead of sending (a seat
  taken before the media connection exists is a ghost). Set `room.seatActions.policy = UTDSeatPolicy(connectWait:
  Duration.zero)` to fail at once instead of waiting. `409 Already seated` after a repeat resyncs and counts as success
  when the list shows you on a seat; `404 Not seated` on leave and `409 Already on this seat` on move are success. After
  an unanswered request the seats are refreshed. After a take the SDK checks that you may publish: it waits 2 s, asks
  the engine to write the permission again (`POST /seats/reassert`, 3 times, 2 s apart; an engine without the route is
  remembered), then publishes `permissions_pending` and keeps watching 30 s; a seat muted on purpose is not reported.
  New public: `UTDSeatActions` (the one place for this logic; the UIKit uses it at S-12), `UTDSeatPolicy`,
  `UTDSeatError`, `UTDSeatErrorCode`, `UTDErrorCode.connecting`.
  The first send has its own timeout (`UTDSeatPolicy.firstSendTimeout`, 5 s; the HTTP client's 15 s would have used
  up the whole 14 s budget before a repeat could start), a repeat gets the same figure cut to the budget left (at least
  1 s), and that timeout is a deadline for the WHOLE request, connect included. With the defaults three sends that all
  time out end at about 11 s. Different seat actions of one user (take, move, leave) never overlap: the second waits for
  the first, except `leave()`: it goes at once and cancels a take / move still waiting. The wait for a connecting session
  ends at once on force-exit. An engine code this SDK does not know
  (`user_rate_limited`, `internal_error`, ...) keeps its `code` and takes `retryable` and the text from the HTTP status
  (408/429/5xx: busy, try again). The `state` the engine returns with take / move is applied to `seats` unless a newer
  push landed meanwhile.
  `UTDApiClient.post` is back to `(path, [body])`; `postWith(path, body, {background, headers, timeout})` carries the
  options (internal API). The contract test `test/seat_contract_test.dart` runs `test/contract/seat_contract_vectors.json`,
  and the audio_room_kit runs the same file.
- **Seams for a host with its own HTTP stack (S-12 a, the UIKit).** `UTDSeatTransport` (the four calls
  `UTDSeatActions` sends; `UTDApiSeatTransport` is the SDK's), `UTDSeatActions.take(beforeSend:)` (a hook after the
  connection gate, before the request) and `cancelPublishWatch()`, `UTDQualityApi.withSender`, the public
  `utdStreamExceptionFromDio`, `UTDRejoinCoordinator` and its helpers exported, `UTDTokenRenewal(isTerminal:,
  keepTrying:)`, `hasPendingRetry` and `stop()`, and `UTDRejoinCoordinator(widenAfterTransient: false)` (the waits stay exactly the
  schedule's after a transient mint failure; the default doubles them, as the published table says). Additive; nothing in the SDK imports the UIKit.
- **`UTDRoomOps`: the speaker flow, bans, roles and the chat lock as one class (S-12 b, the UIKit).** `requestToSpeak`,
  `cancelSpeakerRequest`, `approveRequest`, `rejectRequest`, `inviteToSpeak(expiresIn:)`, `acceptInvitation`,
  `declineInvitation`, `ban`, `unban`, `listBans`, `changeRole`, `listByRole`, `setCommentsLocked` (rate guard: one call a
  second; dropped calls are counted and a loop is reported once through `onIntegrationError`; `resetCommentLockGuard()`).
  It runs on `UTDRoomHttp` (a single `send`); `UTDClientRoomHttp` is the SDK's. The `actor` goes in the body only when
  given (the UIKit gives it; an SDK-only session sends none). Errors pass through unchanged. Additive; nothing in the SDK
  imports the UIKit. See the README, "SDK or UIKit?".
- **Audio rooms and live streams run on the MEDIA audio profile, never in phone-call mode (kit 4.0 / SDK 0.4.0).** The kit's
  proven media-profile code moved into the SDK (`UTDAudioMode`, `UTDAudioProfile`, `UTDDeviceIdentity`), so an SDK-only app is
  no longer put in `MODE_IN_COMMUNICATION` by the media engine. A room connect installs the media mode before it dials (Android
  `MODE_NORMAL`, music stream, media usage; iOS playback for a listener, playAndRecord + videoChat for a speaker; the engine
  is initialized with `mediaAudioProfile` and `mediaProfileWhilePublishing`; the handset model picks the echo canceller).
  **Behavior change for an SDK-only app:** (1) `UTDRoom.audioProfile` is `media` unless it is a 1:1 call (`UTDCallSession` uses
  `call`, the only place the SDK asks the OS for communication mode; a live stream has no reason for it: its host and viewers are
  the same one-way media as a room); (2) `setSpeakerOn(false)` silences the room (it disables every remote audio track, current
  and later) instead of only rerouting, because under the media profile neither platform routes a room to the earpiece;
  (3) `applyBluetoothAudioRouting()` / `setSpeakerPreferBluetooth()` use the media configuration (`forceHandleAudioRouting`
  on, no communication mode) and the iOS recipe. `utd_media_client` is now `^2.10.0`. A test keeps any room session from
  asking for `inCommunication`.
  **Rooms and 1:1 calls in the same app (same process):** every session runs ITS OS audio mode. `UTDRoom` takes a lease on its
  profile when it connects and gives it back on `disconnect()` / `dispose()` (`UTDAudioMode.activate` / `release`): a room is
  Android `MODE_NORMAL` + the music stream and the media iOS recipe, a call is `MODE_IN_COMMUNICATION` + the voice-call stream and the
  call recipe, whichever came first and however they alternate; with a room and a call live at once the newest wins and the
  process goes back to the one still live when it ends. The native engine itself is built ONCE per process and cannot be rebuilt:
  the first session decides its playout attributes and voice processing. An app that has rooms and calls calls
  `UTDAudioMode.prepare(UTDAudioProfile.media)` at start-up (before anything touches WebRTC), so the engine is the rooms' whatever
  session comes first; a call then still gets `MODE_IN_COMMUNICATION`, on an engine whose playout is the media one (check the
  call's echo figures per handset). `UTDAudioMode.engineProfile` / `engineMatches` tell which engine the process has.
- `UTDAudioMode.fieldTrials` (a `Key/Value/` string, only `UTD-` keys are passed) is handed to `UtdmClient.initialize(fieldTrials:)` when the engine is built; set it before the first session or `prepare`. Null sends nothing.
- After a recovery the SDK re-applies the audio routing (the Bluetooth / device-routing configuration is lost with the old audio session and the engine's defaults come back), once the microphone is restored. Skipped if the user turned the speaker off or left.
- **A room waits for the audio engine before it dials (bug fix).** The engine is built after an asynchronous device lookup and must be the first thing that touches
  WebRTC; a join that dialed before it finished made the plugin build the engine implicitly with no options, so the audio profile
  and `UTDAudioMode.fieldTrials` were silently dropped for the whole process (found on a handset: an app that set the field trials and
  then joined without calling `enableMediaMode()`/`prepare()` first). `UTDRoom.connect` now waits for `UTDAudioMode.engineReady`
  (at most 5 s). Anything of yours that touches WebRTC before the first join should wait on it, or call `UTDAudioMode.prepare` at start-up.
- A microphone/camera/screen-share publish that does not finish within the 10 s bound now fails with `UTDErrorCode.timeout` (was `publish_denied`, which read as a refusal). Other failures keep `publish_denied`.
- **A repeated delivery of one data message is dropped (S-12 c).** The engine stamps a unique id in each message's topic, and
  the SFU does not de-duplicate what the server API injects (one message was measured delivered 3x in 76 ms: the same
  animation three times, a seat update three times). `UTDRoom` now drops a repeat of the same id on `dataStream` and
  `dataFrames`, which the UIKit's room manager has always done. Two separate sends carry two ids and are both delivered; a
  message with no id (older engine) is always delivered; memory is bounded (512 ids). **Behavior change for an SDK-only app:**
  a message you used to receive twice now arrives once. `UTDDataFrame.id` (new, nullable) is that id. `UTDRoom.events` now also
  carries `ParticipantAttributesChanged` and `ParticipantMetadataUpdatedEvent` (a consumer that switches over `events` and
  ignores unknown events is unaffected).
- **A writing ban is visible at the device, and members can be listed (S-05).** The engine's chat-bans take
  `canPublishData` from the banned member at the media server, which then drops EVERY data packet of the device (chat,
  effects, `sendJson`) and tells him nothing. `UTDRoom.canPublishData` mirrors the permission (true until it is known),
  and `UTDRoom.sendData` / `sendJson` / `session.sendData` now throw `UTDStreamException` with code
  `UTDErrorCode.chatBanned` (`chat_banned`, status 403) when it is false, instead of sending into the void.
  **Behavior change:** for a banned device these calls used to return normally. `UTDSeatError.forCode('chat_banned')` has
  texts (EN, AR). `session.members({page, perPage})` (audio room and live stream) lists the room, 1 to 100 per page
  (the engine's default is 50): `UTDMemberPage` (`members`, `page`, `perPage`, `total` of the WHOLE list,
  `totalPages` >= 1, `degraded`, `hasNext`) of `UTDRoomMember` (`identity`, `name`, `attributes`, `joinedAt`,
  `canPublish`). A user token reads only a room it is in now (403 `not_a_member`: `UTDStreamException.isNotAMember`);
  the publishable app key is refused; 404 for a closed room; 503 `members_unavailable` is retryable; the engine caches the
  list for 2 seconds. `canPublishData` counts as taken away only once the permissions are loaded (`canSubscribe` true). `joinedAt` is a `DateTime` (the engine sends seconds since the epoch; milliseconds and ISO text are read too), and `canPublish` is null when the engine did not say (a degraded answer). `UTDChatInboundLimits` (500 characters, 5 per member per second, injectable clock) is the
  receiver's limit the UIKit uses.
- **`example/` has a complete voice room on the SDK only (S-14):** `lib/voice_room/` (seats, request, invite, mute, kick, ban, chat
  with its limits, members, room commands, the connection state) and `integration_test/` with an
  end-to-end scenario and a runner (`e2e/`). The scenario has NOT been run against an engine yet.
- **Seat revisions (S-01):** `UTDSeatGrid.rev` and `UTDSeatGrid.roomEpoch` (both nullable: an older engine sends neither). The
  audio room session drops a snapshot older than the one it shows, EXCEPT: a different `room_epoch` is a new room (the remembered
  `rev` is forgotten), and the first snapshot after a reconnect is accepted whatever its `rev` (the room may have been opened
  again while the session was away; an engine that predates `room_epoch` restarted its counter). `UTDSeatRevisionGuard` is the
  rule, exported for hosts with their own seat state (the UIKit uses it).
- A `take` of a locked, empty seat is answered `409` with the engine's old text `Seat is not available` and the code `seat_locked`: the SDK reads the CODE (`seat_locked`), the text is kept for old clients. Against an engine without codes the same text still reads `seat_taken` (the text cannot tell).
- **`UTDRoom.dataFrames` (S-14):** every data message with the participant the media server proved sent it (`UTDDataFrame.senderIdentity`; null for a message from your own backend). `dataStream` carries the payload only, so an app could not tell WHO wrote a chat line, which a ban, an attribution and a per-member rate limit all need. Additive.
- **A server-owned project tells the developer why a device cannot write its attributes.** New projects start with
  `participant_attrs_server_owned=true`: the media server refuses a device writing its own avatar, frame or name.
  `UTDRoom.setLocalAttributes(map)` throws `UTDStreamException` (`forbidden`, engine code
  `participant_attrs_server_owned`) and, ONCE per session, raises an integration error (level SEVERE, visible in release
  builds) saying to send `attributes` from the backend when it mints the token. `mintRoomToken(attributes:)` sends them
  (the engine accepts them only from a server with `X-App-Secret`: a dev tool or a test; a real app does it in its
  backend). `utdIsServerOwnedAttributesRefusal` and `utdServerOwnedAttributesMessage` are exported.
- **`_kicked` names the device (engine `by_device_id`, optional).** `UTDRoom.handleKicked(reason:, byDeviceId:)`, wired for
  audio room and live stream sessions. `signed_in_elsewhere` with a device id: the SAME device as this one is ignored
  completely (the message reached the legitimate session; "this device" is the id the session was minted with, an explicit `deviceId:` of a join included, `joinAudioRoomWithToken(deviceId:)` for a token minted elsewhere), ANOTHER device ends the session at once with
  `signedInElsewhere`; no id (an older engine or client): the old rule. The id is an opaque value: compare it, never show
  it. `UTDDataRouter(onKicked:)` carries `(reason, byDeviceId?)`. The WS signaling close (4003) is unchanged.
- **`UTDRoom.noteSupersededBy(deviceId)`**: when the engine names the device that took the session over, a takeover by
  ANOTHER device ends the session at once with `signedInElsewhere` (the user moved to another phone), while a takeover
  by this same device (a drop and a quick return) keeps the 30-second, limit-of-two rule. When the engine does not
  say, the same-device rule applies.
- **A guest's redial never revives a closed room.** The guest's rejoin mint sends `join_only: true` (a host's does not: a host may reopen their own room), and every rejoin mint sends `X-UTD-Reason: rejoin`;
  an engine that supports it answers a closed room with 404 `room_not_active`, which ends the session with the new
  `UTDForceExitReason.roomClosed` (one mint, no dial). An engine that does not know the field ignores it and behaves as
  before. `UTDErrorCode.roomNotActive`. A `switch` over `UTDForceExitReason` without a default must add the case.
- Needs `utd_media_client >= 2.7.0` as before. Not run against a real media server in this release: the table, the
  redial loop, the duplicate rule and the renewal are tested with a virtual clock and stubs; the 90-second network cut
  against a live server is the S-14 end-to-end test.
- **The engine's audio settings for the handset are read and applied (`UTDTokenResponse.audioProfile`, `UTDAudioMode.applyDeviceProfile`).**
  The token request now sends `device_manufacturer` (lower case) and `android_sdk` on Android, next to the device fields it already
  sent, and the engine answers with `audio_profile` (the row of its per-device table that matched, the settings to use, and the settings
  of the rungs after it). `UTDDeviceAudioProfile` reads it tolerantly: a value it does not know is kept as text and treated as not
  supported. Today it carries the AI noise suppression into the audio engine: `ns.model: rnnoise` becomes the field trial
  `UTD-AiNs/Enabled,model:rnnoise,floor:N/` (N is `ns.strength_db`, 20 when the row sets none, bounded to 0-100); `webrtc` or no `ns` asks
  for nothing; `df3` and `gtcrn` are not in this build, so the first later rung that is supported is used. **The audio engine is built once,
  at the first dial of the process, with the trials of that moment:** `join*WithToken` applies the profile before the dial, and a mint
  after the engine exists changes nothing. A trial the app already put in `UTDAudioMode.fieldTrials` for `UTD-AiNs` wins.
  `UTDAudioMode.appliedDeviceProfileId` is the `profile_id` to put in the quality reports. An engine that sends no `audio_profile` (or a
  project that opted out) leaves everything as before.
- **Quality reports: `UTDQualityEnvironment.prepare`.** A function awaited before each sample, so a value that has to be asked of the platform
  (asynchronous) is fresh when the synchronous functions of the environment read it. Nothing changes for an app that does not pass it.
- **A foreground service keeps the user in the room in the background (Android).** While the user is connected to an audio room it
  runs a foreground service with a low-importance notification: `mediaPlayback` ("Listening in the room") for a listener, and
  `microphone|mediaPlayback` while they are on the microphone, switching inside the same running service (it is started while the app is
  in the foreground; Android 12+ does not allow a start from the background). It stops when they leave, are removed or the room ends,
  and stays up through a recovery. **Time limit:** `UTDForegroundServiceConfig.maxDuration` (default 10 hours, `null` for none) counted
  from the moment the app goes to the background; when it runs out the SDK turns the microphone off, frees the seat, leaves the room,
  removes the notification and fires `room.foreground.limitReached` / `onBackgroundLimitReached` so the app can decide what to show.
  `keepListening: false` limits the service to the microphone only; `listeningTitle` / `listeningText` are the listener notification.
  If Android refuses the microphone type (the app is in the background, or `RECORD_AUDIO` is missing) the listener keeps the service
  and hearing the room, the SDK turns the microphone off and fires `room.foreground.microphoneRefused` / `onMicrophoneRefused`.
  The service also holds a partial wake lock and a Wi-Fi lock while it runs (see the media client changelog). Without one Android 9+ silences the microphone and cuts the network of a
  backgrounded app after about 5 seconds (measured on a Samsung A17). Android 14+ requires the type and `FOREGROUND_SERVICE_MICROPHONE`;
  both are declared by the media client plugin's manifest (`utd_media_client` 2.10.0), which Gradle merges into your app AUTOMATICALLY,
  whether or not the service ever starts: an app that targets API 34 must complete the foreground-service declaration in the Play
  Console (Microphone and Media playback), or remove the entries with `tools:node="remove"` (see `doc/staying-alive-in-the-background.md`).
  `UTDForegroundServiceConfig` (title, text, icon, channel; `disabled` for an app with its own service), on
  `UTDStreamClient(foregroundService:)`, `UTDAudioRoomSession(foregroundService:)` and `room.foreground.config`. On by default for audio
  rooms only (a live stream and a 1:1 call are off). **Behavior change for an app that targets Android 14:** its Play Console needs the
  foreground-service declaration (Microphone), see `doc/staying-alive-in-the-background.md`. iOS needs `UIBackgroundModes audio`.

## 0.3.0

### Added — official server-signed token support

- **`UTDStreamClient.adoptSession({userToken, identity})`** — attach a bearer
  minted by your backend (`POST /api/v1/auth/session` with `X-App-Secret`)
  exactly like `authenticate` does, without the SDK ever minting.
- **`joinLiveStreamWithToken` / `joinAudioRoomWithToken`** — join a room with a
  `UTDTokenResponse` minted by your backend (`POST /api/v1/token` with
  `X-App-Secret`): applies the per-user bearer and connects, identical to what
  `joinLiveStream` / `joinAudioRoom` do after their own mint (which now route
  through these).

## 0.2.1

### Added

- **Video Effects entitlement.** `UTDRoom.videoEffectsEntitled` reads the trusted
  `videoEffects` claim from the local participant's signed token metadata
  (resolved server-side per platform), so effects run only for entitled
  customers. Backward-compatible: returns `true` unless the claim is explicitly
  `false`.
- 1:1 calls now send the caller/callee platform (`os`) on create/accept so the
  engine can resolve the per-platform Video Effects entitlement into the call
  token.

## 0.2.0

A correctness, typing, and tooling pass on the way to full feature parity.
Hardened by an adversarial multi-dimension code review (16 verified findings
fixed): signal-client connect/auth teardown + reconnect re-checks, publish
op-epoch captured before the grant wait with all publish ops (mic/camera/screen)
tracked for cancellation, real camera flip in `switchCamera`, a single
generation-guarded seat-state writer using the engine's authoritative request
list, 403 no longer blanket-mapped to "banned" (only the actual ban is; other
403s are `UTDErrorCode.forbidden`/`isForbidden`), and tolerant JSON guards
throughout.

### Breaking

- `UTDAudioRoomSession.getSeats()` / `setupSeats()` and `UTDApi.getSeats()` / `setupSeats()` now
  return a typed `UTDSeatGrid` instead of `Map<String, dynamic>`.

### Added

- **Reconnection & resync:** a `UTDConnectionState` lifecycle (`disconnected` / `connecting` /
  `connected` / `reconnecting` / `forceExit`), tiered reconnection (light/full re-sync, then
  force-exit past the recovery window), leak-proof room teardown (a reconnect/switch can no longer
  orphan a live audio session), and bounded connect retries.
- **Realtime in-room state (no polling):** a `UTDDataRouter` decodes the engine's data-channel
  messages into typed state — the audio room exposes reactive `seats` (`UTDSeatGrid`), `chatLocked`,
  `roles`, and pending speaker requests; the live stream's `stage` updates from `_stage_update`.
  Room metadata (`_seats` / `chat_locked`) is parsed too, with an apply-generation guard so a slow
  REST re-sync can't clobber a fresher realtime push.
- **Force-exit funnel:** `_banned` / `_kicked(signed_in_elsewhere)` (and the participant-removed
  fallback) surface once as a `UTDForceExitReason` via `session.forceExit` / `onForceExit`.
- **Unified event handler:** an assignable `UTDStreamEventHandler` (zego-style, per-session) sits
  alongside the `ValueListenable`s + raw `events` stream.
- **Device control / audio routing:** `setSpeakerOn`, `setSpeakerPreferBluetooth`,
  `applyBluetoothAudioRouting` (the Android communication-mode fix), `switchCamera`,
  `muteAllRemoteAudio`.
- **Single-active-session support:** a persisted `device_id` (`UTDDeviceId`) and auto-collected
  `device_info` (`UTDDeviceInfo`) are now sent on every mint (host-overridable).
- Publish hardening: capture ops are gated on a connected room, guarded by a monotonic op-epoch, and
  bounded by a media-op timeout; `cancelPendingPublish` runs before disconnect.
- Typed seat models: `UTDSeat`, `UTDSeatGrid`, `UTDSpeakerRequest` — tolerant of both the REST
  (`seat_index` / `locked: 0`) and data-channel (`index` / `locked: false`) shapes.
- `UTDRole` / `UTDRoleChange` and `UTDSpeakerEvent` models for the realtime role/speaker signals.
- **Realtime WebSocket plane (`UTDSignalClient`):** presence (`subscribe`/`query` +
  `presenceChanges`), **incoming-call push** (`incomingCalls` — the callee finally receives the
  `call_id`), call signalling, and DM/group chat (`sendMessage`/`recall`/`read`, conversation/group
  ops, `messages`/`readReceipts`/`conversationEvents`). The signal token is minted by the host's
  backend (it requires the project server secret) via a `credentialsProvider`; auto-reconnect with
  backoff refreshes it transparently, and a 4003 close surfaces as a takeover force-exit. New models:
  `UTDPresenceChange`, `UTDMessage`, `UTDConversation`, `UTDCallInvitation`, `UTDCallUpdate`.
- **Moderation (`session.moderation`):** ban/unban/listBans, kick, changeRole, setPermissions,
  forceMute, forbid/resumeStream, lockComments/unlockComments, setRoomMetadata, room/participant
  reads, closeRoom.
- **Full audio-room ops:** `moveSeat`, `kickSeat`, `lockSeat`/`unlockSeat`, `muteSeat`/`unmuteSeat`,
  `cancelRequestToSpeak`, `listSpeakerRequests`, `rejectSpeaker`, `acceptInvitation`/`declineInvitation`.
- **Call history:** `client.getCall(id)` and `client.listCalls(...)`.
- **Quality, sound levels, screen share:** `session.reportQuality(UTDQualityReport)` (the engine
  dashboard feed), an `activeSpeakers` listenable, and `setScreenShare(bool)`.

### Notes

- `UTDProjectConfig` discovery and the chat history REST are intentionally NOT in the SDK: both the
  `/project` and `/signal` REST routes are authenticated with the project server secret, which must
  not live in a client. Expose them through your backend.
- Typed error hierarchy: `UTDBannedException` (403), `UTDRateLimitedException` (429, with
  `isTakeoverCooldown`), `UTDTokenException` (empty/malformed mint), plus the `UTDErrorCode`
  constants for programmatic branching. The HTTP layer now maps statuses to these automatically.
- A runnable `example/` app demonstrating the audio-room, live-stream, and 1:1-call flows entirely
  from the sessions' `ValueListenable`s, with the iOS/Android/macOS media permissions wired in.
- Explicit `platforms:` declaration (android, ios, macos, web).

### Fixed

- **Publish-grant race:** enabling the mic/camera now waits for the server publish grant
  (`canPublish`) before turning capture on, and flips the state flag only after the SFU accepts the
  track — no more optimistic writes the SFU can reject.
- **Listener leak:** a failed `Room.connect` now disposes its half-wired event listener instead of
  leaking it.
- **Call status:** `UTDCallSession.accept()` reflects the engine's actual status instead of
  hard-coding `active`; `end()` no longer swallows non-engine errors.
- `setMicrophone` / `setCamera` / `sendData` throw `UTDStreamException(notConnected)` when there is
  no local participant instead of silently no-op'ing.

## 0.1.0

Initial release of the headless UTD Stream SDK.

- Real-time audio/video sessions for Flutter with **no UI** — build your own interface.
- Four product types from one set of credentials: `audio_call`, `video_call`, `live_stream`,
  `audio_room`.
- `UTDStreamClient` entry point that holds credentials, mints tokens, and produces sessions.
- Per-type control surfaces: `UTDCallSession`, `UTDLiveStreamSession`, `UTDAudioRoomSession`.
- `ValueListenable` state (`connected`, `canPublish`, `micEnabled`, `cameraEnabled`,
  `remoteParticipants`) plus a raw `events` stream of low-level media room events.
- Server-authoritative permissions: the SDK reacts to seat/stage promote-demote, never elevates
  itself.
