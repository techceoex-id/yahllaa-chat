# Live video options (`UTDVideoOptions`)

Opt-in. A `UTDRoom` made without `videoOptions` keeps the media options it always had, and so does a live session joined without them: nothing changes for an app that does not use this.

```dart
final room = UTDRoom(videoOptions: UTDVideoOptions(quality: UTDStreamVideoQuality.sd));
```

In a live stream you do not build the `UTDRoom` yourself: give the options to the join (since 0.7.1; in 0.7.0 only an app that built its own `UTDRoom` could use them), and the session builds its room with them:

```dart
final live = await client.joinLiveStream(identity: 'u1', roomName: 'show', asHost: true, videoOptions: UTDVideoOptions(quality: UTDStreamVideoQuality.sd));
// the same parameter on joinLiveStreamWithToken(...) and on UTDLiveStreamSession(...)
```

`UTDVideoOptions` describes how a live stream captures and publishes video, with the numbers of the live kit 4.0.3:

| `UTDStreamVideoQuality` | size | bitrate | fps |
|---|---|---|---|
| `low` | 640x360 | 500 kbps | 20 |
| `sd` | 960x540 | 900 kbps | 20 |
| `hd` | 1280x720 | 1.4 Mbps | 24 |
| `fullHd` | 1920x1080 | 2.5 Mbps | 24 |
| `auto` (default) | `low` on a weak device (4 cores or fewer), `sd` on the others | | |

* Simulcast layers are published under the tier (180p at 120 kbps; and 360p at 400 kbps, except for `low`, which is 360p already), so the server can give a small tile a small picture.
* Codec: H.264 (hardware), with VP8 as the backup codec (`codec`, `backupCodec`).
* `adaptiveStream` and `dynacast` are on (`adaptiveStream`, `dynacast`). A tile that is not laid out stops receiving video: keep every rendered tile (also in a minimised window) laid out.
* The capture rate is capped to the tier's, and the camera is the front one (`cameraPosition`).
* `processorFactory` (beauty, filters) is called with `videoEffectsEntitled` when the options are built; a processor made without the entitlement must pass the picture through.
* `UTDStreamDeviceClass.override` lets an app that knows the device better than a core count say which class it is.
* `lower` is the tier one step down (`fullHd`, `hd`, `sd`, `low`; `low` is the floor), for shedding load.
* `roomOptions()` gives the media client `RoomOptions` these options describe; pass it to `UTDRoom(roomOptions: ...)` yourself if you build the options by hand.

`roomOptions` and `videoOptions` together: give one. In debug it is an assert; in release `roomOptions` wins and `videoOptions` is ignored.

The names are `UTDStreamVideoQuality` and `UTDStreamDeviceClass` (not `UTDVideoQuality` and `UTDDeviceClass`): the live kit exports those, and an app that imports the kit and the SDK must not get an `ambiguous_import`.

## The camera and the processor

* `room.setCamera(true)`, `room.switchCamera()` (and the same on a session) use the options of the room.
* **The video processor (beauty, filters) is put back.** `utd_media_client` drops it when a camera track restarts: a flip, a camera turned on again, a redial that publishes again. With a `processorFactory` the room attaches a processor again (`ensureVideoProcessorAttached()`), asked with the entitlement of the token (`room.videoEffectsEntitled`); a factory that returns its session's own instance gives the track back the current state of the effects. Nothing is attached without a factory, without a camera track, or after `dispose`.
* **The background.** `pauseVideoInBackground` (default true, with `videoOptions`): when the app is `paused` the remote video is switched off (never the audio), and when it is `resumed` it is switched on; a track subscribed while the app is in the background starts switched off. `inPictureInPicture` tells the room the app is in picture-in-picture: the video is not paused then.
* **The entitlement is a behaviour, not a protection.** `videoEffectsEntitled` is read from the local participant's metadata (`videoEffects`): it chooses whether the processor is built in its entitled mode. When the claim is missing it is `true` (fail-open: a token of an older engine keeps the effects), and a client can write its own metadata. Do not rely on it to keep a paid feature away from a user; the check that counts is the one your processor makes itself.
* **A redial and the background.** When a redial makes the room again, the observer of the new room starts from the state the app is in at that moment: a `resumed` event that came during the redial is not lost.
