# Contract: room commands (platform-independent)

Status: draft 2 (2026-11-18). This document defines the names, the delivery rules, the events and the wire format of **room
commands** in the UTD Stream SDK. It does not mention Flutter. The Dart SDK implements it first; the Android, iOS and Web SDKs
implement the same names and the same semantics later, and a conformance test written against this document must pass on every
platform.

The SDK gives the app one thing: **a command message for the room**. What a command means, and how to show it (an animation, a
sound, a banner), is the app's. The SDK has no media player, no play queue and no file cache; an app that wants an animation plays
it with whatever library it likes when a command arrives.

Words in `code` are the contract names. Each platform spells them in its own idiom (Dart `room.sendCommand`, Kotlin
`room.sendCommand`, Swift `room.sendCommand`, TypeScript `room.sendCommand`); only the casing of the language changes, never the word.
"MUST", "SHOULD" and "MAY" are used as in RFC 2119.

## 1. What it is

A **room command** is a small message addressed to a whole room, or to a list of people in it. It carries no money and no catalogue.
Its meaning (a reaction, a gift, a round) belongs to the application.

## 2. Operations

| Name | Meaning |
|---|---|
| `room.sendCommand(commandId, count = 1, to = [], extra = {})` | Sends a command. `commandId`: a non-empty string chosen by the app. `count >= 1`: how many (a x10 combo is ONE command with `count` 10). `to`: identities the transport delivers it to; empty means the whole room. `extra`: a JSON object the SDK never reads and delivers unchanged. Answers `true` when the room accepted the message, `false` when there is no room, the user has not joined yet, the arguments are invalid, the message is larger than the limit (3.6), or the send failed. It never throws. `true` does not promise that anyone received it. |
| `room.onCommand` | A stream of decoded `RoomCommand` values, in the order the room delivered them. Includes the sender's own commands (3.4). |
| `RoomCommands.encode(command)` | The wire object of a command. Public so a server can send the same message (4.2). |
| `RoomCommands.decode(wireObject)` | A `RoomCommand` or nothing. Never throws: a malformed message from any peer is dropped without breaking the listener that also carries seats and chat. |

`RoomCommand` fields: `commandId`, `count`, `senderId`, `senderName` (optional), `receiverIds` (list, empty = room), `timestamp` (UTC),
`extra`.

## 3. Delivery rules

1. **Reliable and ordered.** A command travels on the room's reliable, ordered data channel. While the user is connected it is not
   dropped, and two commands from one sender arrive in the order they were sent.
2. **Order across senders** is the order the room delivered them to this device; it is **not** the same on every device. The SDK
   reports in arrival order and does not sort by `timestamp` (that is for the app, to discard an old command for instance).
3. **Repeated deliveries are dropped.** The engine puts a unique id (the data topic) on each message it injects, and a repeat of
   the same id is dropped before it is decoded. A message **without** an id (one a client sent) is always delivered as it arrives: the
   SDK cannot tell two identical sends from a repeat. Do not rely on "exactly once" for client-sent commands; give them an id in
   `extra` if the app must discard repeats itself.
4. **The sender's own command.** When `sendCommand` succeeds, the command is emitted locally at once, after the send was accepted;
   its position among the commands of others is the position of that moment on this device. If the room echoes the message back, the
   echo of **that send** is ignored (the SDK recognizes it by the command's id, count and timestamp; it remembers the last 64 sends). A
   repeated echo without an id would be delivered as a server command; the room does not echo a sender to itself, so in practice it does not happen. A command a **server** sent in
   the user's name (4.2) is **not** an echo and is delivered to that user.
5. **After a reconnect** the SDK does not replay commands sent while the user was away. A command is for the people who are in the
   room when it happens.
6. **Targeting.** `to` is applied by the transport: only the listed identities receive the message. `receiver_ids` in the command
   says who it was aimed at; it is information for the app (a gift aimed at the host and seen by everybody), **not** a filter on the
   receiving device. A server that wants a private command MUST use the engine's destination list when it sends.
7. **Size.** The wire message (UTF-8 bytes of its JSON) MUST NOT exceed **15,000 bytes**; `sendCommand` answers `false` and sends
   nothing for a larger one. The number is a cautious limit of the SDK, below the media server's limit for reliable data messages; a
   message a server injects through the engine has the media server's own limit.
8. **Who sent it.** `sender_id` in the message body is what the sender wrote. For a command sent by a client, the engine stamps the
   real sender on the data packet; an app that must not trust the body reads that identity from the data frame (`room.dataFrames`),
   not from `RoomCommand.senderId`.

## 4. Wire format

### 4.1 The message

A JSON object on the room's data channel:

```json
{
  "type": "_utd_cue",
  "cue_id": "rose",
  "count": 10,
  "sender_id": "user-17",
  "sender_name": "Sam",
  "receiver_ids": ["user-42"],
  "ts": "2026-11-18T12:00:00.000Z",
  "extra": { "round": 3 }
}
```

* `type` is `_utd_cue` (namespaced with the leading underscore of the engine and system messages; no app message may use it).
* `cue_id` and `sender_id` are required non-empty strings. `count` is an integer; `< 1` or missing is read as `1`.
  `receiver_ids`, `sender_name`, `ts`, `extra` are optional; a missing or unparsable `ts` is read as "now"; an `extra` that is not an
  object is read as empty.
* The names `type` and `cue_id` are the published wire names of this feature and do not change with the platform's spelling of
  `commandId`.

### 4.2 Server-authoritative sending

An app that moves value with commands MUST send them from its own server with this exact shape (through the engine's data API),
setting `sender_id` to the user the command is for. Clients decode it unchanged and the user it names sees it too (3.4). A command
sent by a client is spoofable by construction and MUST never be what a charge is based on.

### 4.3 Older wire

Messages of the earlier package `utd_gift_kit` 0.1.0 (`_utd_gift` with `gift_id`) are READ and converted to the shape above by one function; they are
never written.

## 5. Errors

`room.onCommand` never errors. A failed `sendCommand` is reported only by the return value `false`. Integration mistakes (sending
before the room is joined, an invalid argument) are logged at warning level, never thrown.

## 6. What a conformance test checks

1. Wire: the example in 4.1 decodes to the `RoomCommand` it describes; a message with `cue_id` missing, with another `type`, or with
   a non-object `extra` decodes to nothing or to an empty `extra` and does not throw; `count` 0 is read as 1; the older
   `_utd_gift` message decodes to the same command as its converted form and `encode` never writes `gift_id`.
2. Delivery: 1000 commands sent in order by one sender arrive in the same order; the same id delivered twice is delivered once; a
   command sent without an id twice is delivered twice; `to` is handed to the transport; the sender sees its own command once and
   its echo is ignored; a command a server sent with `sender_id` equal to the local user is delivered.
3. Size: a message of 15,001 bytes is refused (`false`, nothing on the wire); one of 1,000 bytes is accepted.
4. `onCommand` and `sendCommand` before the room is joined: `false`, no throw, no event.

## 7. What the Dart implementation does today

All of section 3 and 4 above is implemented and tested in `utd_stream_sdk` (`test/room_commands_test.dart`,
`test/room_commands_room_test.dart`, `test/legacy_command_wire_test.dart`), with these two exceptions that are written here so the
contract does not promise more than the code does: (a) rule 3.8 (reading the sender from the data frame) is left to the app, the SDK
does not do it for `RoomCommand.senderId`; (b) the repeat-drop of rule 3.3 is done by the room's data layer before the command
layer, and is tested there (`test/data_dedupe_test.dart`).
