import 'package:flutter/material.dart';
import 'package:general/src/core/app.dart' show NavObserver;
import 'package:general/src/components/utd_stream/viewer_effects.dart';
import 'package:general/src/core/base/places.dart';
import 'package:general/src/features/lucky_cashback/domain/lucky_cashback_outcome.dart';
import 'package:general/src/features/lucky_cashback/presentation/lucky_cashback_controller.dart';
import 'package:general/src/features/lucky_cashback/presentation/view/widgets/lucky_combo_strip.dart';
import 'package:general/src/features/lucky_cashback/presentation/view/widgets/lucky_high_win_notice.dart';
import 'package:general/src/features/lucky_cashback/presentation/view/widgets/lucky_win_banner.dart';
import 'package:general/src/features/lucky_cashback/presentation/view/widgets/lucky_win_orb.dart';

/// The layer the lucky cashback draws over a place: the banner at the top, the ball in the middle and the combo strip above the
/// chat. It takes no touch (the place under it stays usable) and draws nothing while nobody is winning.
///
/// Put it at the top of the place's Stack (`Positioned.fill`), or let the module's strip slot do it.
class LuckyCashbackOverlay extends StatelessWidget {
  const LuckyCashbackOverlay({super.key, required this.controller});

  final LuckyCashbackController controller;

  @override
  Widget build(BuildContext context) {
    // Redraws on every route change; while a game plays or the room is minimized nothing of it is drawn (it keeps no state to resume).
    return ValueListenableBuilder<String?>(
      valueListenable: NavObserver.currentRoute,
      builder: (context, _, __) => ListenableBuilder(
        listenable: Listenable.merge([
          controller.muteTick,
          controller.comboTick,
          Places.read<Listenable Function()>('games.launch', 'gameTicker')?.call() ?? controller.muteTick,
          Places.read<Listenable Function()>('room.stage', 'stateTicker')?.call() ?? controller.muteTick,
        ]),
        builder: (context, _) {
          // only on the room's own screen: a game over it, a minimized room, or any other screen outside the room draws nothing
          // The sender's own combo keeps the layer up while the gift sheet (a route over the room) is open: the room is still behind
          // it, and the strip/banner must show beside "Keep giving", not only after the sheet closes.
          final onStage = Places.flag('room.stage', 'onStageRoute') || controller.comboOpen;
          if (Places.flag('games.launch', 'gameOpen') ||
              Places.flag('room.stage', 'minimized') ||
              !onStage) {
            controller.clear();
            return const SizedBox.shrink();
          }
          return _layer(context);
        },
      ),
    );
  }

  Widget _layer(BuildContext context) {
    final media = MediaQuery.of(context);
    // The viewer's "Block gift's effects" switch covers the khasbck layer too (owner 2027-01-02): with it off nothing of the
    // win banner, the multiplier ball or the combo strip is drawn. The x50 notice in the typing area is NOT a gift animation,
    // it stays so a big win is still readable.
    final showEffects = ViewerEffects.showGift();
    return IgnorePointer(
      child: Stack(
        children: [
          Positioned(
            top: media.padding.top + 48,
            left: 12,
            right: 12,
            child: ValueListenableBuilder<LuckyCashbackOutcome?>(
              valueListenable: controller.banner,
              builder: (_, outcome, __) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: outcome == null || !showEffects
                    ? const SizedBox.shrink()
                    : LuckyWinBanner(key: ValueKey('banner_${outcome.roundId}'), outcome: outcome),
              ),
            ),
          ),
          Align(
            alignment: const Alignment(0, -0.12),
            child: ValueListenableBuilder<LuckyCashbackOutcome?>(
              valueListenable: controller.ball,
              builder: (_, outcome, __) => outcome == null || !showEffects
                  ? const SizedBox.shrink()
                  : LuckyWinOrb(key: ValueKey('ball_${outcome.roundId}'), outcome: outcome, onDone: controller.ballDone),
            ),
          ),
          // Up to three rows, the first sender on top and the next ones under them (UTD's way): each is its own sender's strip,
          // refreshed by their rounds, leaving when they stop.
          Positioned(
            left: 8,
            right: 8,
            bottom: media.size.height * 0.36,
            child: ValueListenableBuilder<List<LuckyCashbackOutcome>>(
              valueListenable: controller.strips,
              builder: (_, rows, __) => !showEffects
                  ? const SizedBox.shrink()
                  : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final outcome in rows)
                    Padding(
                      key: ValueKey('strip_row_${outcome.sender.id}'),
                      padding: const EdgeInsets.only(top: 6),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: LuckyComboStrip(outcome: outcome),
                      ),
                    ),
                ],
              ),
            ),
          ),
          // The notice in the typing area: a round of x50 or more, in the shape the add-on
          // announces a finished combo with, just above the input bar.
          Positioned(
            left: 0,
            right: 0,
            bottom: media.padding.bottom + 62,
            child: ValueListenableBuilder<LuckyCashbackOutcome?>(
              valueListenable: controller.notice,
              builder: (_, outcome, __) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(begin: const Offset(0, 0.25), end: Offset.zero).animate(animation),
                    child: child,
                  ),
                ),
                child: outcome == null
                    ? const SizedBox.shrink()
                    : LuckyHighWinNotice(key: ValueKey('high_win_${outcome.roundId}'), outcome: outcome),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
