import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:general/src/core/utils/permission_request.dart';
import 'package:general/src/core/network/api_client.dart';
import 'package:general/src/features/room/agora/agora_room_engine.dart';

/// Layar room suara berbasis Agora. Menggantikan pintu masuk UTD Stream
/// sehingga error "Can't connect to the audio right now" tidak muncul lagi.
/// Semua otoritas (kursi, mute, kick, admin) dilayani Modules/AgoraRoom.
class AgoraRoomScreen extends StatefulWidget {
  const AgoraRoomScreen({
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
  State<AgoraRoomScreen> createState() => _AgoraRoomScreenState();
}

class _AgoraRoomScreenState extends State<AgoraRoomScreen> {
  final ApiClient _client = ApiClient();
  final AgoraRoomEngine _engine = AgoraRoomEngine();

  Map<String, dynamic> _state = <String, dynamic>{};
  List<Map<String, dynamic>> _seats = <Map<String, dynamic>>[];
  List<int> _admins = <int>[];

  bool _connecting = true;
  bool _seated = false;
  bool _muted = false;
  bool _owner = false;
  bool _admin = false;
  int _seatCount = 9;
  String? _error;
  Map<String, dynamic>? _rtc;
  String _audioNote = '';

  @override
  void initState() {
    super.initState();
    _join();
  }

  @override
  void dispose() {
    _engine.leave();
    super.dispose();
  }

  Map<String, dynamic> _unwrap(dynamic body) {
    if (body is Map && body['data'] is Map) {
      return Map<String, dynamic>.from(body['data'] as Map);
    }
    return <String, dynamic>{};
  }

  /// Alamat dasar app bisa berakhiran /api atau tidak, jadi keduanya dicoba
  /// sekali lalu yang berhasil diingat.
  static String _prefix = '';

  String _base(String prefix) =>
      prefix.isEmpty ? 'agora-room/${widget.roomId}' : '$prefix/agora-room/${widget.roomId}';

  void _apply(Map<String, dynamic> data) {
    if (!mounted || data.isEmpty) return;
    final room = data['room'];
    final me = data['me'];
    final seats = data['seats'];
    final admins = data['admins'];
    setState(() {
      _state = data;
      if (room is Map) {
        _seatCount = (room['seats'] as num?)?.toInt() ?? _seatCount;
      }
      if (me is Map) {
        _seated = me['seated'] == true;
        _owner = me['owner'] == true;
        _admin = me['admin'] == true;
      }
      if (seats is List) {
        _seats = seats.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        for (final s in _seats) {
          if (s['user_id'] == widget.userId) _muted = s['muted'] == true;
        }
      }
      if (admins is List) {
        _admins = admins.whereType<num>().map((e) => e.toInt()).toList();
      }
    });
  }

  /// Satu pintu permintaan app (token, bahasa, perangkat, penangan 401),
  /// sekaligus mengembalikan pesan galat asli supaya mudah didiagnosis.
  Future<Map<String, dynamic>> _post(String suffix,
      [Map<String, dynamic>? body]) async {
    // Alamat absolut ke host API, supaya tidak bergantung pada bentuk base URL
    // app. Dua bentuk relatif tetap dicoba sebagai cadangan.
    const host = 'https://api.yahllaachat.my.id/api/agora-room';
    final candidates = <String>[
      '$host/${widget.roomId}$suffix',
      'api/agora-room/${widget.roomId}$suffix',
      'agora-room/${widget.roomId}$suffix',
    ];
    Object? err;
    for (final prefix in candidates) {
      final result = await _client.post(prefix,
          data: body ?? const <String, dynamic>{});
      Map<String, dynamic>? out;
      result.fold((l) => err = l, (r) => out = _unwrap(r.data));
      if (out != null) {
        _prefix = prefix;
        return out ?? <String, dynamic>{};
      }
    }
    throw Exception('$err');
  }

  Future<void> _join() async {
    try {
      final data = await _post('/join');
      _apply(data);
      final rtc = data['rtc'];
      if (rtc is Map) {
        _rtc = Map<String, dynamic>.from(rtc);
      }
      if (mounted) setState(() => _connecting = false);
    } catch (e) {
      if (mounted) setState(() {
        _connecting = false;
        _error = 'Gagal menyambung ke room.\n$e';
      });
    }
  }

  Future<void> _send(String suffix, [Map<String, dynamic>? body]) async {
    try {
      _apply(await _post(suffix, body));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Aksi gagal, coba lagi.')),
        );
      }
    }
  }

  Future<void> _takeSeat(int position) async {
    await _send('/seat/take', {'position': position});
    if (_engine.ready) {
      try {
        await _engine.setPublishing(true);
      } catch (_) {}
    } else {
      await _startAudio(publish: true);
    }
  }

  /// Audio baru dinyalakan saat duduk, bukan saat masuk room. Masuk room
  /// tidak boleh menyentuh mesin native sama sekali.
  Future<void> _startAudio({bool publish = false}) async {
    final rtc = _rtc;
    if (rtc == null || _engine.ready) return;
    final mic = await PermissionRequest.ask(Permission.microphone);
    if (!mic.isGranted) {
      if (mounted) setState(() => _audioNote = 'Izin mikrofon ditolak.');
      return;
    }
    try {
      await _engine.start(
        appId: '${rtc['app_id']}',
        channel: '${rtc['channel']}',
        token: '${rtc['token']}',
        uid: widget.userId,
        publish: publish,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Audio gagal: $e')),
        );
      }
    }
  }

  Future<void> _leaveSeat() async {
    await _send('/seat/leave');
    try {
      await _engine.leave();
    } catch (_) {}
  }

  Future<void> _toggleMute() async {
    final next = !_muted;
    setState(() => _muted = next);
    await _engine.setMuted(next);
    await _send('/seat/mute', {'user_id': widget.userId, 'muted': next});
  }

  Map<String, dynamic>? _seatAt(int position) {
    for (final s in _seats) {
      if ((s['position'] as num?)?.toInt() == position) return s;
    }
    return null;
  }

  Future<void> _openSeat(int position) async {
    final seat = _seatAt(position);
    if (seat == null) {
      await _takeSeat(position);
      return;
    }
    final targetId = (seat['user_id'] as num?)?.toInt() ?? 0;
    if (targetId == widget.userId) {
      await _leaveSeat();
      return;
    }
    if (!_owner && !_admin) return;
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
            ListTile(
              leading: const Icon(Icons.shield_outlined),
              title: Text(_admins.contains(targetId) ? 'Cabut admin' : 'Jadikan admin'),
              onTap: () => Navigator.pop(ctx, 'admin'),
            ),
          ],
        ),
      ),
    );
    if (action == 'mute') {
      await _send('/seat/mute', {'user_id': targetId, 'muted': seat['muted'] != true});
    } else if (action == 'kick') {
      await _send('/member/kick', {'user_id': targetId, 'seconds': 600});
    } else if (action == 'admin') {
      if (_admins.contains(targetId)) {
        await _send('/admin/remove', {'user_id': targetId});
      } else {
        await _send('/admin/add', {'user_id': targetId});
      }
    }
  }

  Widget _seatTile(int position) {
    final seat = _seatAt(position);
    final occupied = seat != null;
    final isMine = occupied && (seat['user_id'] as num?)?.toInt() == widget.userId;
    final muted = occupied && seat['muted'] == true;
    return GestureDetector(
      onTap: () => _openSeat(position),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: occupied ? const Color(0xFF2A2A3A) : Colors.white10,
          border: Border.all(
            color: isMine ? const Color(0xFF29D3A2) : Colors.white24,
            width: isMine ? 2 : 1,
          ),
        ),
        alignment: Alignment.center,
        child: occupied
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(muted ? Icons.mic_off : Icons.mic,
                      size: 18, color: muted ? Colors.redAccent : Colors.white70),
                  const SizedBox(height: 2),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      '${seat['name'] ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 9, color: Colors.white70),
                    ),
                  ),
                ],
              )
            : Text('$position',
                style: const TextStyle(fontSize: 12, color: Colors.white38)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF12121A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF12121A),
        foregroundColor: Colors.white,
        title: Text(widget.roomTitle ?? 'Room ${widget.roomId}'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () {
            _engine.leave();
            widget.onExit?.call();
          },
        ),
      ),
      body: _connecting
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: () {
                            setState(() {
                              _connecting = true;
                              _error = null;
                            });
                            _join();
                          },
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    Expanded(
                      child: GridView.count(
                        crossAxisCount: 3,
                        padding: const EdgeInsets.all(16),
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        children: List.generate(_seatCount, (i) => _seatTile(i + 1)),
                      ),
                    ),
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        child: Row(
                          children: [
                            Text(
                              _audioNote.isEmpty
                                  ? (_seated ? widget.userName : 'Belum di kursi')
                                  : _audioNote,
                              style: const TextStyle(color: Colors.white70),
                            ),
                            const Spacer(),
                            if (!_engine.ready)
                              TextButton(
                                onPressed: () => _startAudio(),
                                child: const Text('Nyalakan suara'),
                              ),
                            if (_seated)
                              IconButton(
                                onPressed: _toggleMute,
                                icon: Icon(
                                  _muted ? Icons.mic_off : Icons.mic,
                                  color: _muted ? Colors.redAccent : const Color(0xFF29D3A2),
                                ),
                              ),
                            if (_seated)
                              TextButton(
                                onPressed: _leaveSeat,
                                child: const Text('Turun'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}
