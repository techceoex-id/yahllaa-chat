# UTD Stream SDK (headless)

Real-time audio/video for Flutter with **no UI**. You get the logic — sessions, reactive state,
and control methods — and build your own interface. Your `app_id` and ONE token endpoint on
your own server work for every product type your project enabled; the type is chosen per session. **The app holds no key that can
mint a token: every token comes from your server** (`tokenProvider`, required; see `doc/upgrade-0.5.0-token-provider.md`).

**Upgrading from 0.6.0 to 0.7.0 / 0.7.1** (live streams: video options, PK, token retries, the `utd_media_client` pin): [doc/upgrade-0.7.0-live-phase-3.md](doc/upgrade-0.7.0-live-phase-3.md).

The SDK is **server-authoritative**: publish capability, seats, roles, and bans are all granted by
the engine. The SDK mirrors that state and never elevates its own permissions, and no project secret
ever ships in the app.

## The four types

| Type | What it is | Session |
|---|---|---|
| `audio_call` | 1:1 audio | `UTDCallSession` |
| `video_call` | 1:1 audio + video | `UTDCallSession` |
| `live_stream` | one host, unlimited viewers, **engine-uncapped** co-publishers | `UTDLiveStreamSession` |
| `audio_room` | seat-based speakers + listeners | `UTDAudioRoomSession` |

## UTD Spaces (shared worlds)

Besides the sessions above, the SDK has the client of the UTD Stream city engine: people in a shared world, moving, seen by the others, and talking to the ones near them.
It is a separate import: `package:utd_stream_sdk/spaces.dart` (and `spaces_voice.dart` for the media side of the voice). Guide: [`doc/spaces.md`](doc/spaces.md). The Flame components are the package `spaces_flame/`.

## Install

```yaml
dependencies:
  utd_stream_sdk: ^0.8.0
```

### Platform setup

Declare the media permissions the SDK needs (see [`example/`](example/) for a working setup):

| Platform | Required |
|---|---|
| iOS | `NSMicrophoneUsageDescription`, `NSCameraUsageDescription` in `Info.plist` |
| Android | `RECORD_AUDIO`, `CAMERA`, `INTERNET`, `MODIFY_AUDIO_SETTINGS`, `BLUETOOTH_CONNECT` (API 31+) |
| macOS | `com.apple.security.device.audio-input` / `.camera` / `.network.client` entitlements + the usage strings |
| Web | none (the browser prompts) |

## Quick start

```dart
final client = UTDStreamClient(
  appId: '1234567890',
  // Your server mints every token (it holds the project secret). The SDK tells it what it needs: a join, a redial, a renewal.
  tokenProvider: (request) async => UTDTokenResponse.fromJson(await myServer.post('/utd/token', request.toJson())),
);

// ── Audio room ──
final room = await client.joinAudioRoom(identity: 'u1', roomName: 'lobby', asHost: true, seatCount: 8);
await room.takeSeat(0);            // engine grants publish; the SDK waits for the grant, then unmutes
room.seats.addListener(rebuildUI); // reactive UTDSeatGrid

// ── Live stream ──
final live = await client.joinLiveStream(identity: 'host1', roomName: 'show', asHost: true);
await live.goLive();               // host publishes camera + mic
await live.inviteToStage('u2');    // promote a viewer to co-publish — no engine count limit
// viewers join as `audience` (subscribe only) and can raise a hand: await live.requestStage();

// ── 1:1 call ──
await client.authenticate(identity: 'u1');         // a session from your server (calls have no room to mint first)
final call = client.callSession(UTDStreamType.videoCall);
final created = await call.start(calleeIdentity: 'u2');
// callee side: client.authenticate(identity:'u2'); await call.accept(created.callId);
```

## State: two ways to consume it

Every session exposes the same state **reactively** (`ValueListenable`s + a raw `events` stream) and
**imperatively** (one assignable event handler). Use whichever fits — or both.

```dart
// Reactive
ValueListenableBuilder(valueListenable: room.connectionState, builder: (_, state, _) => ...);
room.seats.addListener(rebuildUI);

// Imperative (zego-style assignable callbacks, per session)
room.setEventHandler(UTDStreamEventHandler(
  onConnectionStateChanged: (s) => ...,
  onSeatUpdate: (grid) => ...,
  onSpeakerEvent: (e) => ...,
  onForceExit: (reason) => leaveScreen(reason),
  onError: (e) => report(e),
));
```

Listenables available on every session: `connectionState` (`UTDConnectionState`), `connected`,
`canPublish`, `micEnabled`, `cameraEnabled`, `speakerOn`, `screenShareEnabled`, `remoteParticipants`,
`activeSpeakers`. Audio rooms add `seats` (`UTDSeatGrid`), `chatLocked`, `roles`; live streams add
`stage`; calls add `status` and `callId`.

## Connection lifecycle & reconnection

`UTDConnectionState` is `disconnected → connecting → connected → reconnecting → forceExit`. The
media engine auto-reconnects first. When it gives up, the SDK dials the room again by itself on a
**published table**, with a fresh token every time, and the state stays `reconnecting` meanwhile:

| Step | Wait before it |
|---|---|
| engine auto-resume | immediately, inside the media engine |
| redial 1 | 4 s |
| redial 2 | 10 s |
| redial 3 | 20 s |
| redial 4 | 40 s |
| redial 5, 6, ... | 60 s |
| give up (`UTDForceExitReason.reconnectTimeout`) | 20 minutes after the first drop |

About 22 redials in 20 minutes. Each wait is multiplied by a random factor from 0.5 to 1.5 (so clients dropped by
the same incident spread out), and after an engine answer of 429, 5xx or timeout the NEXT wait doubles (up to 120 s).
**There is no 60-second exit any more.** It was the default up to 0.3.x, so an app that closed the room screen on
`forceExit` after a minute of bad network will now see `reconnecting` for up to 20 minutes: show it. To get the
0.3.x behavior back (no redial, `disconnected` when the media engine gives up, force-exit after 60 s of a long
outage):

```dart
final client = UTDStreamClient(
  appId: '...', tokenProvider: myTokenProvider,
  reconnectSchedule: UTDReconnectSchedule.disabled,
);
// or per join: joinAudioRoomWithToken(..., reconnectSchedule: UTDReconnectSchedule.disabled)
```

`session.rejoinProgress` emits one event per redial for a "reconnecting..." UI. After it is back the SDK re-reads
seats and room state (light sync under 15 s, full sync after) and re-enables the microphone if it was on. When the
app returns to the foreground the current wait is cut short and the next redial happens now.

Recovery asks your server for a fresh token through the client's `tokenProvider`: `joinAudioRoom` / `joinLiveStream` wire it for you;
the `...WithToken` joins take the `request:` the first token was minted for.

What is NOT retried: a ban or kick (final), the room being deleted, a leave you asked for, and a final engine answer
on the redial (ban, forbidden, room not found, a 401 twice in a row). Those end with `UTDForceExitReason.banned` or
`UTDForceExitReason.refused` (the error is in `UTDRoom.lastRejoinError`); `refused` is new in 0.4.0, so a `switch`
over the enum without a default must add it. `DUPLICATE_IDENTITY` (another session of the same identity took
over) is answered by ONE redial after 30 s (so a live device is not evicted at once); a second one within ten
minutes, or a `session_cooldown` refusal of the mint, ends the session with `signedInElsewhere`, so two devices cannot
evict each other forever.

**Token renewal.** The user token (the bearer of every privileged call) is renewed ahead of its expiry through the
light `POST /api/v1/auth/session` (it claims no session and touches no room): at 80% of its life, never later than 45 s
before it ends (a token under 2 minutes renews halfway). A failed renewal is retried after 5, 10, 20, 40 and 60 s, then
once a minute until the token is gone, and reported on `session.tokenEvents`. A 401 on a privileged call renews once
and repeats the call. When the app returns to the foreground a due token is renewed at once (a Dart timer does not run
while the process is suspended). The renewal stops when the session ends (leave, force-exit, dispose): a removed
device never mints again.

| `UTDTokenRenewalKind` | Meaning |
|---|---|
| `renewed` | a fresh token is in use |
| `retrying` | an attempt failed, another is scheduled (`remaining` says how long the old token lasts; the first one is raised with at least 30 s left) |
| `expiringSoon` | 30 s before expiry and no fresh token yet |
| `failed` | the chain gave up (raised once; a final refusal stops for good, anything else keeps trying once a minute) |
| `lifetimeUnknown` | the engine sent no `user_token_expires_in`; the SDK assumes 1 hour. Have your backend pass the field through |

A failed/aborted connect can never orphan a live audio session.

A **force-exit** funnel delivers server-driven removals exactly once — ban, single-active-session
takeover (`signed_in_elsewhere`), kick, or an unrecoverable reconnect — via `session.forceExit` /
`onForceExit`.

**The service is suspended.** When your project is suspended the engine removes everybody in your voice rooms, live streams
and calls in the same moment, and each person first receives `{"type": "_removed", "reason": "service_suspended"}`. The
session ends with `UTDForceExitReason.serviceSuspended` and the SDK does not dial again (a new token is refused until the
project is active). Show your own "the service is suspended" screen on it; the cause (balance, invoice, abuse) is never in
the message, so do not guess one. Added in 0.11.0, so a `switch` over `UTDForceExitReason` without a default must add the
case; an app that does not handle it ends the session exactly as for a kick. A SDK older than 0.11.0 reads the same message
as a kick (`kicked`): nothing breaks.

## Quality telemetry (on by default)

Audio room and live stream sessions report connection quality to the engine every 15 s. The report holds
numbers only: packet loss, jitter, round-trip time, bitrate, mic level, audio route category, handset model and OS
version. No audio and no content. Mention it in your privacy notice if you list what your app sends. Turn it off with
`UTDStreamClient(qualityReports: UTDQualityConfig.disabled)`.


### Connection drops (`connection`)

When the session drops and comes back (or the SDK gives up), the device sends one `connection` event to `POST /api/v1/quality`: what it
saw, so a drop the engine only notices 21 s later as a timeout can be explained. It is the same switch as the quality report
(`UTDQualityConfig.disabled` turns it off) and it never blocks or throws.

| Field | Sent as |
|---|---|
| `event` | `signal_lost` (connected to reconnecting, then back or given up), `ice_disconnected` / `ice_failed` (the ICE state of a peer connection had gone bad), `closed_by_app` (the app ended the session during the outage) |
| `ice_state`, `ice_state_prev`, `ice_restarts` | the ICE state that led to the drop, the one before it, and the ICE restarts so far |
| `role` | `publisher` while the microphone publishes, otherwise `listener` |
| `pair_local_type`, `pair_remote_type`, `protocol` | the selected candidate pair and its protocol, read while connected |
| `last_rx_ms_ago`, `last_tx_ms_ago`, `inbound_audio_active` | when audio last moved, at the resolution of a 10 s read |
| `session_age_ms`, `outage_ms`, `recovered`, `reconnect_attempt` | how long the session had lived, how long the outage lasted, whether it came back, the redial count |
| `app_state` | `foreground` or `background` |
| `net_type`, `net_changed` | the network type and whether it changed in the last 30 s (`UtdmNetwork`, from the media client) |

A field the device cannot measure is left out, never sent as a guess. Without a UI kit the event is labelled `utd_stream_sdk/<version>` (`utdSdkVersion`); a kit sends its own `X-UTD-Kit`.

## Device control & audio routing

```dart
await room.setMicrophone(true);          // gated on the server publish grant
await room.setSpeakerPreferBluetooth();  // prefer a BT headset, else loudspeaker
await room.applyBluetoothAudioRouting(); // Android fix: call after connect + publish
await room.switchCamera();
await room.setScreenShare(true);
room.muteAllRemoteAudio(true);
```

## live_stream: roles & the stage

`live_stream` is the **seatless, unbounded broadcast** (`seat_count` / `seat_mode` / `host_seat` are
ignored; the engine creates the room uncapped). **Your app** decides how many co-publisher tiles to
surface from `UTDLiveStreamSession.stage`, which updates reactively from `_stage_update`.

| Role | Publishes? | Moderates? | How you get it |
|---|---|---|---|
| `host` | yes | yes | the verified room owner (`asHost: true`) |
| `guest` | yes | no | a host-invited co-publisher (`inviteToStage`) |
| `admin` | **no** | yes | a host-promoted moderator — never on camera |
| `audience` | no | no | the default for everyone else |

Roles are server-authoritative: a non-owner's claimed role is clamped to `audience`, so a viewer
can't self-grant publish or moderation. Moderator promotion is owner-only via
`session.moderation.changeRole(id, UTDRole.admin)`.

## audio_room: seats

`seats` is a reactive `UTDSeatGrid` kept fresh from `_seat_update` + room metadata, with a REST
re-sync on reconnect (guarded so a slow fetch can't clobber a fresher push). Speakers:

```dart
await room.takeSeat(1);                 // free mode
await room.requestToSpeak();            // request mode → host approves
await room.approveSpeaker(requestId);
await room.inviteToSpeak('u9', seatIndex: 2);
// host seat ops: moveSeat, kickSeat, lockSeat/unlockSeat, muteSeat/unmuteSeat
```

### Why a seat action failed

Every seat action throws a `UTDStreamException` on failure, and every one carries a reason code:

```dart
try {
  await room.takeSeat(1);
} on UTDStreamException catch (e) {
  final reason = e.seatError;        // UTDSeatError: code, message (EN), messageAr, retryable
  switch (reason.code) {
    case UTDSeatErrorCode.seatLocked:  /* pick another seat */ break;
    case UTDSeatErrorCode.timeout:     /* result unknown, safe to try again */ break;
    default: showSnack(reason.message); // or reason.messageAr
  }
}
room.seatError.addListener(() => /* the same reason, for a UI that listens */);
```

The code is the engine's own `code` (`seat_taken`, `seat_locked`, `seat_reserved`, `request_not_approved`, ... see the
engine's error-codes reference). An engine that does not send codes gets the same codes worked out from the message and
the status, so you do not branch on the engine version. A code this SDK does not know is delivered as its string.
Local reasons: `connecting`, `not_connected`, `timeout`, `engine_busy`, `conflict`, and `permissions_pending`
(published on `room.seatError` after a take that succeeded: you hold the seat, the microphone is not open yet; it clears
by itself if the permission arrives).

What the SDK does for you: take, move and leave carry an `Idempotency-Key` and, after no answer or a 5xx (never a 4xx or
a 429), are sent again twice with the same key (after 0.4 s and 1.2 s, inside 14 s), so a lost answer never seats you
twice. "Not seated" on leave and "Already on this seat" on move are the goal state, not errors. After a timeout the seats
are refreshed. Take and move wait up to 8 s for a connecting session (`connecting` / `not_connected` otherwise). After a
take, if the media server has not let you publish within 2 s, the SDK asks the engine to write it again (3 times, 2 s
apart) before it reports `permissions_pending`; a seat the host muted on purpose is not reported. The numbers are
`UTDSeatPolicy`.

## Moderation

Host/admin operations are server-verified (`session.moderation`):

```dart
await room.moderation.ban('u9', reason: 'spam', durationSeconds: 3600);
await room.moderation.kick('u9');
await room.moderation.changeRole('u9', UTDRole.admin);
await room.moderation.lockComments();
await room.moderation.forceMute('u9');
```

## Realtime: presence, incoming calls & chat (WebSocket)

Presence, incoming-call push, and DM/group chat run over the engine's signalling WebSocket. Its
token is minted with the project **server secret**, so — to keep the no-secret-on-client guarantee —
your backend mints it and the SDK consumes it:

```dart
final signal = client.signalClient(
  credentialsProvider: () async {
    final res = await myBackend.mintSignalToken(); // your server calls POST /api/v1/signal/token
    return UTDSignalCredentials(token: res.token, url: res.url);
  },
);
await signal.connect();

signal.incomingCalls.listen((inv) => showIncomingCall(inv));      // the callee finally gets the call_id
signal.presenceChanges.listen((p) => updateDot(p.identity, p.status));
signal.messages.listen((m) => appendMessage(m));

await signal.subscribePresence(['u2', 'u3']);
await signal.sendMessage(toIdentity: 'u2', content: 'hi');
final invite = await signal.inviteCall(calleeIdentity: 'u2', type: UTDStreamType.videoCall);
```

The provider is re-invoked on every reconnect, so expired tokens refresh transparently.

## Error handling

All failures surface as `UTDStreamException`, with subtypes you can branch on: `UTDBannedException`
(403), `UTDRateLimitedException` (429, with `isTakeoverCooldown`), `UTDTokenException` (malformed
mint). Each carries a stable `UTDErrorCode`.

## Staying alive in the background

Audio rooms run an Android foreground service while the user is in the room (without one Android mutes the microphone of a
backgrounded app and closes its connection): `mediaPlayback` for a listener, `microphone|mediaPlayback` on the microphone. A user can
stay in the background for hours; the limit is 10 hours counted from when the app goes to the background
(`UTDForegroundServiceConfig.maxDuration`), after which the SDK takes them out of the room and calls
`room.foreground.onBackgroundLimitReached`. It is on by default for audio rooms; change the notification or the limit, or turn it off,
with `UTDForegroundServiceConfig`. iOS needs the audio background mode. What to put in the manifest, the Play Console declaration and
how to test it: [doc/staying-alive-in-the-background.md](doc/staying-alive-in-the-background.md).

## Rooms and calls in one app

Audio rooms and live streams run on the media audio profile (never phone-call mode); 1:1 calls run the call profile. In one process
each session gets its own OS audio mode automatically: a room is `MODE_NORMAL`, a call `MODE_IN_COMMUNICATION`, in any order. The
native audio engine, however, is built once per process, and the first session decides its playout attributes. If your app has both,
prepare the engine for rooms at start-up, before anything touches WebRTC:

```dart
void main() {
  UTDAudioMode.prepare(UTDAudioProfile.media); // the engine is the rooms'; calls still get MODE_IN_COMMUNICATION
  runApp(const MyApp());
}
```

## SDK or UIKit?

Same engine, same credentials; the difference is who draws the room. This package has **no widgets**: you get sessions,
reactive state and actions, and build the interface. `utd_audio_room_kit` is the UIKit on top: a finished room screen
(`UTDAudioRoom`) you restyle with config, theme, strings and builders. Choose the SDK when you have your own design system;
choose the kit when you want a working room fast. The kit runs on this SDK's logic (recovery, token renewal, quality
reports, seat actions and `UTDRoomOps`), so behavior is the same and nothing in the SDK imports the kit. Do not run an SDK
session and the kit on the same identity in the same room: each keeps its own connection.

### `UTDRoomOps` (host and participant actions over HTTP)

The speaker flow (request, cancel, approve, reject, invite with an expiry, accept, decline), bans (`ban`, `unban`,
`listBans`), roles (`changeRole`, `listByRole`) and the chat lock (`setCommentsLocked`, with a rate guard: at most one call
a second, one integration-error report when a loop is detected). It sits on `UTDRoomHttp` (one `send` method), and
`UTDClientRoomHttp` is the SDK's implementation, so a host with its own HTTP stack can plug in. Errors pass through
unchanged.

## Architecture

- `UTDStreamClient` — entry point; holds the app id and your `tokenProvider`, produces sessions + the signal client.
- `UTDApi` / `UTDApiClient` — engine REST (privileged ops use the server-minted `Authorization: Bearer`). The SDK mints nothing
  and no key ships in the app.
- `UTDRoom` — headless media-session wrapper: lifecycle, reconnection, the decoded data plane,
  publish gating, audio routing.
- `UTDDataRouter` — decodes the engine's data-channel messages into typed state.
- `UTDSignalClient` — the realtime WebSocket plane (presence / calls / chat).
- `session/*` — one control surface per product type; `UTDModeration` for host ops.

## License

MIT — see [LICENSE](LICENSE).
