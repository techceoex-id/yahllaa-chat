import 'package:flutter/material.dart';
import 'package:general/src/features/lucky_cashback/domain/lucky_cashback_outcome.dart';
import 'package:general/src/features/lucky_cashback/lucky_cashback_strings.dart';
import 'package:general/src/features/lucky_cashback/presentation/view/widgets/lucky_parts.dart';

/// The strip above the chat while somebody is on a lucky combo: their photo and name, the gift with the combo count ("x3"), and
/// what the last send gave back ("+15000"). The count bumps each time it grows.
///
/// The pill is drawn as a rounded 3D slab: a deep base, a gloss along its top edge and a soft shadow under it, with no outline and
/// no line at the bottom. The photo sits clear of the rounded end, so it is never clipped.
class LuckyComboStrip extends StatelessWidget {
  const LuckyComboStrip({super.key, required this.outcome});

  final LuckyCashbackOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final o = outcome;
    const radius = 31.0;
    return Container(
      height: 62,
      padding: const EdgeInsets.only(left: 12, right: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        // four stops: a lit crown, the body, the shaded base, the dark underside
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFE58C3C), Color(0xFFBE5A1D), Color(0xFF7E340F), Color(0xFF471905)],
          stops: [0, 0.36, 0.72, 1],
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x88000000), blurRadius: 18, offset: Offset(0, 9), spreadRadius: -4),
          BoxShadow(color: Color(0x55FFC46B), blurRadius: 14, offset: Offset(0, -3), spreadRadius: -6),
        ],
      ),
      child: Stack(
        children: [
          // the gloss along the top edge: this is what makes it look like a solid slab
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white.withAlpha(96), Colors.white.withAlpha(0)],
                    stops: const [0, 0.55],
                  ),
                ),
              ),
            ),
          ),
          // the shade that collects at the bottom, so the slab reads as thick
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black.withAlpha(84), Colors.black.withAlpha(0)],
                    stops: const [0, 0.42],
                  ),
                ),
              ),
            ),
          ),
          // a narrow embossed highlight across the crown
          Positioned(
            left: 20,
            right: 20,
            top: 5,
            height: 9,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9),
                  gradient: LinearGradient(
                    colors: [Colors.white.withAlpha(0), Colors.white.withAlpha(74), Colors.white.withAlpha(0)],
                  ),
                ),
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: Colors.black.withAlpha(90), blurRadius: 8, offset: const Offset(0, 3), spreadRadius: -1),
                  ],
                ),
                child: LuckyAvatar(image: o.sender.image, name: o.sender.name, size: 48, borderWidth: 2.5),
              ),
              const SizedBox(width: 9),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 96),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      o.sender.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      o.giftName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Color(0xFFFFE9A8), fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (o.giftImage.isNotEmpty)
                Image.network(o.giftImage, width: 38, height: 38, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox(width: 38)),
              const SizedBox(width: 4),
              // a new key per count: the number pops again every time the combo grows
              TweenAnimationBuilder<double>(
                key: ValueKey('combo_${o.comboId}_${o.combo.count}'),
                tween: Tween(begin: 1.6, end: 1),
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
                child: LuckyOutlinedText('x${o.combo.count}', size: 24, edgeWidth: 3, italic: true),
              ),
              if (o.totalWin > 0) ...[
              const SizedBox(width: 8),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFFF65142), Color(0xFFAE140D), Color(0xFF6E0805)],
                        stops: [0, 0.5, 1],
                      ),
                      borderRadius: BorderRadius.circular(9),
                      boxShadow: const [
                        BoxShadow(color: Color(0x66000000), blurRadius: 9, offset: Offset(0, 4), spreadRadius: -2),
                        BoxShadow(color: Color(0x44FFB4A8), blurRadius: 6, offset: Offset(0, -1), spreadRadius: -2),
                      ],
                    ),
                    child: LuckyOutlinedText('+${LuckyCashbackStrings.coins(o.totalWin)}', size: 18, edgeWidth: 2.5, italic: true),
                  ),
                  const Positioned(right: -6, bottom: -9, child: LuckyProTag(scale: 0.9)),
                ],
              ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// The chat line of a finished combo: "Won 6275000 in total by sending 1x125000 coins". A place puts it in its own chat list.
class LuckyWinLine extends StatelessWidget {
  const LuckyWinLine({super.key, required this.outcome});

  final LuckyCashbackOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final o = outcome;
    final text = LuckyCashbackStrings.of('total_won_line', {
      'coins': '\u0001',
      'count': '${o.combo.count}',
      'cost': LuckyCashbackStrings.coins(o.combo.count == 0 ? 0 : o.combo.cost ~/ o.combo.count),
    }).split('\u0001');
    const style = TextStyle(color: Colors.white, fontSize: 14, height: 1.3);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(color: const Color(0x66301A4D), borderRadius: BorderRadius.circular(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              LuckyAvatar(image: o.sender.image, name: o.sender.name, size: 22, borderWidth: 1),
              const SizedBox(width: 6),
              Flexible(
                child: Text(o.sender.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: style.copyWith(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: text.first),
              const WidgetSpan(alignment: PlaceholderAlignment.middle, child: LuckyCoin(size: 14)),
              TextSpan(text: LuckyCashbackStrings.coins(o.combo.win), style: const TextStyle(color: Color(0xFFFFC21A), fontWeight: FontWeight.w700)),
              if (text.length > 1) TextSpan(text: text.last, style: const TextStyle(color: Color(0xFFFFE9A8))),
            ]),
            style: style,
          ),
          const SizedBox(height: 4),
          const LuckyProTag(scale: 0.9),
        ],
      ),
    );
  }
}
