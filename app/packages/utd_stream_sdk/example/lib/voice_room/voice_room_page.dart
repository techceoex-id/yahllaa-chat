import 'package:flutter/material.dart';
import 'package:utd_stream_sdk/utd_stream_sdk.dart';

import 'room_actor.dart';
import 'room_chat.dart';

/// A complete voice room built on the SDK only (no UI kit): seats, request / invite, mute, kick, ban, chat with its
/// limits, members, room commands, and the connection banner while the SDK redials by itself.
///
/// Everything on this screen is a call on [RoomActor], the same class the end-to-end scenario drives.
class VoiceRoomPage extends StatefulWidget {
  const VoiceRoomPage({super.key, required this.actor, this.asHost = false});

  final RoomActor actor;
  final bool asHost;

  @override
  State<VoiceRoomPage> createState() => _VoiceRoomPageState();
}

class _VoiceRoomPageState extends State<VoiceRoomPage> {
  final _chatInput = TextEditingController();
  UTDMemberPage? _members;
  String? _status;
  bool _joined = false;

  RoomActor get a => widget.actor;

  @override
  void initState() {
    super.initState();
    _run('join', () async {
      await a.join(asHost: widget.asHost, seatCount: widget.asHost ? 8 : null, seatMode: widget.asHost ? 'free' : null);
      if (mounted) setState(() => _joined = true);
    });
  }

  @override
  void dispose() {
    a.dispose();
    _chatInput.dispose();
    super.dispose();
  }

  /// Every action reports its reason: the SDK's error codes are what a user is shown.
  Future<void> _run(String what, Future<void> Function() action) async {
    try {
      await action();
      if (mounted) setState(() => _status = null);
    } on UTDStreamException catch (e) {
      final reason = e.seatError;
      if (mounted) setState(() => _status = '$what: ${reason.message} (${reason.code})');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_joined) {
      return Scaffold(appBar: AppBar(title: Text(a.roomName)), body: Center(child: Text(_status ?? 'Joining...')));
    }
    final s = a.session!;
    return Scaffold(
      appBar: AppBar(title: Text('${a.roomName} (${a.identity})')),
      body: Column(
        children: [
          ValueListenableBuilder<UTDConnectionState>(
            valueListenable: s.room.connectionState,
            builder: (_, st, _) => st == UTDConnectionState.connected
                ? const SizedBox.shrink()
                : MaterialBanner(
                    content: Text(st == UTDConnectionState.reconnecting ? 'Connection lost: coming back by itself...' : st.name),
                    actions: [TextButton(onPressed: s.room.retryNow, child: const Text('Retry now'))],
                  ),
          ),
          if (_status != null) Padding(padding: const EdgeInsets.all(8), child: Text(_status!, style: const TextStyle(color: Colors.red))),
          Expanded(child: ListView(children: [_seats(s), _requests(s), _membersPanel(), _commandPanel()])),
          _chat(),
        ],
      ),
    );
  }

  Widget _seats(UTDAudioRoomSession s) => ValueListenableBuilder<UTDSeatGrid>(
        valueListenable: s.seats,
        builder: (_, grid, _) => Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final seat in grid.seats)
              Card(
                color: seat.identity == a.identity ? Colors.indigo.shade50 : null,
                child: SizedBox(
                  width: 110,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('#${seat.index}${seat.locked ? ' (locked)' : ''}'),
                    Text(seat.identity ?? 'empty', overflow: TextOverflow.ellipsis),
                    if (seat.muted) const Icon(Icons.mic_off, size: 16),
                    if (seat.identity == null && !seat.locked)
                      TextButton(onPressed: () => _run('take', () => a.takeSeat(seat.index)), child: const Text('Take')),
                    if (seat.identity == a.identity) TextButton(onPressed: () => _run('leave', a.leaveSeat), child: const Text('Leave')),
                    if (widget.asHost && seat.identity != null && seat.identity != a.identity)
                      Wrap(children: [
                        IconButton(
                          tooltip: seat.muted ? 'Unmute' : 'Mute',
                          icon: Icon(seat.muted ? Icons.mic : Icons.mic_off),
                          onPressed: () => _run('mute', () => seat.muted ? a.unmuteSeat(seat.index) : a.muteSeat(seat.index)),
                        ),
                        IconButton(tooltip: 'Kick', icon: const Icon(Icons.person_remove), onPressed: () => _run('kick', () => a.kickFromRoom(seat.identity!))),
                        IconButton(tooltip: 'Ban 1h', icon: const Icon(Icons.block), onPressed: () => _run('ban', () => a.banFromRoom(seat.identity!, seconds: 3600))),
                      ]),
                  ]),
                ),
              ),
          ],
        ),
      );

  Widget _requests(UTDAudioRoomSession s) => ValueListenableBuilder<UTDSeatGrid>(
        valueListenable: s.seats,
        builder: (_, grid, _) => Column(children: [
          if (!widget.asHost && grid.seatMode == 'request')
            TextButton(onPressed: () => _run('request', a.requestToSpeak), child: const Text('Ask to speak')),
          if (widget.asHost)
            for (final r in grid.requests)
              ListTile(
                title: Text('${r.identity} asks to speak'),
                trailing: TextButton(onPressed: () => _run('approve', () => a.approve(r.id)), child: const Text('Approve')),
              ),
          for (final e in a.speakerEvents.where((e) => e.kind == UTDSpeakerEventKind.invited && e.targetIdentity == a.identity))
            ListTile(
              title: Text('${e.inviterIdentity} invites you to speak'),
              trailing: TextButton(onPressed: () => _run('accept', () => a.acceptInvitation(e.invitationId!)), child: const Text('Accept')),
            ),
        ]),
      );

  Widget _membersPanel() => ExpansionTile(
        title: Text('Members${_members == null ? '' : ' (${_members!.total})'}'),
        onExpansionChanged: (open) {
          if (open) _run('members', () async => _members = await a.members(perPage: 50)).then((_) => mounted ? setState(() {}) : null);
        },
        children: [
          for (final m in _members?.members ?? const <UTDRoomMember>[]) ListTile(dense: true, title: Text(m.name ?? m.identity), subtitle: Text(m.identity)),
          if (_members?.degraded ?? false) const Text('(partial list, open it again)'),
        ],
      );

  Widget _commandPanel() => ListTile(
        title: const Text('Send a command to everyone'),
        trailing: IconButton(
          icon: const Icon(Icons.send),
          onPressed: () => _run('command', () async {
            await a.sendCommand('welcome');
          }),
        ),
        subtitle: Text(a.commands.isEmpty ? 'no command yet' : 'last: ${a.commands.last.commandId}'),
      );

  Widget _chat() => Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          height: 120,
          child: ValueListenableBuilder<List<ChatLine>>(
            valueListenable: a.chat.lines,
            builder: (_, lines, _) => ListView(reverse: true, children: [for (final l in lines.reversed) Text('${l.from}: ${l.text}')]),
          ),
        ),
        Row(children: [
          Expanded(child: TextField(controller: _chatInput, maxLength: RoomChat.maxChars, decoration: const InputDecoration(hintText: 'Say something'))),
          IconButton(
            icon: const Icon(Icons.send),
            onPressed: () async {
              final failure = await a.sendChat(_chatInput.text);
              if (failure == null) {
                _chatInput.clear();
              } else if (mounted) {
                setState(() => _status = switch (failure) {
                      ChatSendFailure.banned => 'You may not write in this room',
                      ChatSendFailure.tooLong => 'Message too long (500 characters at most)',
                      ChatSendFailure.locked => 'The host locked the chat',
                      ChatSendFailure.notConnected => 'Not connected',
                      _ => 'Not sent',
                    });
              }
            },
          ),
        ]),
      ]);
}
