import 'dart:async';

import 'package:flutter/material.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/features/lucky_box/data/lucky_box_remote.dart';
import 'package:general/src/features/lucky_box/lucky_box_room_state.dart';
import 'package:general/src/features/lucky_box/lucky_box_strings.dart';

const String _boxIconAsset = 'lib/src/features/lucky_box/assets/icons/ic_lucky_bag_small.webp';

/// Ikon kantong koin kecil di sisi kanan voice room. Saat ada Lucky Box aktif, ikon tampil dengan badge jumlah
/// kotak; sekali ketuk langsung klaim kotak pertama dan koin acak sesuai keberuntungan masuk ke saldo.
class LuckyBoxRoomOverlay extends StatefulWidget {
  const LuckyBoxRoomOverlay({super.key, required this.roomId});

  final String roomId;

  @override
  State<LuckyBoxRoomOverlay> createState() => _LuckyBoxRoomOverlayState();
}

class _LuckyBoxRoomOverlayState extends State<LuckyBoxRoomOverlay> {
  LuckyBoxRemote get _remote => di<LuckyBoxRemote>();

  final Set<int> _claimed = <int>{};
  bool _picking = false;
  Timer? _tick;
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    LuckyBoxRoomState.instance.setActiveRoom(widget.roomId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshBoxes();
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (LuckyBoxRoomState.instance.boxesFor(widget.roomId).isNotEmpty) setState(() {});
    });
    _refresh = Timer.periodic(const Duration(seconds: 10), (_) => _refreshBoxes());
  }

  @override
  void didUpdateWidget(covariant LuckyBoxRoomOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.roomId != widget.roomId) {
      _claimed.clear();
      LuckyBoxRoomState.instance.clearRoom(oldWidget.roomId);
      LuckyBoxRoomState.instance.setActiveRoom(widget.roomId);
      _refreshBoxes();
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    _refresh?.cancel();
    LuckyBoxRoomState.instance.clearActiveRoom(widget.roomId);
    super.dispose();
  }

  Future<void> _refreshBoxes() async {
    if (!mounted) return;
    final roomId = widget.roomId;
    final reply = await _remote.roomExtraData(roomId);
    if (!mounted || !reply.ok || reply.data == null) return;
    final raw = reply.data!['boxes'];
    if (raw is List) {
      LuckyBoxRoomState.instance.setRoomBoxes(
        roomId,
        raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)),
      );
    }
  }

  List<Map<String, dynamic>> _activeBoxes(Map<String, List<Map<String, dynamic>>> rooms) {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final list = (rooms[widget.roomId] ?? const <Map<String, dynamic>>[])
        .where((box) => !_claimed.contains(LuckyBoxRoomState.asInt(box['id'])))
        .where((box) => LuckyBoxRoomState.isActive(box, now))
        .toList();
    list.sort((a, b) {
      final typeA = LuckyBoxRoomState.asInt(a['type']);
      final typeB = LuckyBoxRoomState.asInt(b['type']);
      if (typeA != typeB) return typeA.compareTo(typeB); // kotak Normal didahulukan
      return LuckyBoxRoomState.asInt(a['end_at']).compareTo(LuckyBoxRoomState.asInt(b['end_at']));
    });
    return list;
  }

  Future<void> _claimFirst(BuildContext context, List<Map<String, dynamic>> boxes) async {
    if (_picking || boxes.isEmpty) return;
    final box = boxes.first;
    final id = LuckyBoxRoomState.asInt(box['id']);
    if (id <= 0) return;

    setState(() => _picking = true);
    final reply = await _remote.pick(id);
    if (!mounted) return;
    setState(() => _picking = false);

    if (!reply.ok) {
      AppToast.error(context, reply.message.isEmpty ? LuckyBoxStrings.of('pick_failed') : reply.message);
      _refreshBoxes();
      return;
    }

    final type = reply.data?['type']?.toString() ?? 'normal';
    final coins = LuckyBoxRoomState.asInt(reply.data?['coins']);
    setState(() => _claimed.add(id));
    LuckyBoxRoomState.instance.removeBox(widget.roomId, id);
    AppToast.success(
      context,
      type == 'super'
          ? LuckyBoxStrings.of('joined')
          : LuckyBoxStrings.of('picked', {'coins': LuckyBoxStrings.coins(coins)}),
    );
    _refreshBoxes();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: 10,
      bottom: 250,
      child: ValueListenableBuilder<Map<String, List<Map<String, dynamic>>>>(
        valueListenable: LuckyBoxRoomState.instance.rooms,
        builder: (context, rooms, _) {
          final boxes = _activeBoxes(rooms);
          if (boxes.isEmpty) return const SizedBox.shrink();
          return Tooltip(
            message: LuckyBoxStrings.of('title'),
            child: GestureDetector(
              key: const ValueKey('lucky_box_bag_icon'),
              onTap: _picking ? null : () => _claimFirst(context, boxes),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: const Color(0xD91A1420),
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFFFFC107), width: 1.6),
                      boxShadow: const [
                        BoxShadow(color: Color(0x66000000), blurRadius: 10, offset: Offset(0, 4)),
                      ],
                    ),
                    child: Center(
                      child: _picking
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.2, color: Color(0xFFFFC107)),
                            )
                          : Image.asset(
                              _boxIconAsset,
                              width: 42,
                              height: 42,
                              errorBuilder: (_, __, ___) => const Icon(
                                Icons.monetization_on_rounded,
                                color: Color(0xFFFFC107),
                                size: 32,
                              ),
                            ),
                    ),
                  ),
                  Positioned(
                    top: -4,
                    right: -4,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 20),
                      height: 20,
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE53935),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white, width: 1.4),
                      ),
                      child: Text(
                        '${boxes.length}',
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
