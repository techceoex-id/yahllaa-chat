# UTD Spaces

UTD Spaces is the part of the SDK for **shared worlds**: many people in one place, each one moving, seen by the others, and talking to the ones near them. It is a client of the
UTD Stream city engine, and it is moved here from the kit `utd_city_kit` (release candidate 3) unchanged: **the names are the same, so what you read in the engine
documentation (`city/PROTOCOL.md`, `city/API.md`) is what you type.** The engine, its API and its webhooks call a space a `city`; so do the types (`UTDCityClient`, `CityMap`,
`CityWorld`, `CityVoice`...). `UTDSpacesClient` is the same class as `UTDCityClient`, under the name this product has.

```dart
import 'package:utd_stream_sdk/spaces.dart';          // the wire protocol, the client, the world, the map, the voice rules
import 'package:utd_stream_sdk/spaces_voice.dart';    // the media side of the voice (only if you use the voice)
```

Moving from the kit `utd_city_kit` to the SDK is changing the import (and `utd_city_kit_voice` to `spaces_voice.dart`); nothing else changes. The Flame components are a separate package,
`utd_spaces_flame` (in `spaces_flame/` of this repository), so that the SDK does not make `flame` a dependency of everybody.

Protocol and client:

vectors), a client that joins through YOUR server, and the entities around the user, interpolated.

```dart
final client = UTDCityClient(
  cityId: 'town',
  // The kit holds no key. Your server calls POST /api/v1/city/join of the engine and hands the answer back.
  tokenProvider: (req) async => CityJoin.fromJson(await myServer.post('/city/join', req.toJson())),
  isActive: () => voiceActivity.speaking, // the local VAD: somebody standing still, talking, is not AFK
);
await client.start();                      // returns when the first connection is live
client.moveTo(x, y, dir: 90, anim: 1);     // metres; INPUT goes out at 10 Hz
client.markActive();                       // on a touch: `active` for the next second
client.entities.listen((e) { ... });       // every spawn and change (authoritative)
final drawn = client.world.sample();       // every entity interpolated 120 ms behind: call it each frame
client.events.listen((e) { ... });         // CityConnected, CityCorrected, CityKicked, CityReconnecting, CityEnded
```

* **Tokens:** a NEW token from your `tokenProvider` for every connection and every reconnect (45 s validity; the old one is spent).
  Throw `CityJoinException(statusCode, code: ...)` to say what the engine answered: 403 (`city_disabled`, `banned`) ends the client; 429
  `rate_limited` waits a minute; 503 and anything else backs off from 2 s up to a minute.
* **Reconnect:** a dropped connection reconnects after 1 s, 2 s, 4 s ... up to 30 s, claiming the last position in HELLO (the shard keeps the
  saved position and budget for 10 minutes). The world is emptied by the new WELCOME.
* **KICK, what the client does** (`kickAction`): 10 afk: ends, reconnect only when the user acts (`resume()`), never on a timer.
  11 unsupported protocol: ends, tell the user to update. 9 replaced: ends. 13 suspended (`CityEndReason.serviceSuspended`): the project is suspended and every session was ended at once; ends, show "the service is suspended" and do not reconnect (a new `city/join` is refused with `403 project_suspended` until the project is active). The cause is never in the message. A kit older than 0.11.0 counts 13 as an unknown reason, retries once and ends when the engine refuses the join. 1, 3, 4, 6: ends (a bug or a cheat, no retry loop).
  2 rate: waits a minute. 7 cooldown: 30 s, doubling, up to 10 minutes. 5, 8 and unknown reasons (counted as 5): back-off 2 s, 4 s ... up to a minute.
* **CORRECT:** the client moves itself to the position the shard says and announces `CityCorrected`.
* Unknown shard messages are ignored; a message that does not parse is dropped and counted (`droppedMessages`).
* `dir`, `anim`, `flags` are the shard's raw values; the app decides what they mean, and they are not blended.

Run the tests: `dart test` (golden vectors both ways, fuzz, the client against a fake shard with a fake clock, the interpolation).

## The map (`city.map.v1`)
`CityMap.parse(json)` / `CityMap.fromJson(map)` reads the map file the app's server stores with `PUT /api/v1/city/{id}/map` (DESIGN.md of the engine): `bounds`, `spawn`,
`limits`, `modes`, `zones` (buildings with `bounds`, `entrances` {pos, radius, spawn_inside, spawn_outside}, `access` {mode public|callback|deny, capacity,
callback_ttl_s}, `audio_room`), `portals`, `blocked` and `anim_ids`. A shape is an AABB `{"min":[x,y],"max":[x,y]}` or a polygon `{"polygon":[[x,y],...]}`; anything else, or a
missing field, is a `CityMapException` that names the field (`zones[0].entrances[1].radius`), never a guess. Questions for the client: `inBounds`, `isBlocked`, `isWalkable`,
`buildingAt`, `entranceNear`, `slide` (the client's own prediction: it stops at a wall and slides along it; the shard decides). `CityMapComponent` (Flame, in `utd_spaces_flame`) draws it.
The loader follows `city/map.v1.schema.json` of the engine: the same fields (a field it does not list is refused),
the same limits (2 MB, 1000 zones, 5000 blocked shapes, 16 entrances, polygons of 3 to 64 points, ids of 1 to 40 of `A-Z a-z 0-9 - _`, walking speed at most 1.5 m/s), the
same meaning (the spawn is a single point outside every building and blocked shape; a door is on the street within 5 m of its building, `spawn_inside` is inside, `spawn_outside` is
outside; buildings do not overlap); `version` is read when it is there and not asked for (the engine assigns it). The border of a box or a polygon BELONGS to it. A 3D map (`dims: 3`) is read
with `[x, y, z]` points and the kit keeps x and y (the kit is 2D). The shard enforces the walls and the zones on the swept step (engine `5aeb9e9`), and the client's `slide` is the same prediction on the client: it checks the whole path of a step (a thin wall is not stepped over) and lets a user who stands inside a blocked shape walk out of it. `anim_ids` lists only the customer's own animations, 4 to 255 (0 to 3 are the shard's own; running, 2, needs `limits.run_mps`). 

## Buildings
`client.enterBuilding('clinic-1')` / `client.exitBuilding()` send ENTER_BUILDING / EXIT_BUILDING (a `req` from 1 to 65535, wrapping past 0) and wait up to 5 s for the shard's EVENT
with the same `req`. The answer is a `CityEntered` (the user is already at the position the shard gave: no CORRECT follows, the prediction restarts there), a `CityExited`, or a
`CityBuildingRefused` with the kind (`closed` with its reason, `full` with the capacity, `tileFull`, `busy` with the retry time, `notInBuilding`, `timeout`, `lost`, `notPlaying`). Where the
user is comes from the shard only (`ZONE` after every WELCOME, `ENTER_OK`, `EXIT_OK`): `client.zone` (null: the street) and the `CityZoneChanged` event. An EVENT with a code the kit does not know
is ignored; one with a code it knows and a broken body (cut short, bytes left over, a title over 80 bytes, a role over 32, a building id that is not 1 to 40 of `A-Z a-z 0-9 - _`) is dropped and counted.
**The voice of a building** is one room, `~c~{city}~b~{building}`, flagged `open` (everybody in it hears everybody). `CityVoice` honours it only when the plan is that room ALONE with no `subscribe` and no
`allow_from` (the decoder refuses any other plan with `open` as a whole), AND the city has said the user is in that building (`setZone`, fed by `CityZoneChanged`): otherwise it is held, nothing connects and
a published microphone is closed. It connects with auto-subscribe ON (the one exception to the rule above), opens the track to everybody BEFORE publishing, and leaving the building closes the room and the
microphone at once. A guest over the speakers' limit gets `publish` off in the plan: he hears, and the kit never opens his microphone.

## Avatars: `profile_ref`
The player's avatar is a number of YOUR app: `profile_ref` is an **index into a small avatar catalogue of yours** (1 is your first avatar, 2 the second, and so on; **0 to 65535 at `city/join`**, 0 = none: draw the default). It is **not a user id** and it means nothing to the city, which only carries it: every player around sees it.
* Your server (or the app's `tokenProvider`) passes it to `city/join`: `UTDCityClient(profileRef: ...)` puts it into every `CityJoinRequest.profileRef` (sent as `profile_ref` only when it is not 0).
* Everybody else's is `CityEntity.profileRef` (0 when the player has none). On the wire it is a `u32` at the end of SPAWN, and the kit accepts **any u32** there; the join limit is 0 to 65535.
* The kit always asks for it (HELLO `caps` bit3). A SPAWN has two valid lengths and no other: the old one (an old shard that ignores bit3, byte for byte) and the one with the 4 bytes at the end. So the kit works against an old shard: `profileRef` is 0.
* **Add a `default` case to every `switch` over `CityEvent`** (it is sealed, and new events come: `CityVoiceUnavailableNotice` is one), so a new event never breaks the build of the app.
* **Do not make it unique per user and never use it for a permission.** A number that is fixed for one user ties that user's sessions together for anybody who watches, and everyone around the player can read it, so anything that depends on it (who may enter, speak, or see) is wrong. Use a catalogue index shared by many users.
* `CitySpriteAvatar` (in `utd_spaces_flame`) picks the sheet of `sprites.json` with `profile_ref % (number of sheets)`, in the order of the file (0 is the first, `default`); a sheet that is not loaded is replaced by the first loaded one (the example ships three: its `sprites.json` lists those three, the fetch script replaces it with the whole catalogue). Run the example with `--dart-define=PROFILE_REF=7` to wear another sheet.

## Voice (VOICE_PLAN)
The client decodes VOICE_PLAN and gives you `client.voicePlans` (only plans whose epoch is higher than the last one of THIS connection: the epoch
starts again at 1 on every connection). `CityVoice` holds every rule over a `CityVoiceDriver` (the media side: connect with auto-subscribe off,
subscriptions, volume, track permissions, publish), so an adapter over `utd_media_client` cannot get an order wrong:

* a plan without a `url` or without a token for the primary room is not acted on, and the microphone is never opened for it;
* the first room is primary (connect, listen, publish); the others are LISTEN-ONLY (never published there);
* every room is joined with auto-subscribe off and takes exactly the public ids of its plan;
* **`allow_from` is applied BEFORE the microphone is published and again on every plan; `[]` means NOBODY may listen** (the empty list is set, never skipped);
  if it cannot be set, nothing is published (and the track is unpublished if it was);
* the volume of each speaker follows the distance: 1 up to 2 m, linearly to 0 at 20 m (`cityVoiceVolume`); an unseen speaker is silent;
* when the city session ends, every voice room is left.

```dart
final client = UTDCityClient(..., voice: true);
final voice = CityVoice(MyMediaDriver())..attach(client);   // MyMediaDriver: your adapter over the media client
await voice.setMicrophone(true);                              // wants to talk: it publishes only once allow_from is in place
```
* while the city connection is being re-established (`CityReconnecting`) the microphone is CLOSED until the first plan with a token of the new connection;
* if a voice room drops (`CityVoiceRoom.closed`) the room and the microphone state are forgotten and the room is joined again with the latest plan
  (`CityVoice.events`: `CityVoiceRoomLost`, `CityVoiceClosedForSafety`, `CityVoicePlanFailed`); a microphone that cannot be unpublished makes the room be LEFT;
* a plan that is not actionable (no token, or the first room is not primary) while the microphone is published closes it.

**Writing an adapter:** implement `CityVoiceDriver` / `CityVoiceRoom` and run `checkCityVoiceDriver(driver, probe)` from your test (the probe tells it what the media
calls received): it fails when the connection is made with auto-subscribe on, when an empty `allow_from` allows all participants, or when `closed` does not fire.

The integration test `test/spaces/integration/city_voice_test.dart` (it needs a rig: the engine, the voice-controller, a media server and the shard, the same stack the engine documents in `city/LOCAL-STACK.md`; skipped, never passed, without `CITY_RIG`) runs it against the real engine, voice-controller, media
server and Go shard: two users together hear each other and may listen to each other, a third user 45 m away hears nobody of them, nobody of them
hears him and his `allow_from` is empty. The media side of that test is a recording fake (the kit is plain Dart): **the tests cover the plans, the order of the
calls and the permission rules, not the audio**; the audio itself was measured on a device with the media adapter (see the measurement below).

## Which addresses the kit opens (`CityUrlPolicy`)
Two messages of the shard carry an address the kit connects to, with a token: `TRAVEL_OK` (`ws_url`, the shard of the city you travel to) and `VOICE_PLAN` (`url`, the media server). The kit opens such an address only when
* the scheme is encrypted: `wss` (and `https` for the media server). `ws` and `http` are refused;
* it has a host and no user name or password;
* the host is the owner's: exactly the host of the address your own server gave at the join (`CityJoin.wsUrl`), or a host under it (`s2.city.example.com` is under `city.example.com`), or one of `CityUrlPolicy.allowedHosts` (default `*.udt-stream.com`; `*.x` means at least one label before `x`, never `x` itself and never `evilx`). The parent domain of the join host is NOT the owner's (a join on `x.a.run.app` does not open `*.a.run.app`, one on `mycity.co.uk` does not open `*.co.uk`); a sibling shard (`shard2.city.example.com` when you joined on `shard1.city.example.com`) is not under it either: put the domain of your shards in `allowedHosts` (or join on the common host).

Anything else is not opened: a travel is answered with `CityMoveRefused(CityBuildingRefusal.untrustedAddress)` and the event `CityUntrustedAddress(what, url, reason)` (`what` is `travel`); a voice plan emits `CityVoicePlanFailed` and `CityVoiceUnavailable`, the microphone is closed and nothing connects.
If you run your shards or your media server under your own domain that is not the one of your join address, give your hosts to BOTH the client and the voice:

```dart
const policy = CityUrlPolicy(allowedHosts: ['*.city.example.com', '*.media.example.com']);
final client = UTDCityClient(..., urlPolicy: policy);
final voice = CityVoice(MyMediaDriver(), urlPolicy: policy)..attach(client);
```
**A refused `TRAVEL_OK` is a lost session.** The engine has already ended the old session when it sent `TRAVEL_OK`, so when the kit refuses its address there is no session to go back to: the move ends with `CityMoveRefused(untrustedAddress)`, the kit starts again from the beginning after a second by asking your `tokenProvider` for a new `city/join` (a new `CityJoin`: a new token and a new `wsUrl`). Your join endpoint must therefore be callable again at any time; do not retry the travel on the old connection.
For development only, `CityUrlPolicy(allowInsecureLoopback: true)` also accepts `ws`/`http` for `localhost`, `127.0.0.1`, `[::1]` and `10.0.2.2`. Never set it in a release build.

Tokens in logs: a voice plan, a room, a `HELLO`, a `TRAVEL_OK`, a `CityJoin` and the voice events print the token as `<hidden>` in `toString`. Do not log the voice events with anything that reads their fields (`plan.rooms[i].token`).

## People seen through a window (0.8.0)
A room of your city map can have windows (`rooms[].windows`, the engine's `city/API.md`). While a window is open, the street people inside its cone are shown to the players in that room. This is **opt-in**: build the client with `windows: true` (it says HELLO `caps` bit6, `WireCaps.windows`, 64). Without it the shard never shows your app such a person and nothing in your app changes.

```dart
final client = UTDCityClient(tokenProvider: provider, cityId: 'town', voice: true, windows: true);
// where you draw each entity of client.world.sample():
if (entity.isViaWindow) {
  // this person stands in the STREET (street coordinates, not inside the room), seen through an open window of the room the user is in:
  // draw them OUTSIDE the room, on the street side of the window (the window's place and direction are in the room's map: `rooms[].windows[].at` and `dir`).
}
```

* `CityEntity.isViaWindow` is bit 1 of `flags` (`EntityFlags.viaWindow`, 2). It has the same `id`, `gen` and `publicId` the street sees. When the person leaves the cone, the window closes, or the person goes into a building, the shard sends a DESPAWN, and a new SPAWN if they come back.
* The window is **one way and silent**: the people in the street never see into the room and are not in the room's voice. Nothing about the voice changes; the kit does nothing for it.
* A client built without `windows: true` is never sent such a person, so an app that does not know the flag cannot draw a person of the street inside a room by mistake. Turn it on only when your drawing code reads `isViaWindow`.
* **Opening and closing a window is not in this package.** It is a call from YOUR server to the engine with the project secret (`PUT /api/v1/city/{city_id}/buildings/{building}/rooms/{room}/windows/{window}`, see the engine's `city/API.md`); the secret never goes into the app, so the kit has no call for it. Your server also decides who may open the windows of a unit (the engine stores no owners). A change of a window reaches the players in the room within about 2 seconds.

## Flame
`spaces_flame/` is the package `utd_spaces_flame` (not published): `CityWorldComponent(client)` puts the entities around the user in a Flame game, one
`CityEntityComponent` per player (replaceable with `builder:`), moved every frame to the kit's interpolated position, replaced when the id changes
owner and removed when it leaves; `walk(direction, dt)` moves the user from a joystick. Tests: `cd spaces_flame && flutter test`.

> **Measured:** Measured on a joined room of a real media server (1.13), on one Android emulator, run `night-011240` of 2026-11-25: with `allow_from` `[X,Y]` both hostile listeners heard speech (the reference); then in 100 cycles of unpublish and a NEW publish with `[]`, **zero speech packets** reached either listener (the media server's Opus silence frames, sent when it cuts a subscription, are counted apart: 740); with `[X]` only X heard; withdrawing it silenced X; and in 3 real restarts of the media connection (the network of the emulator cut for 30 s) **zero speech packets** reached the listeners from the cut to the end, the microphone was closed by the city and came back with the permission first. The limits of that measurement: one emulator and one media server on the same machine, UDP and TCP paths as the emulator uses them, a silent or synthetic microphone source; not a phone, not a mobile network, not a server farm. Repeat that measurement before a release that touches the voice.

## Voice adapter (Flutter)
`package:utd_stream_sdk/spaces_voice.dart`: `MediaClientVoiceDriver` is the `CityVoiceDriver` over `utd_media_client` 2.12.0: it connects every room
with auto-subscribe OFF, subscribes only the plan's speakers, sets `setTrackSubscriptionPermissions(allParticipantsAllowed: false, ...)` (an empty list is nobody,
never "all"), publishes with `setMicrophoneEnabled`, and sets the volume with `Helper.setVolume`. `CityVoice` decides WHEN; the adapter only does the media call.
Tracks that appear in the room AFTER `setSubscriptions` are subscribed by the engine's voice-controller (the adapter only walks the publications there are at the
call). A permission that cannot be set (the media room is not joined) is an ERROR, never a silent no-op, so nothing is published; `CityEnded` (not a lost room) is what
stops the voice. Tested on a fake room AND on the real `utd_media_client` objects that need no server (the options `connect` hands the media client, the errors, the
disconnect event; `flutter test test/spaces/voice`); it ran on one emulator against a real media server.

**What the adapter does on its own, and what the app must NOT do.**
* Closing the microphone UNPUBLISHES the track (it does not mute it), so opening it again is a NEW track: the server handles the new track after the permission that was
  sent before it. A muted track that is un-muted starts to send at once and was measured to let a packet through before the permission was in place.
* **The app must never call `setMicrophoneEnabled` (or `setMicrophone`, mute or unmute) on the media room itself.** Always go through `CityVoice.setMicrophone`: a direct un-mute
  brings the problem back. The room is the kit's, not the app's.
* A permission or a microphone is refused with an error when the media connection is not up (the media client would drop the request silently); nothing is published then.
* A FULL restart of the media connection (`RoomReconnectingEvent`): the server sees a new participant with no permission (open to everybody), so the adapter removes the microphone
  track at once and `CityVoice` applies its last plan again when the connection is back: the permission first, then a new publish. A plain resume keeps the permission and is left alone.
* Inside a building only the building's own open room is used: a street plan that arrives there is refused with a `CityVoicePlanFailed` event (the app can say "voice is not
  available here"). A building whose plan has no room means no voice until the user leaves it.
* **Blocks between users.** When a player has somebody blocked in the same building room, the shard sends him the plan of that room WITHOUT `open`: the same one room (primary, with a
  token), `subscribe` and `allow_from` listing the people he may hear and be heard by. The kit says it knows this plan in HELLO (`caps` bit5, `WireCaps.blockedPlans`, sent when `voice: true`);
  without it the shard sends the closed plan and `EVENT 9` instead. The plan is acted on only in the building and room the city said the user is in (like an open one), with auto-subscribe
  off. When the plan for the SAME room changes between open and a list, in either direction, the kit leaves the room and joins it again with the right auto-subscribe, then sets the permission
  of the microphone, then publishes (updating the subscriptions of a connected room is not enough). Nothing for your app to do.
* The seam `LocalMicPort` (the local participant: connection, microphone publications, remove, enable, send permissions) is what the adapter's rules are tested on.
