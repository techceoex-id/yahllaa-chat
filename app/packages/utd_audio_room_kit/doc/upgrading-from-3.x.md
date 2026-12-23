# Upgrading `utd_audio_room_kit` from 3.x to 4.0

**The old way is closed: minting a token with the app key (`appKey`, `X-App-Key`, `generateToken`, and the app-key fallback option) was removed in 4.0 and the engine refuses it. A project still on it stops joining rooms until it updates. There is no grace period. Read [upgrade-4.0-token-provider.md](upgrade-4.0-token-provider.md) first: it is the one change you must make.**

4.0 moves the room's connection (the dial, the recovery after a drop, the join order, the seat grid, token renewal) into
`utd_stream_sdk`. The widgets, the controller's everyday members and the join timings stay as they were. Most apps change a version
number and, if they used the old recovery settings, a few lines.

3.15.x and 3.14.2 stay on pub.dev, but an app on them that mints with the app key stops working when the engine closes that path (see above). An app that already uses a `tokenProvider` backed by its own server keeps working on them.

## 1. Versions

```yaml
dependencies:
  utd_audio_room_kit: ^4.0.0     # brings utd_stream_sdk ^0.5.0 and utd_media_client ^2.10.1
```

Run `flutter pub upgrade utd_audio_room_kit`. If your app depends on `utd_stream_sdk` itself, use `^0.5.0`. The engine does not change:
4.0 works with the engine you already use. The connection-drop report (ICE state, network type) and the extra noise-suppression numbers
need `utd_media_client` 2.12.0 and come back in 4.1.

## 2. What changed in behavior (read before you ship)

| What | 3.x | 4.0 |
|---|---|---|
| Recovery after a drop | the kit's own, 10 attempts over about 151 s | the SDK's: waits of 4, 10, 20, 40 s, then 60 s (each x0.5 to x1.5, doubled after a 429/5xx/timeout), a fresh token every attempt |
| Give-up (`onRejoinFailed`, `onForceExit`) | after about 60 s to 151 s | after **20 minutes**; a short outage is re-synced (seats are re-read) instead of ending the room |
| A failed `connect` throws | the raw media-client exception | `UTDStreamException` (code `network`); the engine's final refusal (a suspended project, a ban) is still rethrown as it is |
| `switchCamera()` | restarted the same camera | really flips front and back |
| Enabling mic or camera before the server granted publish | tried at once, the engine refused | waits up to 8 s for the grant |
| After a recovery | the kit did not bring the mic back | the SDK restores a mic that was on when the connection dropped |
| `tokenProvider` | optional, no arguments | **required**, takes a `UTDTokenRequest` |
| A `tokenProvider` that fails | the widget minted with the app_key behind it (a 403 on engines that refuse it, shown as an error) | the provider is asked again twice, then ITS error is the join's error; no app_key mint. `UTDAudioRoom(allowAppKeyFallback: true)` brings the old fallback back |
| Speaker, Bluetooth and "mute all" routing | in the kit | in the SDK (`UTDAudioMode`, `UTDRoom`), same logic; the kit calls it |
| A drop longer than the seat hold (60 s) | not applicable | the engine frees the seat; the kit shows it empty, calls `onSeatLost(released, seatIndex)` once (and `onError` `seat_lost`), and **switches the microphone off**. Take a seat again to speak. **Before 4.0.4 (and SDK 0.5.3) the microphone stayed on and kept sending audio from a user with no seat.** Rely on `onSeatLost`, not on the microphone button. A shorter drop keeps seat and microphone |

If you relied on `onForceExit` firing after about a minute without network, set the schedule yourself (section 4).

## 3. Removed

These were removed because the recovery is now one thing, owned by the SDK:

* `UTDRoomRecovery`
* `UTDReconnectionHandler` (no longer exported)
* `UTDRoomController` members `rejoinPolicy`, `autoRejoinEnabled`, `autoRejoinMaxAttempts`

Replace the three settings with `controller.reconnectSchedule` (section 4). Turning recovery off: `UTDReconnectSchedule.disabled`.

**Kept with the same signatures:** `rejoin()` (now: get back now and answer true or false; `maxAttempts` is ignored; it still answers false
and mints nothing after `leave()`, after a ban or a takeover, and after the engine's final refusal), `isRejoining`, `onRejoinFailed`,
`adoptTokenResponse`, `onDialingStopped`, `foreground`, `onBackgroundLimitReached`,
`onBackgroundMicrophoneRefused`, and every other public member of `UTDRoomController`.

## 4. New

* `controller.reconnectSchedule` (a `UTDReconnectSchedule`, exported by the kit): the waits, the jitter and the give-up of the recovery.
  Set it before `connect`; a change applies to the next recovery, not to one running.

  ```dart
  controller.reconnectSchedule = UTDReconnectSchedule.disabled;   // no recovery at all
  ```
* `controller.session`: the SDK's `UTDRoom` this controller rides (the connection state, the media operations, the events).
  `controller.dialingStoppedBy` and `controller.resumeDialing()` replace the same calls on the room manager.
* Slots: places where your app draws its own widget, each handed the member's data (`seatContainerBuilder`, `seatFrontBuilder`,
  `seatBackBuilder`, `messageBuilder`, `memberBuilder`, `pageBackBuilder`, `pageFrontBuilder`, `emptyAreaBuilder`), and
  `controller.memberData(identity)`. Additive: a room with no slot looks and behaves as before. See the README, "Slots".
* Everything that 3.15.x brought is in 4.0 as well: the foreground service for the listener and the speaker (10-hour background limit),
  the loudspeaker route keeper (`UTDAudioOutput`), the music-mode seat button (`showMusicModeButton`), the device audio profile, and the
  device quality fields (`profile_id`, `ai_ns_state`, `ns_cpu_us_per_10ms`). The `connection` event and the two extra noise-suppression numbers need `utd_media_client` 2.12.0 and are not in 4.0: they return in 4.1.

## 5. Deprecated (still works in 4.0, removed in 5.0)

| Deprecated | Use instead |
|---|---|
| `controller.roomManager` and the type `UTDRoomManager` | `controller.session`, `controller.dialingStoppedBy`, `controller.resumeDialing()` |
| `UTDAudioRoomConfig.pkWidget` | `sectionWidget` |
| `UTDBanUserAttributes.fr` / `.frt`, `UTDRoleUserAttributes.fr` / `.frt` | the attribute you need from the participant attributes |

`roomManager` keeps `room`, `connectionState`, `dialingStoppedBy`, `stopDialing`, `resumeDialing`, `lastDisconnectReason`,
`transportRttMs` and `onParticipantRemoved`, and adds `session`. Calls through it compile with a deprecation warning.

## 6. Check after upgrading

1. `flutter analyze`: fix any reference to the removed members (section 3); deprecation warnings (section 5) are not errors.
2. Join a room, switch the network off for 30 seconds, switch it on: the room should come back by itself without leaving the screen.
3. If you set `onRejoinFailed` or `onForceExit`, remember they now fire after 20 minutes, not about one.
4. Android: nothing new to declare if you already moved to 3.15 (the foreground-service entries merge from the media client; an app that
   targets API 34 declares the foreground-service types in the Play Console, see the SDK's `doc/staying-alive-in-the-background.md`).
