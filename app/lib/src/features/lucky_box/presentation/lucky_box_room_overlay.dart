import 'dart:async';

import 'package:flutter/material.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/features/lucky_box/data/lucky_box_remote.dart';
import 'package:general/src/features/lucky_box/lucky_box_room_state.dart';
import 'package:general/src/features/lucky_box/lucky_box_strings.dart';

const String _boxIconAsset = 'lib/src/features/lucky_box/assets/icons/ic_lucky_bag_small.webp';

/// Kotak Lucky Box yang tampil langsung di dalam voice room: jumlah koin, koin yang didapat per penangkap,
/// sisa waktu dan tombol klaim (`Tangkap` untuk Normal, `Ikut Daftar` untuk Super).
class LuckyBoxRoomOverlay extends StatefulWidget {
  const LuckyBoxRoomOverlay({super.key, required this.roomId});

  final String roomId;

  @override
  State<LuckyBoxRoomOverlay> createState() => _LuckyBoxRoomOverlayState();
}

class _LuckyBoxRoomOverlayState extends State<LuckyBoxRoomOverlay> {
  LuckyBoxRemote get _remote => di<LuckyBoxRemote>();

  final Set<int> _picking = <int>{};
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

  Future<void> _pick(BuildContext context, Map<String, dynamic> box) async {
    final id = LuckyBoxRoomState.asInt(box['id']);
    if (id <= 0 || _picking.contains(id)) return;
    setState(() => _picking.add(id));

    final reply = await _remote.pick(id);
    if (!mounted) return;
    setState(() => _picking.remove(id));

    if (!reply.ok) {
      AppToast.error(context, reply.message.isEmpty ? LuckyBoxStrings.of('pick_failed') : reply.message);
      _refreshBoxes();
      return;
    }

    final type = reply.data?['type']?.toString() ?? 'normal';
    final coins = LuckyBoxRoomState.asInt(reply.data?['coins']);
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
      left: 8,
      bottom: 92,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 236),
        child: ValueListenableBuilder<Map<String, List<Map<String, dynamic>>>>(
          valueListenable: LuckyBoxRoomState.instance.rooms,
          builder: (context, rooms, _) {
            final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
            final boxes = (rooms[widget.roomId] ?? const <Map<String, dynamic>>[])
                .where((box) => LuckyBoxRoomState.isActive(box, now))
                .take(2)
                .toList();
            if (boxes.isEmpty) return const SizedBox.shrink();
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final box in boxes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: _buildCard(context, box, now),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildCard(BuildContext context, Map<String, dynamic> box, int now) {
    final id = LuckyBoxRoomState.asInt(box['id']);
    final isSuper = LuckyBoxRoomState.asInt(box['type']) == 1;
    final coins = LuckyBoxRoomState.asInt(box['coins']);
    final usersNumRaw = LuckyBoxRoomState.asInt(box['users_num'], 1);
    final usersNum = usersNumRaw > 0 ? usersNumRaw : 1;
    final share = LuckyBoxRoomState.asInt(box['share']);
    final per = share > 0 ? share : (isSuper ? 0 : coins ~/ usersNum);
    final used = LuckyBoxRoomState.asInt(box['used_num']);
    final left = LuckyBoxRoomState.asInt(box['not_used_num'], usersNum);
    final endAt = LuckyBoxRoomState.asInt(box['end_at']);
    final diff = endAt > 0 ? endAt - now : 0;
    final remaining = diff > 0 ? diff : 0;
    final expired = endAt > 0 && endAt <= now;
    final sender = box['sender'] is Map ? Map<String, dynamic>.from(box['sender'] as Map) : const <String, dynamic>{};
    final senderId = sender['id']?.toString() ?? '';
    final myId = MyDataModel.getInstance().id.toString();
    final isOwner = senderId.isNotEmpty && senderId == myId;
    final picking = _picking.contains(id);
    final canPick = !expired && !isOwner && !picking && left > 0;
    final title = isSuper ? LuckyBoxStrings.of('super') : LuckyBoxStrings.of('normal');
    final actionLabel = isSuper
        ? LuckyBoxStrings.of('join_super')
        : LuckyBoxStrings.of('catch', {'coins': LuckyBoxStrings.coins(per)});

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xE6201A14),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSuper ? const Color(0xFFFFC107) : const Color(0xFFFF8A00),
          width: 1.2,
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x66000000), blurRadius: 10, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Image.asset(
                _boxIconAsset,
                width: 38,
                height: 38,
                errorBuilder: (_, __, ___) => Icon(Icons.card_giftcard, color: Colors.orange.shade300, size: 34),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'Lucky Box',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: isSuper ? const Color(0xFF7E57C2) : const Color(0xFFFF8A00),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            title,
                            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${LuckyBoxStrings.coins(coins)} ${LuckyBoxStrings.of('coins')}',
                      style: const TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    if (!isSuper && per > 0)
                      Text(
                        LuckyBoxStrings.of('share_each', {'coins': LuckyBoxStrings.coins(per)}),
                        style: const TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                    Text(
                      '${LuckyBoxStrings.of('ends_in', {'time': LuckyBoxStrings.duration(remaining)})} · '
                      '${LuckyBoxStrings.of('catchers', {'used': '$used', 'total': '$usersNum'})}',
                      style: const TextStyle(color: Colors.white60, fontSize: 10),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (isOwner)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(10)),
              child: Text(
                LuckyBoxStrings.of('your_box'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600),
              ),
            )
          else
            SizedBox(
              height: 32,
              child: FilledButton(
                onPressed: canPick ? () => _pick(context, box) : null,
                style: FilledButton.styleFrom(
                  backgroundColor: isSuper ? const Color(0xFF7E57C2) : const Color(0xFFFF8A00),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
                child: picking
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(actionLabel),
              ),
            ),
        ],
      ),
    );
  }
}
