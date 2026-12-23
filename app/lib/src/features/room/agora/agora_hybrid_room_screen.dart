import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/core/network/dio_factory.dart';
import 'package:general/src/features/room/agora/agora_room_api.dart';
import 'package:general/src/features/room/agora/agora_room_engine.dart';
import 'package:general/src/features/room/agora/agora_room_state.dart';
import 'package:general/src/features/room/presentation/component/seat_config/empty_seat_widget.dart';
import 'package:general/src/features/room/presentation/component/seat_config/seat_avatar_widget.dart';
import 'package:general/src/features/room/presentation/component/widgets/room_background.dart';

/// Room hibrida: tampilan memakai komponen room milik app (latar room, kursi
/// kosong/terisi seperti gaya UTD Stream), sedangkan koneksi room dan suara
/// ditangani Agora lewat [AgoraRoomState] + [AgoraRoomEngine].
///
/// Berbeda dengan `AgoraRoomScreen` lama yang menggambar grid sendiri, layar
/// ini memakai [RoomBackground], [EmptySeat] dan [SeatAvatarWidget] yang sama
/// dengan yang dipakai tampilan UTD, sehingga tampilannya tetap seragam.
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
    // Duduk di kursi berarti harus bisa bicara; turun dari kursi mematikan mic.
    _ensureAudio();
  }

  /// Nyalakan mesin Agora saat kredensial RTC sudah ada. Gagal izin mikrofon
  /// atau gagal initialize tidak lagi mematikan layar: cukup tampilkan catatan.
  Future<void> _ensureAudio() async {
    if (_startingAudio) return;
    final rtc = _state.rtc;
    if (rtc == null) return;
    if (_state.seated && _engine.ready) {
      try {
        await _engine.setPublishing(!_state.muted);
      } catch (_) {}
      return;
    }
    if (_engine.ready && !_state.seated) {
      try {
        await _engine.setPublishing(false);
      } catch (_) {}
      return;
    }
    if (_engine.ready) return;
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
        await _showModeration(seat, position);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Aksi gagal: $e')),
        );
      }
    }
  }

  Future<void> _showModeration(Map<String, dynamic> seat, int position) async {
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

  Widget _seatTile(BuildContext context, int index) {
    final position = index + 1;
    final seat = _state.seatAt(position);
    final slot = MediaQuery.of(context).devicePixelRatio * 58;
    final child = seat == null
        ? EmptySeat(index: position, size: slot)
        : SeatAvatarWidget(
            userId: '${seat['user_id']}',
            attributes: <String, String>{
              'name': '${seat['name'] ?? ''}',
            },
            size: slot,
          );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _onSeatTap(position),
      child: Stack(
        alignment: Alignment.center,
        children: [
          child,
          if (seat != null && seat['muted'] == true)
            const Positioned(
              right: 0,
              top: 0,
              child: Icon(Icons.mic_off, size: 16, color: Colors.redAccent),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final seats = _state.seatCount;
    return Scaffold(
      backgroundColor: const Color(0xFF12121A),
      body: Stack(
        children: [
          const Positioned.fill(child: RoomBackground()),
          SafeArea(
            child: Column(
              children: [
                Row(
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
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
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
                  Expanded(
                    child: GridView.count(
                      crossAxisCount: 3,
                      padding: const EdgeInsets.all(16),
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      children: List.generate(
                        seats,
                        (i) => _seatTile(context, i),
                      ),
                    ),
                  ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Text(
                          _audioNote.isNotEmpty
                              ? _audioNote
                              : (_state.seated
                                  ? widget.userName
                                  : 'Belum di kursi'),
                          style: const TextStyle(color: Colors.white70),
                        ),
                        const Spacer(),
                        if (_state.seated)
                          IconButton(
                            onPressed: _toggleMute,
                            icon: Icon(
                              _state.muted ? Icons.mic_off : Icons.mic,
                              color: _state.muted
                                  ? Colors.redAccent
                                  : const Color(0xFF29D3A2),
                            ),
                          ),
                        if (_state.seated)
                          TextButton(
                            onPressed: () async {
                              await _state.leaveSeat();
                              await _engine.setPublishing(false);
                            },
                            child: const Text('Turun'),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
