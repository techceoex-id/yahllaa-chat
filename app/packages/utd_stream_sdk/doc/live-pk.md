# PK battles in the SDK (`package:utd_stream_sdk/pk.dart`)

A PK battle is a timed head-to-head between the hosts of two live rooms. The engine owns the whole lifecycle (invite, accept, active, end) and the score; a client invites, answers, ends and renders what the engine broadcasts.

Stage 1 (this file): the REST calls (`UTDPkApi`) and the model (`UTDPkBattle`, `UTDPkCrossRoom`, `UTDPkContributor`, `UTDPkStatus`, `UTDPkWinner`).

* `UTDPkApi(client)`: `invite`, `accept`, `reject`, `cancel`, `end`, `crossRoomToken`, `roomState`, `get`, `requestMatch`, `cancelMatch`. Rooms are named by their room name.
* There is **no `score` call**: points come from your server to the engine (`X-App-Secret`), never from a client. A client that could post points could rig the battle.
* Names are never identities: a host without a name has `hostAName == ''`, never his id. Avatars come with the battle (`hostAAvatar`).
* Only `pk.dart` exports these names, not `utd_stream_sdk.dart`: the live kit 4.x exports the same names, and an app that imports both must not get an `ambiguous_import`.

## Stage 2: the control layer (`session.battles`)

`UTDLiveStreamSession.battles` is a `UTDPkController` (created on first use, started once the room is connected, read again after a drop): `invite`, `acceptInvite`, `rejectInvite`, `cancelInvite`, `endBattle`, `requestRandomMatch`, `cancelRandomMatch`, and the state a screen binds to: `battle`, `incomingInvite`, `matchState`.

* **Host-only actions are refused locally.** `invite`, `requestRandomMatch` and `cancelRandomMatch` are host-only on the engine (403 for anyone else). On a viewer session they send nothing, return null, and report it with `utdIntegrationError`, which is visible in a release build too. Gate your PK controls on `isHost`.
* If you build a `UTDPkController` yourself, give it `session.room.dataStream` as `data`: that is the stream the room has already filtered. A stream with what participants published would let one of them start or end a battle. `session.battles` does this for you.
* A failure of `endBattle`, `cancelInvite`, `rejectInvite` or `cancelRandomMatch` is reported with `utdIntegrationError` (release-visible): the battle or the invitation may still stand.
* The `_pk_*` messages are reserved frames: only those the SERVER sent reach the controller. A participant cannot start or end a battle by publishing one.
* A terminal message for another battle neither overwrites the battle in play nor ends its publish; a message with no `battle` ends nothing.
* A battle already running when the room is joined is read from the engine, so an audience renders it and a host who comes back mid-battle can resume.
* The cross-room publish is a `UTDPkCrossPublisher` that the controller asks to start and stop. The real one comes in stage 3; until then a session has none, and the controller only mirrors the state.

## Stage 3: the publish in the opponent's room

While a battle is active, a HOST's camera and microphone are published into the OPPONENT's room as well, so both audiences see both hosts. `session.battles` does it for a host session (`UTDPkMediaPublisher` on `UTDPkMediaClientBackend`); a viewer session publishes nothing.

What it does, and what the tests (on a fake backend) hold:
* The second room is joined **publish-only** (`autoSubscribe: false`): the host already receives the opponent in his home room, and a second copy of the same voice arrives late and is heard as an echo.
* The camera is optional, the connection is not: a host whose camera is off still sends his voice. A track that is switched off is not wrapped (it is a dead handle); it is published when it comes back.
* One track that fails to publish costs neither the other nor the session, and the failure is reported with `utdIntegrationError` (release-visible).
* When a home track restarts (a camera turned on again, a flip) the copy follows to the new native handle; when the handle is the same nothing happens.
* The copy of the camera goes ONE tier lower than the home tier (`UTDVideoOptions.lower`): a battle doubles the uplink of the host.
* Stopping removes the copies and closes the second room, once. `session.battles` stops it at the end of the battle, when the room is left, and on dispose.

### Not tried on a device

`lib/src/pk/pk_media_backend.dart` is the thin join with the real media client, written against **utd_media_client 2.12.0** (`test/pk_media_member_test.dart` fails when that version changes, and does not compile if `markDetached` goes). It is an internal member of the media client. What the real client does with the native handles was never run by this SDK on a phone. To be measured on two devices, in the video measurement phase:

1. **One native handle in two rooms.** The copy shares the native track of the home camera and is marked detached. Measure: close the second room in the middle of a battle (end it) and check that the home camera keeps sending (the viewers of the home room still see the host), on Android and on iOS.
2. **The uplink.** The host sends the camera twice. Measure the bitrate leaving the phone during a battle at each home tier, and the temperature after 10 minutes; check that one tier lower for the copy is enough.
3. **A track that restarts.** Flip the camera, turn it off and on, mute and unmute the microphone during a battle, and check in the OPPONENT's room that the picture and the voice follow (not a frozen frame, not silence).
4. **Hearing the opponent twice.** With `autoSubscribe: false` the host must hear the opponent once. Measure with two phones in the same room and the speaker on: no delayed second copy.

The tests above run the rules; they do not hear audio or see pictures.
