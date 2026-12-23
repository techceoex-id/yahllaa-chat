# Upgrading to SDK 0.5.0 / `utd_audio_room_kit` 4.0 / `utd_live_room_kit` 4.0: the token comes from your server only

**The old way is closed: minting a token with the app key (`appKey`, `X-App-Key`, `generateToken`, the app-key fallback) no longer exists in the SDK or in the kits, and the engine refuses it. A project still on it stops joining rooms until it updates to these versions.** There is no grace period.

If your app already passes a `tokenProvider` that calls your backend, the change for you is small (section 4). If it let the kit mint with the app key, follow all of this page.

## 1. What changed

| Before (SDK 0.4 / kits 3.x) | Now (SDK 0.5.0 / kits 4.0) |
|---|---|
| `UTDStreamClient(appId:, appKey:, tokenBaseUrl:)` | `UTDStreamClient(appId:, tokenProvider:)` (**required**) |
| `UTDAudioRoom(appKey: ..., tokenProvider: optional)` / `UTDLiveRoom(...)` | `tokenProvider` is **required**; there is no `appKey` |
| `controller.generateToken(...)` minted with the app key | removed; the controller asks your `tokenProvider` |
| `UTDAudioRoom(allowAppKeyFallback: true)` | removed |
| `client.authenticate(identity:)` minted a session with the app key | still there; it now asks your `tokenProvider` for a session |
| `tokenProvider: () => future` (no arguments) | `tokenProvider: (request) async => ...` receives what the SDK needs |

A missing `tokenProvider` is a compile error, and an empty app id is refused when the client or controller is **created**, not later at the join.

## 2. What you build: one endpoint on your server

One endpoint, behind your own login, that forwards the SDK's request to the engine with your **Server Secret** and answers with the engine's JSON.

The SDK sends you `request.toJson()`:

```json
{ "kind": "room", "rejoin": false, "path": "/api/v1/token", "body": { "identity": "user-123", "room_name": "lobby", "type": "audio_room", "role": "host", "device_id": "...", "seat_count": 8 } }
```

- `kind`: `"room"` for a join or a redial, `"session"` for the light renewal of the user token (and the session of 1:1 calls).
- `path`: the engine route to call (`/api/v1/token` or `/api/v1/auth/session`).
- `body`: what the SDK would like the engine to receive. **The device wrote every field of it.** Copy to the engine only the fields you allow (the room, the seats and the device facts). Who the user is, the user's name, picture and role, the room's owner, `attributes` and `metadata` come from your own server, never from `body`: the engine reads `user_id` before `identity` and `user_name` before `name`, so a body copied as it is could name another user (see "Minting policy" in the integration guide).
- `rejoin`: `true` on a redial after a drop. Send the header `X-UTD-Reason: rejoin` to the engine.

Node.js (Express) example:

```javascript
// The only fields of the device's body that reach the engine. Everything else is decided by your server.
const FROM_DEVICE = [
  'room_name', 'type', 'seat_count', 'seat_mode', 'host_seat', 'mode_id', 'join_only',
  'device_id', 'device_model', 'device_manufacturer', 'android_sdk', 'audio_route', 'os', 'os_version', 'app_version',
];

app.post('/utd/token', requireLogin, async (req, res) => {
  const { kind, rejoin, path, body } = req.body;
  if (path !== '/api/v1/token' && path !== '/api/v1/auth/session') return res.status(400).end();
  if (typeof body !== 'object' || body === null) return res.status(400).end();

  const payload = {};
  for (const key of FROM_DEVICE) if (body[key] !== undefined) payload[key] = body[key];
  if (kind === 'room') {
    const room = await roomFor(req.user, String(body.room_name ?? ''));   // YOUR rules: null when this user may not enter
    if (!room) return res.status(403).end();
    Object.assign(payload, {
      user_id: String(req.user.id),             // YOUR login decides who this is, never the device
      user_name: req.user.displayName,
      role: room.roleOf(req.user),              // host | audience, decided here
      room_owner_id: room.ownerId,              // from your data, never the device
    });
  } else {
    Object.assign(payload, { identity: String(req.user.id), name: req.user.displayName });   // the session route reads identity and name
  }
  payload.client_ip = req.ip;                   // so the engine sees the user's country (optional)

  const engine = await fetch(`https://udt-stream.com${path}`, {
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

Answer with the engine's JSON as it is (`token`, `url`, `room_name`, `user_token`, `user_token_expires_in`, `audio_profile`). If you refuse, answer with a 4xx and the SDK surfaces that error to your UI; it never tries another way.

## 3. What you change in the app

SDK:

```dart
final client = UTDStreamClient(
  appId: '1234567890',
  tokenProvider: (request) async {
    final json = await myApi.post('/utd/token', request.toJson());   // your server, with your user's login
    return UTDTokenResponse.fromJson(json);
  },
);
```

Kits (4.0): pass the same function as `tokenProvider:` to `UTDAudioRoom` / `UTDLiveRoom` (and set it on the controller when you use one without the widget). Delete `appKey`, `allowAppKeyFallback` and every `generateToken` call. The kit asks the provider for the first token, for every redial after a drop and for every renewal; it can be called several times per room, so keep it fast and idempotent.

## 4. If you already had a `tokenProvider`

Change its type from `Future<UTDTokenResponse?> Function()` to `Future<UTDTokenResponse> Function(UTDTokenRequest request)`, send `request.toJson()` to your server (your server used to compute the same values from its own inputs), remove `appKey` and `allowAppKeyFallback`, and make sure your endpoint also answers the `session` kind (renewal). That is all.

## 5. What happens to an app on the old version

The engine answers an app-key mint with `403 appkey_identity_mint_disabled`, and its message says to update to the 4.0 kits and links this page. Kits from `utd_audio_room_kit` 3.17.0 and `utd_live_room_kit` 3.11.2 turn that answer into a clear error ("Update to utd_audio_room_kit 4.0 / utd_live_room_kit 4.0") with the link; older kits show the engine's message as it is. Nothing on the engine side can bring the old way back for you.

## 6. Checklist

- [ ] The endpoint exists, is behind your login, and holds `UTD_SERVER_SECRET` on the server only.
- [ ] It answers `room` and `session` requests and the `rejoin` flag is forwarded as `X-UTD-Reason: rejoin`.
- [ ] The app has no `appKey`, no `X-App-Key`, no `generateToken`, no `allowAppKeyFallback`.
- [ ] `tokenProvider` is passed to the client / widget / controller.
- [ ] You joined a room, put the app in the background for a minute and came back (redial), and kept it open past the token lifetime (renewal).
