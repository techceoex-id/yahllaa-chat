import 'dart:async';

import 'package:flutter/material.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/core/base/places.dart';
import 'package:general/src/features/lucky_box/data/lucky_box_remote.dart';
import 'package:general/src/features/lucky_box/lucky_box_room_state.dart';
import 'package:general/src/features/lucky_box/lucky_box_strings.dart';
import 'package:general/src/features/lucky_box/presentation/lucky_box_claim_notice.dart';

const String _boxIconAsset = 'lib/src/features/lucky_box/assets/icons/ic_lucky_bag_small.webp';
const String _redBagAsset = 'lib/src/features/lucky_box/assets/icons/ic_lucky_bag_red.webp';
const String _hallRoute = '/lucky-box/hall';

/// Ikon kantong koin kecil di sisi kanan voice room. Saat ada Lucky Box aktif, ikon tampil dengan badge jumlah
/// kotak; sekali ketuk langsung klaim kotak pertama, koin acak masuk ke saldo, lalu dialog Lucky Bag muncul.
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
      final readyA = LuckyBoxRoomState.isClaimable(a, now);
      final readyB = LuckyBoxRoomState.isClaimable(b, now);
      if (readyA != readyB) return readyA ? -1 : 1; // yang sudah bisa diklaim didahulukan
      if (!readyA) {
        final claimA = LuckyBoxRoomState.claimAtOf(a);
        final claimB = LuckyBoxRoomState.claimAtOf(b);
        if (claimA != claimB) return claimA.compareTo(claimB);
      }
      final typeA = LuckyBoxRoomState.asInt(a['type']);
      final typeB = LuckyBoxRoomState.asInt(b['type']);
      if (typeA != typeB) return typeA.compareTo(typeB); // kotak Normal didahulukan
      return LuckyBoxRoomState.asInt(a['end_at']).compareTo(LuckyBoxRoomState.asInt(b['end_at']));
    });
    return list;
  }

  int? _originVenueOf(Map<String, dynamic> box) {
    final raw = box['from_venue_id'] ?? box['venue_id'];
    if (raw is num) return raw.toInt();
    final text = raw?.toString() ?? '';
    if (text.isEmpty) return null;
    return int.tryParse(text);
  }

  Future<void> _claimFirst(BuildContext context, List<Map<String, dynamic>> boxes) async {
    if (_picking || boxes.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final claimable = boxes.where((b) => LuckyBoxRoomState.isClaimable(b, now)).toList();
    if (claimable.isEmpty) {
      AppToast.info(context, LuckyBoxStrings.of('not_ready'));
      return;
    }
    final box = claimable.first;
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
    final isBiggest = reply.data?['is_biggest'] == true;
    if (type != 'super' && coins > 0) {
      unawaited(Places.call('wallet.balance', {'op': 'adjust', 'coins': coins}).catchError((_) => null));
    }
    final boxData = reply.data?['box'] is Map
        ? Map<String, dynamic>.from(reply.data!['box'] as Map)
        : Map<String, dynamic>.from(box);
    final sender = boxData['sender'] is Map ? Map<String, dynamic>.from(boxData['sender'] as Map) : const <String, dynamic>{};
    final senderName = sender['name']?.toString() ?? '';
    final senderImage = sender['image_url']?.toString() ?? '';
    final originVenueId = _originVenueOf(boxData) ?? _originVenueOf(box);

    setState(() => _claimed.add(id));
    LuckyBoxRoomState.instance.removeBox(widget.roomId, id);
    if (type != 'super') {
      LuckyBoxClaimNotice.show(coins: coins, isBiggest: isBiggest);
    }

    await _showClaimDialog(
      context,
      senderName: senderName,
      senderImageUrl: senderImage,
      coins: coins,
      isSuper: type == 'super',
      isBiggest: isBiggest,
      originVenueId: originVenueId,
    );
    _refreshBoxes();
  }

  Future<void> _showClaimDialog(
    BuildContext context, {
    required String senderName,
    required String senderImageUrl,
    required int coins,
    required bool isSuper,
    required bool isBiggest,
    int? originVenueId,
  }) async {
    final title = isSuper ? LuckyBoxStrings.of('banner_super') : LuckyBoxStrings.of('claim_dialog_title');
    final message = isSuper
        ? LuckyBoxStrings.of('claim_dialog_joined', {'name': senderName})
        : LuckyBoxStrings.of('claim_dialog_won', {'coins': LuckyBoxStrings.coins(coins)});
    final initial = senderName.trim().isEmpty ? '?' : senderName.trim().substring(0, 1);

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: const Color(0xB3000000),
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24),
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFFFFE082), Color(0xFFB26A00), Color(0xFFFFD54F)]),
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [
                BoxShadow(color: Color(0x99000000), blurRadius: 24, offset: Offset(0, 8)),
              ],
            ),
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFB83E08), Color(0xFF7A2604)],
                ),
                borderRadius: BorderRadius.circular(19),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(
                        _redBagAsset,
                        width: 38,
                        height: 38,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.card_giftcard_rounded,
                          color: Color(0xFFFFE082),
                          size: 34,
                        ),
                      ),
                      const SizedBox(width: 6),
                      ShaderMask(
                        shaderCallback: (bounds) => const LinearGradient(
                          colors: [Color(0xFFFFF59D), Color(0xFFFFB300)],
                        ).createShader(bounds),
                        child: Text(
                          title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            fontStyle: FontStyle.italic,
                            letterSpacing: 0.6,
                            shadows: [Shadow(color: Color(0x99000000), blurRadius: 6, offset: Offset(0, 2))],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  CircleAvatar(
                    radius: 38,
                    backgroundColor: const Color(0xFF0B5E46),
                    backgroundImage: senderImageUrl.isNotEmpty ? NetworkImage(senderImageUrl) : null,
                    child: senderImageUrl.isEmpty
                        ? Text(initial, style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800))
                        : null,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    LuckyBoxStrings.of('claim_dialog_from', {'name': senderName}),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFFFE082),
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      height: 1.5,
                    ),
                  ),
                  if (!isSuper && isBiggest) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFD54F),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        LuckyBoxStrings.of('biggest_badge'),
                        style: const TextStyle(color: Color(0xFF4A2500), fontSize: 12, fontWeight: FontWeight.w900),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  GestureDetector(
                    key: const ValueKey('lucky_box_claim_thanks'),
                    onTap: () => Navigator.of(dialogContext).pop(),
                    child: Container(
                      height: 46,
                      width: 200,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFFFFE082), Color(0xFFFFA000)]),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Colors.white, width: 1.5),
                        boxShadow: const [
                          BoxShadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 3)),
                        ],
                      ),
                      child: Text(
                        LuckyBoxStrings.of('claim_dialog_thanks'),
                        style: const TextStyle(color: Color(0xFF4A2500), fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () {
                      Navigator.of(dialogContext).pop();
                      if (!mounted) return;
                      if (originVenueId != null && originVenueId > 0) {
                        Navigator.of(context).pushNamed(_hallRoute, arguments: {'venue_id': originVenueId.toString()});
                      } else {
                        Navigator.of(context).pushNamed(_hallRoute);
                      }
                    },
                    child: Text(
                      LuckyBoxStrings.of('claim_dialog_more'),
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, List<Map<String, dynamic>>>>(
      valueListenable: LuckyBoxRoomState.instance.rooms,
      builder: (context, rooms, _) {
        final boxes = _activeBoxes(rooms);
        if (boxes.isEmpty) return const SizedBox.shrink();
        final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        final displayBox = boxes.first;
        final claimAt = LuckyBoxRoomState.claimAtOf(displayBox);
        final locked = claimAt > now;
        final endAt = LuckyBoxRoomState.asInt(displayBox['end_at']);
        final remaining = locked ? claimAt - now : (endAt > 0 ? endAt - now : 0);
        return Tooltip(
          message: LuckyBoxStrings.of('title'),
          child: GestureDetector(
            key: const ValueKey('lucky_box_bag_icon'),
            onTap: _picking ? null : () => _claimFirst(context, boxes),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Opacity(
                  opacity: locked ? 0.7 : 1,
                  child: Container(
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
                ),
                Positioned(
                  top: -27,
                  left: -20,
                  right: -20,
                  child: Center(
                    child: Container(
                      key: const ValueKey('lucky_box_icon_timer'),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: locked ? const Color(0xE6B71C1C) : const Color(0xE61B5E20),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white, width: 1),
                      ),
                      child: Text(
                        LuckyBoxStrings.shortClock(remaining),
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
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
    );
  }
}
