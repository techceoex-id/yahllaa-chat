import 'package:flutter/material.dart';
import 'package:general/src/features/lucky_box/lucky_box_room_state.dart';
import 'package:general/src/features/lucky_box/lucky_box_strings.dart';

/// Dialog daftar pengklaim satu Lucky Box: nama, avatar, koin yang didapat, dan penanda pembagian terbesar.
Future<void> showLuckyBoxPicksDialog(
  BuildContext context,
  Map<String, dynamic> box, {
  int? highlightUserId,
}) {
  final rawPicks = box['picks'];
  final picks = rawPicks is List
      ? rawPicks.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : <Map<String, dynamic>>[];
  final type = LuckyBoxRoomState.asInt(box['type']);
  final isSuper = type == 1;
  final coins = LuckyBoxRoomState.asInt(box['coins']);
  final used = LuckyBoxRoomState.asInt(box['used_num']);
  final total = LuckyBoxRoomState.asInt(box['users_num']);
  final sender = box['sender'] is Map ? Map<String, dynamic>.from(box['sender'] as Map) : const <String, dynamic>{};
  final senderName = sender['name']?.toString() ?? '';

  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) {
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20),
        child: Container(
          constraints: const BoxConstraints(maxHeight: 560),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFFFE082), Color(0xFFB26A00), Color(0xFFFFD54F)]),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            decoration: BoxDecoration(
              color: const Color(0xFF7A2604),
              borderRadius: BorderRadius.circular(19),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.card_giftcard_rounded, color: Color(0xFFFFE082), size: 24),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        LuckyBoxStrings.of('picks_title'),
                        style: const TextStyle(color: Color(0xFFFFE082), fontSize: 18, fontWeight: FontWeight.w900),
                      ),
                    ),
                    Text(
                      '${isSuper ? LuckyBoxStrings.of('super') : LuckyBoxStrings.of('normal')} · ${LuckyBoxStrings.coins(coins)}',
                      style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                if (senderName.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    LuckyBoxStrings.of('claim_dialog_from', {'name': senderName}),
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  LuckyBoxStrings.of('catchers', {'used': '$used', 'total': '$total'}),
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
                const SizedBox(height: 10),
                if (picks.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Text(
                        LuckyBoxStrings.of('no_picks'),
                        style: const TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: picks.length,
                      separatorBuilder: (_, __) => const Divider(color: Color(0x33FFFFFF), height: 1),
                      itemBuilder: (_, index) {
                        final pick = picks[index];
                        final userId = LuckyBoxRoomState.asInt(pick['user_id']);
                        final name = pick['name']?.toString() ?? '';
                        final imageUrl = pick['image_url']?.toString() ?? '';
                        final got = LuckyBoxRoomState.asInt(pick['coins']);
                        final isWinner = pick['is_winner'] == true;
                        final isBiggest = pick['is_biggest'] == true;
                        final isMe = highlightUserId != null && userId == highlightUserId;
                        final initial = name.trim().isEmpty ? '?' : name.trim().substring(0, 1);
                        final subtitle = got > 0
                            ? LuckyBoxStrings.of('won', {'coins': LuckyBoxStrings.coins(got)})
                            : (isSuper && !isWinner
                                ? LuckyBoxStrings.of('waiting_draw')
                                : LuckyBoxStrings.of('not_won'));
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: const Color(0xFF0B5E46),
                                backgroundImage: imageUrl.isNotEmpty ? NetworkImage(imageUrl) : null,
                                child: imageUrl.isEmpty
                                    ? Text(initial, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))
                                    : null,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            name.isEmpty ? '-' : name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800),
                                          ),
                                        ),
                                        if (isMe) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFFD54F),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              LuckyBoxStrings.of('you'),
                                              style: const TextStyle(color: Color(0xFF4A2500), fontSize: 9, fontWeight: FontWeight.w900),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      subtitle,
                                      style: TextStyle(
                                        color: got > 0 ? const Color(0xFFFFE082) : Colors.white60,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (isBiggest)
                                Container(
                                  margin: const EdgeInsets.only(left: 6),
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFD54F),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    LuckyBoxStrings.of('biggest_badge'),
                                    style: const TextStyle(color: Color(0xFF4A2500), fontSize: 9, fontWeight: FontWeight.w900),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: () => Navigator.of(dialogContext).pop(),
                  child: Container(
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFFFFE082), Color(0xFFFFA000)]),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Text(
                      LuckyBoxStrings.of('close'),
                      style: const TextStyle(color: Color(0xFF4A2500), fontSize: 14, fontWeight: FontWeight.w900),
                    ),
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
