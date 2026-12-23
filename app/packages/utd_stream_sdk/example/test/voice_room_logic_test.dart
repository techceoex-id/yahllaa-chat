
import 'package:flutter_test/flutter_test.dart';
import 'package:utd_stream_sdk/utd_stream_sdk.dart';
import 'package:utd_stream_sdk_example/voice_room/room_actor.dart';
import 'package:utd_stream_sdk_example/voice_room/room_chat.dart';

/// The example's own logic against fakes: the chat rules. They prove THIS code, not the engine;
/// the end-to-end run (`e2e/README.md`) is what proves the engine, and it has not been run.
void main() {
  group('chat', () {
    late List<Map<String, dynamic>> sent;
    late RoomChat chat;
    Object? failWith;
    var now = DateTime.utc(2026, 11, 17);

    setUp(() {
      sent = [];
      failWith = null;
      now = DateTime.utc(2026, 11, 17);
      chat = RoomChat(
        sender: (m) async {
          if (failWith != null) throw failWith!;
          sent.add(m);
        },
        me: () => 'me',
        limits: UTDChatInboundLimits(now: () => now),
      );
    });

    UTDDataFrame line(String? from, String text) => UTDDataFrame(payload: {'type': 'chat', 'text': text}, senderIdentity: from);

    test('a sent line is shown to the sender only after the SDK accepted it', () async {
      expect(await chat.send('hello'), isNull);
      expect(sent.single, {'type': 'chat', 'text': 'hello'});
      expect(chat.lines.value.single.mine, isTrue);
    });

    test('banned: the SDK throws chat_banned, nothing is shown to the sender', () async {
      failWith = const UTDStreamException('banned', statusCode: 403, code: UTDErrorCode.chatBanned);
      expect(await chat.send('hello'), ChatSendFailure.banned);
      expect(chat.lines.value, isEmpty, reason: 'a banned user must not see a line nobody received');
    });

    test('over 500 characters is refused at the sender, before anything is sent', () async {
      expect(await chat.send('x' * 501), ChatSendFailure.tooLong);
      expect(sent, isEmpty);
      expect(await chat.send('x' * 500), isNull);
    });

    test('the comment lock stops a guest from sending, and hides a guest from the receiver', () async {
      var locked = true;
      chat.canSend = () => !locked;
      chat.canReceiveFrom = (from) => !locked || from == 'host';
      expect(await chat.send('hi'), ChatSendFailure.locked);
      chat.onFrame(line('guest', 'psst'));
      chat.onFrame(line('host', 'welcome'));
      expect(chat.lines.value.map((l) => l.text), ['welcome']);
      locked = false;
      chat.onFrame(line('guest', 'now ok'));
      expect(chat.lines.value.map((l) => l.text), ['welcome', 'now ok']);
    });

    test('the receiver shows 5 per member per second, whatever the message says about its sender', () {
      for (var i = 0; i < 8; i++) {
        chat.onFrame(UTDDataFrame(payload: {'type': 'chat', 'text': 'm$i', 'senderUserId': 'someone else'}, senderIdentity: 'flooder'));
      }
      chat.onFrame(line('calm', 'hello'));
      expect(chat.lines.value.map((l) => l.text), ['m0', 'm1', 'm2', 'm3', 'm4', 'hello']);
      expect(chat.droppedByLimits, 3);
      now = now.add(const Duration(milliseconds: 1100));
      chat.onFrame(line('flooder', 'again'));
      expect(chat.lines.value.last.text, 'again');
    });

    test('a line with no proven sender (your backend, system) is judged on length only', () {
      for (var i = 0; i < 12; i++) {
        chat.onFrame(line(null, 'system line $i'));
      }
      expect(chat.lines.value, hasLength(12));
      expect(chat.lines.value.first.from, 'system');
      chat.onFrame(line(null, 'x' * 501));
      expect(chat.lines.value, hasLength(12));
    });

    test('my own echo and non-chat data are ignored', () {
      chat.onFrame(line('me', 'echo'));
      chat.onFrame(const UTDDataFrame(payload: {'type': '_seat_update'}, senderIdentity: 'x'));
      expect(chat.lines.value, isEmpty);
    });
  });

  test('a RoomActor needs join() first, and builds without touching the network', () {
    final actor = RoomActor(config: VoiceRoomConfig(appId: 'a', tokenProvider: (r) async => throw StateError('not asked')), identity: 'u', roomName: 'r');
    addTearDown(actor.dispose);
    expect(actor.session, isNull);
    expect(() => actor.seats, throwsStateError);
  });
}
