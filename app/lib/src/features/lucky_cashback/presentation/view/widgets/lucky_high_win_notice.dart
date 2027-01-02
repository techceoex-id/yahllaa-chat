import 'package:flutter/material.dart';
import 'package:general/src/features/lucky_cashback/domain/lucky_cashback_outcome.dart';
import 'package:general/src/features/lucky_cashback/lucky_cashback_strings.dart';
import 'package:general/src/features/lucky_cashback/presentation/view/widgets/lucky_parts.dart';

/// The notice under the chat: a lucky send that hit x50 or more is announced in the typing area, in the same shape the add-on
/// announces a finished combo with (who, the multiplier, what the round paid, and the send it came from).
///
/// It sits above the input bar, takes no touch (the room under it stays usable), and leaves on its own. The controller decides
/// when it shows ([LuckyCashbackController.noticeMultiplier]); this only draws the round it is handed.
class LuckyHighWinNotice extends StatelessWidget {
  const LuckyHighWinNotice({super.key, required this.outcome});

  final LuckyCashbackOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final o = outcome;
    final line = LuckyCashbackStrings.of('total_won_line', {
      'coins': LuckyCashbackStrings.coins(o.totalWin),
      'count': '${o.units}',
      'cost': LuckyCashbackStrings.coins(o.cost),
    });
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Material(
          color: Colors.transparent,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 420),
            padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: const LinearGradient(
                colors: [Color(0xF2291A04), Color(0xF2120C02)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              border: Border.all(color: const Color(0xFFFFD86B), width: 1.2),
              boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 10, offset: Offset(0, 3))],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                LuckyAvatar(image: o.sender.image, name: o.sender.name, size: 34, borderWidth: 1.5),
                const SizedBox(width: 9),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              o.sender.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFFFFD86B),
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          LuckyOutlinedText('x${o.multiplier}', size: 19, edgeWidth: 2.5, italic: true),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        line,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 11, height: 1.25),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
