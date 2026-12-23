# Upgrading from SDK 0.6.0 to 0.7.0 / 0.7.1 (live streams, phase 3)

0.7.0 adds to the live stream: video options, the camera and its processor, a video sample in the quality report, PK battles, kill switches read from every room answer, and a token request that is asked again when it fails. **Nothing was removed from the public API**: every class, method and parameter of 0.6.0 is still there with the same signature. Two things can change what an existing app sees (sections 1 and 2); everything else is opt-in or invisible.

| You want... | Read |
|---|---|
| to upgrade and change nothing else | 1 and 2 (5 minutes) |
| video quality tiers, camera flip, beauty filters | 3 |
| PK battles | 4 |
| to know what the report and the kill switches do on their own | 5 |

## 1. The dependency: `utd_media_client` is pinned to `>=2.12.0 <2.13.0`

```yaml
dependencies:
  utd_stream_sdk: ^0.7.0
  # utd_media_client comes with the SDK. If you pin it yourself, use the same range:
  # utd_media_client: ">=2.12.0 <2.13.0"
```

0.6.0 asked for `^2.12.0`; 0.7.0 asks for `>=2.12.0 <2.13.0`. The PK publish leans on an internal member of the media client, and a newer minor could remove it and break the compile of your app, so the SDK stays on the 2.12 line until each new minor has been reviewed.

* An app that pins `utd_media_client` to `^2.12.0` resolves to 2.12.x as before (2.12.1 is the latest). Nothing to do.
* An app that asks for `utd_media_client` 2.13 or newer **cannot resolve** with 0.7.0. `flutter pub get` tells you which constraint conflicts. Lower your constraint to the range above, or stay on SDK 0.6.0 until a 0.7.x release lifts the pin.
* Tested with `utd_media_client` 2.12.0 and 2.12.1.

## 2. The token request of a live stream is asked again (`joinLiveStream`)

Before 0.7.0, `client.joinLiveStream(...)` asked your `tokenProvider` once, and a failure (a timeout, a 5xx from your server, a dropped connection) was the user's failure. Now:

| The ask... | The SDK... |
|---|---|
| fails (first ask) | asks again after **400 ms** |
| fails (second ask) | asks again after **1200 ms** more |
| fails (third ask) | stops and throws the error **your provider threw** on that last ask, unchanged |
| is a final answer | asks **once** and throws at once: waiting cannot change it |

So your provider is asked **at most 3 times** for one join. The delays are `UTDStreamClient.tokenRetryDelays` (`[400 ms, 1200 ms]`), read-only: you cannot change them.

A final answer is: a ban (`UTDBannedException`), any other 403 (a suspended project among them), a 404 (the room does not exist or is closed), a 422 (validation) and a `StateError` thrown by your provider (it has no way to mint a token). A 429 and a 5xx are not final. A 401 and a 2xx answer with an empty token are not final either: they are asked again like the rest. After `client.dispose()` no retry is asked.

**What you do: remove your own retry around `joinLiveStream`.** The retries are the kit's; the app does not add its own. A retry of yours multiplies the asks that reach your server (3 x 3 = 9 mints for one failing join). Your provider should answer once per call, quickly, and throw when it cannot mint:

```dart
final client = UTDStreamClient(
  appId: 'my-app-id',
  tokenProvider: (request) async {
    final res = await http.post(
      Uri.parse('https://api.example.com/utd/token'),
      headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $myAppSession'},
      body: jsonEncode(request.toJson()),
    );
    if (res.statusCode != 200) {
      // Throw on any failure; do NOT loop here. The SDK decides what is asked again.
      throw UTDStreamException(res.body, statusCode: res.statusCode);  // the status lets the SDK tell a final 403/404/422 from a 5xx
    }
    return UTDTokenResponse.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  },
);

// One call. No try/retry loop around it.
final live = await client.joinLiveStream(identity: userId, roomName: 'show', asHost: true);
```

A join that used to fail at once and now fails after up to 1.6 s (400 + 1200 ms, plus the time of each ask) is the same failure, later: show your loading state for a little longer. The redials and renewals of a session already followed their own schedule (`UTDReconnectSchedule`) and are unchanged. The audio path (`joinAudioRoom`) is unchanged. Details: [live-token.md](live-token.md).

## 3. Video options, the camera and the processor (opt-in)

`UTDVideoOptions` describes how a live stream captures and publishes video. Without it nothing changes.

```dart
final room = UTDRoom(
  videoOptions: UTDVideoOptions(quality: UTDStreamVideoQuality.sd),
);
```

The tiers are `low` (360p, 500 kbps, 20 fps), `sd` (540p, 900 kbps, 20 fps), `hd` (720p, 1.4 Mbps, 24 fps), `fullHd` (1080p, 2.5 Mbps, 24 fps) and `auto` (the default: `low` on a weak device, `sd` on the others). The numbers are the ones of the live kit 4.0.3. Codec H.264 with VP8 as the backup, adaptive stream and dynacast on, simulcast layers under the tier. All the options and their rules: [live-video-options.md](live-video-options.md).

**Where the options go.** Since **0.7.1** the options go to the join, and the session builds its room with them (`joinLiveStreamWithToken` and the constructor of `UTDLiveStreamSession` take the same parameter):

```dart
final live = await client.joinLiveStream(
  identity: userId,
  roomName: 'show',
  asHost: true,
  videoOptions: UTDVideoOptions(quality: UTDStreamVideoQuality.sd),
);
```

In 0.7.0 `joinLiveStream` and `UTDLiveStreamSession` did not take `videoOptions`: only an app that built its own `UTDRoom` could use them. **Upgrade straight to 0.7.1 if you want video options in a live session.** Without the parameter the room is what 0.7.0 built.

The camera, on the room of a session:

```dart
final live = await client.joinLiveStream(identity: userId, roomName: 'show', asHost: true);
await live.goLive();                    // camera and microphone on
await live.switchCamera();              // front / back
await live.room.setCamera(false);       // camera off (the live stream stays)
await live.room.setCamera(true);        // and on again
```

What 0.7.0 does for you on the camera: with a `processorFactory` (beauty, filters) the room puts the processor back after a flip, a camera turned on again and a redial; and with `videoOptions` the remote video is switched off while the app is in the background and on again when it returns (`pauseVideoInBackground`, `inPictureInPicture`). Without `videoOptions` and a factory nothing is attached or paused.

`videoEffectsEntitled` is a behaviour, not a protection: a client can write its own metadata. Do not rely on it to keep a paid feature away from a user.

Names to know: `UTDStreamVideoQuality` and `UTDStreamDeviceClass` (not `UTDVideoQuality` and `UTDDeviceClass`), so an app that imports the live kit and the SDK gets no `ambiguous_import`. `UTDStreamDeviceClass.override = UTDStreamDeviceClass.weak;` tells `auto` which class the device is when you know better than a core count.

## 4. PK battles (opt-in): `package:utd_stream_sdk/pk.dart`

A PK battle is a timed head-to-head between the hosts of two live rooms. The engine owns the lifecycle and the score; the SDK invites, answers, ends and publishes the host in the opponent's room. **The SDK has no score call: points come from your server** to the engine with your Server Secret (see "Send an `Idempotency-Key`" in the integration guide).

PK has its own entry point, not `utd_stream_sdk.dart`, because the live kit 4.x exports classes with the same names (`UTDPkBattle`, ...). If you import both, use `show` or `hide` on one of them.

```dart
import 'package:utd_stream_sdk/utd_stream_sdk.dart';
import 'package:utd_stream_sdk/pk.dart';

final live = await client.joinLiveStream(identity: userId, roomName: 'show', asHost: true);
final pk = live.battles;               // UTDPkController, created on first use

// Render what the engine says (ValueListenables):
pk.battle.addListener(() => print('battle: ${pk.battle.value?.status}'));
pk.incomingInvite.addListener(() => print('invited by: ${pk.incomingInvite.value?.hostAName}'));
pk.matchState.addListener(() => print('match: ${pk.matchState.value}')); // idle, matching, matched

// Host actions (host sessions only):
await pk.invite('other-room', durationSeconds: 300);   // returns the battle (status inviting), or null
await pk.acceptInvite();                                // after incomingInvite is set
await pk.rejectInvite();
await pk.cancelInvite();
await pk.requestRandomMatch(durationSeconds: 300);      // battle at once, or null while queued
await pk.cancelRandomMatch();
await pk.endBattle();
```

Rules to build around:

* `invite`, `requestRandomMatch` and `cancelRandomMatch` are **host-only**. On a viewer session they send nothing and return null; gate your PK buttons on `live.isHost`.
* While a battle is active the host's camera and microphone are published into the opponent's room too (publish only, so the host does not hear the opponent twice). The copy of the camera goes one tier lower than the home tier, because the host's uplink doubles. Stopping closes the second room, once: at the end of the battle, when the room is left, on dispose.
* A battle already running when the room is joined is read from the engine, so a viewer renders it and a host who comes back mid-battle resumes.
* `invite`, `acceptInvite` and the other REST calls throw on a REST error (403, 404, 409, 422): catch them and show the reason.

**Not measured on a device yet:** the publish in the opponent's room (`lib/src/pk/pk_media_backend.dart`) was written against `utd_media_client` 2.12.0 and never run on a phone: four measurements are listed in [live-pk.md](live-pk.md). Test PK on two real devices before you ship it to your users.

## 5. Invisible changes

* **Video in the quality report.** The quality reporter (every 15 s, already on in 0.6.0) adds a `video` object when the session has video: `direction` (`send` for a publisher, `receive` for a viewer), bitrate, fps, packet loss, size, `quality_limit`, frozen frames. A report without video is unchanged. Nothing to do; if you override `UTDQualityApi.report`, it keeps compiling (the video travels in `extraTop`). See [live-video-quality-sample.md](live-video-quality-sample.md).
* **Kill switches from every room answer.** The engine's `audio_profile.disabled_trials` is now read from every room answer of a live stream, a redial's included (before, only an answer that came before the audio library was built counted). A switch the server turns on reaches the next start of the app. An answer with no `audio_profile` at all never clears what was kept. Nothing to do.

## Checklist

1. `flutter pub upgrade utd_stream_sdk`; if it fails on `utd_media_client`, see section 1.
2. Delete any retry of your own around `joinLiveStream` (section 2).
3. Optional: video options (section 3), PK (section 4).
4. Run your app. The first run after the upgrade: join a live stream, kill the network for 10 seconds, and check that it comes back.
