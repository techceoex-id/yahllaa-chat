# The token of a live stream: asked again by the kit

`client.joinLiveStream(...)` asks your `tokenProvider` for the room token. That ask can fail for reasons that pass in a second: a timeout, a 5xx from your server, a connection that dropped.

## What the kit does

| The ask... | The kit... |
|---|---|
| fails | asks again after 400 ms; if it fails again, after 1200 ms more (`UTDStreamClient.tokenRetryDelays`) |
| fails the third time | stops and throws the error your provider threw (the last one), unchanged |
| is a final answer (below) | stops at once and throws that error: waiting cannot change it |

A final answer is: a ban (`UTDBannedException`), any other 403 (a suspended project among them), a 404 (the room does not exist or is closed), a 422 (validation) and a `StateError` thrown by your provider (it has no way to mint a token). A 429 or a 5xx is not final. A 401 and a 2xx answer with an empty token are not final either: they are asked again like the rest.

**After `client.dispose()` the kit asks no more.** If the client is disposed while a retry waits, the provider is not asked again and the error of the last ask (the one before the wait) reaches the app.

## What you do

Nothing. **Do not add retries of your own around `joinLiveStream`**: the kit already asks three times, and yours would multiply the asks that reach your server (3 x 3). Your provider should answer once per call, quickly, and throw when it cannot mint (a `UTDStreamException` with the engine's status when you have one).

The redials and the renewals of a session already follow their own schedule (`UTDReconnectSchedule`); this page is about the first ask of a join.

Compatibility: an app that never failed here sees no change; an app that did now gets up to 1.6 s of retries before the error.
