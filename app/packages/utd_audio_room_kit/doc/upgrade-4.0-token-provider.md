# Upgrading to `utd_audio_room_kit` 4.0 (and `utd_live_room_kit` 4.0, SDK 0.5.0): the token comes from your server only

**The old way is closed: minting a token with the app key (`appKey`, `X-App-Key`, `controller.generateToken`, the app-key fallback) no longer exists in the kits or the SDK, and the engine refuses it. A project still on it stops joining rooms until it updates to 4.0.** There is no grace period.

If your app already passes a `tokenProvider` that calls your backend, the change for you is small (section 4). If it let the kit mint with the app key, follow all of this page.

## 1. What changed

| Before (3.x) | Now (4.0) |
|---|---|
| `UTDAudioRoom(appKey: ...)` | removed; `appId` stays (a public identifier) |
| `tokenProvider` optional, `Future<UTDTokenResponse?> Function()` | `tokenProvider` **required**, `Future<UTDTokenResponse> Function(UTDTokenRequest request)` |
| `controller.generateToken(...)` minted with the app key | removed; `controller.requestToken(...)` asks YOUR `tokenProvider` (it mints nothing) |
| `UTDRoomController()` | `UTDRoomController(tokenProvider: ...)` (**required**) |
| `controller.initApi(appId:, appKey:, tokenBaseUrl:)` | `controller.initApi(appId:)` |
| `UTDRoomController.warmUp(tokenBaseUrl:)`, `warmForRoomList(tokenBaseUrl:)` | no `tokenBaseUrl`: the kit warms only the RTC edge (the device never calls a token host) |
| `UTDAudioRoom(allowAppKeyFallback: true)` | removed |
| `UTDTokenApi` | removed; `utdTokenErrorFromResponse(status, body)` maps the engine's refusal for your provider |

A missing `tokenProvider` is a compile error: the widget and the controller refuse to be created without one.

## 2. What you build: one endpoint on your server

One endpoint, behind your own login, that forwards the kit's request to the engine with your **Server Secret** and answers with the engine's JSON.

The kit sends you `request.toJson()`:

```json
{ "kind": "room", "rejoin": false, "path": "/api/v1/token", "body": { "identity": "user-123", "room_name": "lobby", "type": "audio_room", "room_owner_id": "owner-9", "role": "audience", "device_id": "...", "seat_count": 8 } }
```

- `path`: the engine route to call (`/api/v1/token`).
- `body`: what the kit would like the engine to receive. **The device wrote every field of it.** Copy to the engine only the fields you allow (the room, the seats and the device facts). Who the user is, the user's name, picture and role, the room's owner, `attributes` and `metadata` come from your own server, never from `body`: the engine reads `user_id` before `identity` and `user_name` before `name`, so a body copied as it is could name another user (see "Minting policy" in the integration guide).
- `rejoin`: `true` on a redial after a drop (from 4.0.2); send the header `X-UTD-Reason: rejoin` to the engine on it, and **mint a fresh token for it**: never answer a redial with the token of the first join (a prefetch answers the first call only).

Node.js (Express) example:

```javascript
// The only fields of the device's body that reach the engine. Everything else is decided by your server.
const FROM_DEVICE = [
  'room_name', 'type', 'seat_count', 'seat_mode', 'host_seat', 'mode_id', 'join_only',
  'device_id', 'device_model', 'device_manufacturer', 'android_sdk', 'audio_route', 'os', 'os_version', 'app_version',
];

app.post('/utd/token', requireLogin, async (req, res) => {
  const { rejoin, path, body } = req.body;
  if (path !== '/api/v1/token' || typeof body !== 'object' || body === null) return res.status(400).end();

  const room = await roomFor(req.user, String(body.room_name ?? ''));   // YOUR rules: null when this user may not enter
  if (!room) return res.status(403).end();

  const payload = {};
  for (const key of FROM_DEVICE) if (body[key] !== undefined) payload[key] = body[key];
  Object.assign(payload, {
    user_id: String(req.user.id),                // YOUR login decides who this is, never the device
    user_name: req.user.displayName,
    role: room.roleOf(req.user),                 // host | admin | audience, decided here
    room_owner_id: room.ownerId,                 // from your data, never the device
    client_ip: req.ip,                           // so the engine sees the user's country (optional)
  });

  const engine = await fetch('https://udt-stream.com/api/v1/token', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'X-App-Id': process.env.UTD_APP_ID,
      'X-App-Secret': process.env.UTD_SERVER_SECRET,   // never in the app
      ...(rejoin ? { 'X-UTD-Reason': 'rejoin' } : {}),
    },
    body: JSON.stringify(payload),
  });
  res.status(engine.status).type('json').send(await engine.text());   // { token, url, user_token, ... }
});
```

To check your endpoint, send it a `body` that carries its own `user_id`, `user_name`, `room_owner_id`, `attributes` and `metadata`: none of these values may reach the engine.

Answer with the engine's JSON as it is (`token`, `url`, `room_name`, `user_token`, `user_token_expires_in`, `audio_profile`).

## 3. What you change in the app

```dart
Future<UTDTokenResponse> mint(UTDTokenRequest request) async {
  final res = await myApi.post('/utd/token', request.toJson());        // your server, with your user's login
  if (res.statusCode >= 300) throw utdTokenErrorFromResponse(res.statusCode, res.json);   // the kit tells a ban from a network error
  return UTDTokenResponse.fromJson(res.json);
}

UTDAudioRoom(
  appId: '1234567890',
  tokenProvider: mint,            // required
  userId: me.id, userName: me.name, roomId: room.id, roomOwnerId: room.ownerId,
);
```

Using a controller without the widget: `UTDRoomController(tokenProvider: mint)`. Delete `appKey`, `allowAppKeyFallback`, every `controller.generateToken(...)` call and `initApi(appKey:)`.

The kit asks the provider for the first token, for every redial after a drop and for every renewal, so keep it fast and idempotent. If it fails, the kit asks again twice (0.4 s and 1.2 s), then the join fails with your provider's own error.

Prefetch (overlapping the token request with the screen navigation): start your own request at tap time, compute the seat parameters with `UTDAudioRoom.resolveTokenSeatParams` so it matches, and answer the first call of the provider with that future; answer later calls (`request.rejoin`, renewals) with a new request.

## 4. If you already had a `tokenProvider`

Change its type to take the request (`(request) async => ...`), send `request.toJson()` to your server instead of what you sent before (your server can ignore everything it already knew), remove `appKey` and `allowAppKeyFallback`, and pass `tokenProvider` to the controller constructor if you build one yourself.

## 5. What happens to an app on the old version

The engine answers an app-key mint with `403 appkey_identity_mint_disabled`, and its message says to update to the 4.0 kits and links this page. Kits from `utd_audio_room_kit` 3.17.0 and `utd_live_room_kit` 3.11.2 turn that answer into a clear error ("Update to utd_audio_room_kit 4.0 / utd_live_room_kit 4.0") with the link; older kits show the engine's message as it is. Nothing on the engine side brings the old way back.

## 6. Checklist

- [ ] The endpoint exists, is behind your login, and holds `UTD_SERVER_SECRET` on the server only.
- [ ] It decides the identity and the role itself and forwards `rejoin` as `X-UTD-Reason: rejoin`.
- [ ] The app has no `appKey`, no `X-App-Key`, no `generateToken`, no `allowAppKeyFallback`.
- [ ] `tokenProvider` is passed to the widget and to every `UTDRoomController(...)` you create.
- [ ] You joined a room, put the app in the background for a minute and came back (redial), and kept it open past the token lifetime (renewal).
