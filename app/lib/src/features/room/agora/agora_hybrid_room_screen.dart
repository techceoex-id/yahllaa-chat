import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:general/src/core/network/dio_factory.dart';
import 'package:general/src/features/room/agora/agora_room_api.dart';
import 'package:general/src/features/room/agora/agora_room_engine.dart';
import 'package:general/src/features/room/agora/agora_room_state.dart';
import 'package:general/src/features/room/presentation/component/seat_config/empty_seat_widget.dart';
import 'package:general/src/features/room/presentation/component/seat_config/seat_avatar_widget.dart';
import 'package:general/src/features/room/presentation/component/widgets/room_background.dart';

/// Room hibrida: tampilan memakai komponen room milik app (latar room, kursi
/// kosong/terisi, bar bawah) seperti tampilan UTD Stream, sedangkan koneksi
/// room dan suara ditangani Agora lewat [AgoraRoomState] + [AgoraRoomEngine].
class AgoraHybridRoomScreen extends StatefulWidget {
  const AgoraHybridRoomScreen({
    super.key,
    required this.roomId,
    required this.userId,
    required this.userName,
    this.roomTitle,
    this.onExit,
  });

  final int roomId;
  final int userId;
  final String userName;
  final String? roomTitle;
  final VoidCallback? onExit;

  @override
  State<AgoraHybridRoomScreen> createState() => _AgoraHybridRoomScreenState();
}

class _AgoraHybridRoomScreenState extends State<AgoraHybridRoomScreen> {
  late final AgoraRoomState _state;
  final AgoraRoomEngine _engine = AgoraRoomEngine();
  String _audioNote = '';
  bool _startingAudio = false;
  bool _speakerOn = true;

  @override
  void initState() {
    super.initState();
    _state = AgoraRoomState(
      AgoraRoomApi(DioFactory().dio),
      widget.roomId,
      userId: widget.userId,
    );
    _state.addListener(_onStateChanged);
    _state.join().then((_) => _ensureAudio());
  }

  @override
  void dispose() {
    _state.removeListener(_onStateChanged);
    _state.dispose();
    _engine.leave();
    super.dispose();
  }

  void _onStateChanged() {
    if (!mounted) return;
    setState(() {});
    _ensureAudio();
  }

  /// Nyalakan mesin Agora saat kredensial RTC sudah ada. Gagal izin mikrofon
  /// atau gagal initialize tidak mematikan layar: cukup tampilkan catatan.
  Future<void> _ensureAudio() async {
    if (_startingAudio) return;
    final rtc = _state.rtc;
    if (rtc == null) return;
    if (_engine.ready) {
      try {
        await _engine.setPublishing(_state.seated && !_state.muted);
      } catch (_) {}
      return;
    }
    _startingAudio = true;
    try {
      final mic = await Permission.microphone.request();
      if (!mic.isGranted) {
        if (mounted) setState(() => _audioNote = 'Izin mikrofon ditolak.');
        return;
      }
      await _engine.start(
        appId: '${rtc['app_id']}',
        channel: '${rtc['channel']}',
        token: '${rtc['token']}',
        uid: widget.userId,
        publish: _state.seated && !_state.muted,
      );
      if (mounted) setState(() => _audioNote = '');
    } catch (e) {
      if (mounted) setState(() => _audioNote = 'Audio gagal: $e');
    } finally {
      _startingAudio = false;
    }
  }

  Future<void> _toggleMute() async {
    if (!_state.seated) return;
    try {
      await _engine.setPublishing(_state.muted);
    } catch (_) {}
    await _state.muteUser(widget.userId, muted: !_state.muted);
  }

  Future<void> _onSeatTap(int position) async {
    final seat = _state.seatAt(position);
    final mine = seat != null &&
        (seat['user_id'] as num?)?.toInt() == widget.userId;
    try {
      if (mine) {
        await _state.leaveSeat();
        await _engine.setPublishing(false);
      } else if (seat == null) {
        await _state.takeSeat(position);
        await _ensureAudio();
      } else if (_state.owner || _state.admin) {
        await _showSeatActions(seat, position);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Aksi gagal: $e')),
        );
      }
    }
  }

  Future<void> _showSeatActions(Map<String, dynamic> seat, int position) async {
    final targetId = (seat['user_id'] as num?)?.toInt() ?? 0;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text('${seat['name'] ?? 'User'}'),
              subtitle: Text('Kursi $position'),
            ),
            ListTile(
              leading: const Icon(Icons.mic_off),
              title: Text(seat['muted'] == true ? 'Buka mute' : 'Mute'),
              onTap: () => Navigator.pop(ctx, 'mute'),
            ),
            ListTile(
              leading: const Icon(Icons.person_remove),
              title: const Text('Keluarkan dari mic'),
              onTap: () => Navigator.pop(ctx, 'kick'),
            ),
          ],
        ),
      ),
    );
    if (action == 'mute') {
      await _state.muteUser(targetId, muted: seat['muted'] != true);
    } else if (action == 'kick') {
      await _state.kickUser(targetId);
    }
  }

  /// Baris kursi mengikuti mode room UTD: kursi 1 (host) sendiri di atas,
  /// lalu baris berisi 4 kursi, sama seperti `buildRoomModes()` mode 3.
  List<List<int>> _seatRows(int seatCount) {
    final rows = <List<int>>[];
    if (seatCount <= 0) return rows;
    rows.add(<int>[0]);
    var i = 1;
    while (i < seatCount) {
      final end = (i + 4).clamp(0, seatCount);
      rows.add([for (var j = i; j < end; j++) j]);
      i = end;
    }
    return rows;
  }

  Widget _seatSlot(BuildContext context, int position, double slot) {
    final seat = _state.seatAt(position);
    final mine =
        seat != null && (seat['user_id'] as num?)?.toInt() == widget.userId;
    final muted = seat != null && seat['muted'] == true;
    final dpr = MediaQuery.of(context).devicePixelRatio;
    final size = slot * dpr;

    final Widget face = seat == null
        ? EmptySeat(index: position, size: size)
        : SeatAvatarWidget(
            userId: '${seat['user_id']}',
            attributes: <String, String>{'name': '${seat['name'] ?? ''}'},
            size: size,
          );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _onSeatTap(position),
      child: SizedBox(
        width: slot,
        height: slot,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            face,
            if (seat != null)
              Positioned(
                bottom: -2,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black45,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${seat['name'] ?? position}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            if (muted)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.mic_off,
                    size: 12,
                    color: Colors.redAccent,
                  ),
                ),
              ),
            if (mine)
              Positioned(
                left: -2,
                top: -2,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: const BoxDecoration(
                    color: Color(0xFF29D3A2),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _seatGrid(BuildContext context) {
    final rows = _seatRows(_state.seatCount);
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final width = constraints.maxWidth;
        // Ukuran kursi dibatasi supaya sama seperti tampilan SDK UTD:
        // sekitar 72-84 dp, tidak memenuhi lebar layar.
        double slotFor(int count) {
          if (count <= 0) return 0;
          final per = (width - gap * (count - 1)) / count;
          return per.clamp(40.0, 82.0);
        }

        final children = <Widget>[];
        for (final row in rows) {
          final slot = row.length == 1 ? 82.0 : slotFor(row.length);
          children.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var k = 0; k < row.length; k++) ...[
                    if (k > 0) SizedBox(width: gap),
                    _seatSlot(context, row[k] + 1, slot),
                  ],
                ],
              ),
            ),
          );
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(children: children),
        );
      },
    );
  }

  Widget _barButton({
    required IconData icon,
    Color color = Colors.white,
    VoidCallback? onTap,
    bool active = true,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: active ? 0.14 : 0.06),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Icon(
          icon,
          color: active ? color : Colors.white38,
          size: 22,
        ),
      ),
    );
  }

  /// Bar bawah meniru bar room UTD: deretan ikon bulat (chat, speaker,
  /// mikrofon, alat, hadiah) di dalam bar gelap transparan.
  Widget _bottomBar(BuildContext context) {
    final onSeat = _state.seated;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      child: Container(
        height: 62,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(31),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _barButton(
              icon: Icons.chat_bubble_outline,
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Chat room belum tersedia di layar ini.'),
                  ),
                );
              },
            ),
            _barButton(
              icon: _speakerOn ? Icons.volume_up : Icons.volume_off,
              onTap: () => setState(() => _speakerOn = !_speakerOn),
            ),
            if (onSeat)
              _barButton(
                icon: _state.muted ? Icons.mic_off : Icons.mic,
                color: _state.muted ? Colors.redAccent : const Color(0xFF29D3A2),
                onTap: _toggleMute,
              )
            else
              _barButton(
                icon: Icons.mic_none,
                color: Colors.white70,
                onTap: () {
                  final free = _firstFreeSeat();
                  if (free != null) _onSeatTap(free);
                },
              ),
            _barButton(
              icon: Icons.more_horiz,
              onTap: _showRoomTools,
            ),
            _barButton(
              icon: Icons.card_giftcard,
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Hadiah belum tersedia di layar ini.'),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  int? _firstFreeSeat() {
    for (var i = 1; i <= _state.seatCount; i++) {
      if (_state.seatAt(i) == null) return i;
    }
    return null;
  }

  Future<void> _showRoomTools() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(widget.roomTitle ?? 'Room ${widget.roomId}'),
              subtitle: Text('Kursi: ${_state.seats.length}/${_state.seatCount}'),
            ),
            if (_state.seated)
              ListTile(
                leading: const Icon(Icons.mic_off),
                title: Text(_state.muted ? 'Buka mute' : 'Mute'),
                onTap: () => Navigator.pop(ctx, 'mute'),
              ),
            if (_state.seated)
              ListTile(
                leading: const Icon(Icons.event_seat),
                title: const Text('Turun dari kursi'),
                onTap: () => Navigator.pop(ctx, 'leave'),
              ),
            ListTile(
              leading: const Icon(Icons.exit_to_app),
              title: const Text('Keluar room'),
              onTap: () => Navigator.pop(ctx, 'exit'),
            ),
          ],
        ),
      ),
    );
    if (action == 'mute') {
      await _toggleMute();
    } else if (action == 'leave') {
      await _state.leaveSeat();
      await _engine.setPublishing(false);
    } else if (action == 'exit') {
      _engine.leave();
      widget.onExit?.call();
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF12121A),
      body: Stack(
        children: [
          const Positioned.fill(child: RoomBackground()),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: () {
                          _engine.leave();
                          widget.onExit?.call();
                          if (Navigator.of(context).canPop()) {
                            Navigator.of(context).pop();
                          }
                        },
                      ),
                      Expanded(
                        child: Text(
                          widget.roomTitle ?? 'Room ${widget.roomId}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (_audioNote.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Text(
                            _audioNote,
                            style: const TextStyle(
                              color: Colors.amberAccent,
                              fontSize: 11,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (_state.error != null)
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _state.error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              onPressed: _state.join,
                              child: const Text('Coba lagi'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (_state.connecting)
                  const Expanded(
                    child: Center(child: CircularProgressIndicator()),
                  )
                else
                  Expanded(child: _seatGrid(context)),
                _bottomBar(context),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
