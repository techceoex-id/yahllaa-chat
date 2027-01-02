import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:general/src/core/base/places.dart';
import 'package:general/src/features/lucky_cashback/domain/lucky_cashback_combo.dart';
import 'package:general/src/features/lucky_cashback/domain/lucky_cashback_config.dart';
import 'package:general/src/features/lucky_cashback/domain/lucky_cashback_outcome.dart';
import 'package:general/src/features/lucky_cashback/domain/lucky_cashback_queue.dart';
import 'package:general/src/features/lucky_gift/presentation/lucky_fly.dart';

/// One lucky send as it goes to the server.
class LuckyCashbackRequest {
  const LuckyCashbackRequest({
    required this.place,
    required this.placeId,
    required this.giftId,
    required this.recipientIds,
    required this.units,
    required this.nonce,
    required this.comboId,
  });

  final String place;
  final String placeId;
  final String giftId;
  final List<String> recipientIds;
  final int units;
  final String nonce;
  final String comboId;
}

/// What came back: the round, or why there is none. [insufficient] = the sender's coins do not cover the send.
class LuckyCashbackReply {
  const LuckyCashbackReply.done(LuckyCashbackOutcome this.outcome)
      : error = null,
        insufficient = false;

  const LuckyCashbackReply.failed(String this.error, {this.insufficient = false}) : outcome = null;

  final LuckyCashbackOutcome? outcome;
  final String? error;
  final bool insufficient;
}

typedef LuckyCashbackSender = Future<LuckyCashbackReply> Function(LuckyCashbackRequest request);

/// What the sender picked when the combo started: it stays the same for the whole combo, whatever the sheet shows meanwhile.
class LuckyCashbackTarget {
  const LuckyCashbackTarget({
    required this.place,
    required this.placeId,
    required this.giftId,
    required this.unitPrice,
    required this.recipientIds,
    required this.picked,
  });

  final String place;
  final String placeId;
  final String giftId;
  final int unitPrice;
  final List<String> recipientIds;

  /// Gifts per tap (the 1 / 9 / 99 of the sheet).
  final int picked;

  /// Coins one tap costs.
  int get tapCost => unitPrice * picked * recipientIds.length;
}

/// The lucky cashback on this phone: the running combo, and the pictures on screen.
///
/// It knows no widget and no network client: sends go through [sender] and every picture is a notifier the overlay listens to. A
/// round reaches [show] twice on the sender's own phone (the reply of the send, then the place's frame): it is drawn once, by its
/// round id.
class LuckyCashbackController {
  LuckyCashbackController({
    required this.sender,
    required String Function() makeId,
    this.onBalance,
    this.onComboEnd,
    this.bannerTime = const Duration(seconds: 5),
    this.stripTime = const Duration(seconds: 3),
  }) : _makeId = makeId {
    _combo = LuckyCashbackCombo(
      session: () => LuckyCashbackConfig.comboSession,
      flushInterval: LuckyCashbackConfig.flushInterval,
      makeId: _makeId,
      onSend: _send,
      onEnd: _comboEnded,
      onTick: () => comboTick.value++,
    );
  }

  /// The controller the module made; null until the feature is installed.
  static LuckyCashbackController? instance;

  final LuckyCashbackSender sender;
  final String Function() _makeId;

  /// The sender's coins after a send of their own (the wallet shows it).
  final void Function(int balance)? onBalance;

  /// The combo is over (the gift sheet takes its button back).
  final void Function()? onComboEnd;

  final Duration bannerTime;
  final Duration stripTime;

  late final LuckyCashbackCombo _combo;
  LuckyCashbackTarget? _target;
  int? _balance;

  final LuckyCashbackQueue<LuckyCashbackOutcome> _balls =
      LuckyCashbackQueue<LuckyCashbackOutcome>(weight: (o) => o.win);
  final List<int> _seen = <int>[];
  Timer? _bannerTimer;
  Timer? _stripTimer;

  /// The ball on screen: a multiplier win. The overlay calls [ballDone] when its animation ends.
  final ValueNotifier<LuckyCashbackOutcome?> ball = ValueNotifier<LuckyCashbackOutcome?>(null);

  /// The banner across the top: a win big enough for everybody.
  final ValueNotifier<LuckyCashbackOutcome?> banner = ValueNotifier<LuckyCashbackOutcome?>(null);

  /// The strip above the chat: who is on a combo, the gift, its count and what the last send won.
  /// The newest round drawn (kept for what reads one round); [strips] holds every sender on screen.
  final ValueNotifier<LuckyCashbackOutcome?> strip = ValueNotifier<LuckyCashbackOutcome?>(null);

  /// The last round big enough for the notice under the chat: a lucky send that hit
  /// [noticeMultiplier] (x50) or more. Shown in the typing area, on every phone in the
  /// room, whether or not the viewer muted the gift effects.
  final ValueNotifier<LuckyCashbackOutcome?> notice = ValueNotifier<LuckyCashbackOutcome?>(null);

  /// The smallest multiplier the under-chat notice is drawn for.
  static const int noticeMultiplier = 50;

  /// How long the notice stays before it leaves on its own.
  static const Duration noticeTime = Duration(seconds: 8);

  Timer? _noticeTimer;

  /// Up to [maxStrips] rows, one per sender, in the order they started: whoever sent first is the top row, the second sender's the
  /// next, and so on. A sender's row is refreshed in place by each of their rounds and leaves [stripTime] after their last one.
  static const int maxStrips = 3;
  final ValueNotifier<List<LuckyCashbackOutcome>> strips = ValueNotifier<List<LuckyCashbackOutcome>>(const []);
  final Map<String, Timer> _stripTimers = <String, Timer>{};

  /// The last finished combo that won something: a place draws its "won in total" chat line from it.
  final ValueNotifier<LuckyCashbackOutcome?> comboResult = ValueNotifier<LuckyCashbackOutcome?>(null);

  /// Why the last send was refused; the sheet shows it and sets it back to null.
  final ValueNotifier<String?> error = ValueNotifier<String?>(null);

  /// Moves on every tap and every send: the button redraws.
  final ValueNotifier<int> comboTick = ValueNotifier<int>(0);

  bool get comboOpen => _combo.isOpen;
  int get comboTaps => _combo.taps;
  DateTime? get lastTap => _combo.lastTap;
  LuckyCashbackTarget? get target => _target;

  /// The send button of a lucky gift was pressed: the combo opens and its first send leaves now. [balance] is the sender's coins as
  /// the sheet knows them; the server decides, this only stops a tap the sender plainly cannot pay.
  void startCombo(LuckyCashbackTarget target, {int? balance}) {
    if (_combo.isOpen) _combo.end();
    _target = target;
    _balance = balance;
    tap();
  }

  /// One more tap of the "keep giving" button. Returns false when the sender's coins do not cover it (nothing is sent).
  bool tap() {
    final target = _target;
    if (target == null || target.recipientIds.isEmpty || target.picked < 1) return false;
    final balance = _balance;
    if (balance != null && balance < target.tapCost) {
      error.value = 'insufficient';
      return false;
    }
    if (balance != null) _balance = balance - target.tapCost;
    _combo.tap(target.picked);
    return true;
  }

  /// The sheet closes or the place goes away: what was tapped is sent, then the combo is over.
  void endCombo() => _combo.end();

  Future<void> _send(LuckyCashbackBatch batch) async {
    final target = _target;
    if (target == null) return;
    final LuckyCashbackReply reply;
    try {
      reply = await sender(LuckyCashbackRequest(
        place: target.place,
        placeId: target.placeId,
        giftId: target.giftId,
        recipientIds: target.recipientIds,
        units: batch.units,
        nonce: batch.nonce,
        comboId: batch.comboId,
      ));
    } catch (_) {
      error.value = 'send_failed';
      return;
    }
    final outcome = reply.outcome;
    if (outcome == null) {
      error.value = reply.insufficient ? 'insufficient' : (reply.error ?? 'send_failed');
      // a send the server refused cost nothing: the combo stops instead of tapping into more refusals
      if (_combo.isOpen) _combo.end();
      return;
    }
    if (outcome.balance != null) {
      _balance = outcome.balance;
      onBalance?.call(outcome.balance!);
    }
    // Every round throws the gift to the seats it went to. The keep-giving taps go straight through this
    // controller and never pass the normal send path, so the flight is started here for each of them.
    LuckyFly.send(image: outcome.giftImage);
    show(outcome);
  }

  void _comboEnded() {
    _target = null;
    comboTick.value++;
    onComboEnd?.call();
    // the sheet is gone and the room is visible again: the sender sees their own strip and banner, so the timers start now
    final shown = List<LuckyCashbackOutcome>.from(strips.value);
    for (final o in shown) {
      _putStrip(o);
    }
    final b = banner.value;
    if (b != null) {
      _bannerTimer?.cancel();
      _bannerTimer = Timer(bannerTime, () => banner.value = null);
    }
  }

  /// Draws a round: the sender's own reply, or the frame a place received for somebody else's send. A round already drawn is
  /// ignored.
  /// Pinged when a game opens/closes or the room is minimized/restored, so the layer redraws at once.
  final ValueNotifier<int> muteTick = ValueNotifier<int>(0);

  /// Called by whoever sees the game/room state change; the layer redraws and hides itself.
  void pokeMute() => muteTick.value++;

  /// The effect (orb, banner, strip) stays off a game that is playing and off a minimized room: the round is dropped, not queued,
  /// so nothing pops up late when the user comes back.
  bool get _effectsMuted =>
      Places.flag('games.launch', 'gameOpen') ||
      Places.flag('room.stage', 'minimized') ||
      !(Places.flag('room.stage', 'onStageRoute') || comboOpen);

  void show(LuckyCashbackOutcome outcome) {
    if (_seen.contains(outcome.roundId)) return;
    _seen.add(outcome.roundId);
    if (_seen.length > 300) _seen.removeRange(0, 100);

    // the strip shows on every send of a combo, won or not: the sender sees their combo count and gift all the time.
    // It is drawn before the mute guard on purpose: the khasbck sheet is open when the sender taps "Keep giving",
    // so the room is not the top route and the guard would otherwise drop the sender's own strip.
    strip.value = outcome;
    _putStrip(outcome);

    // The under-chat notice is announced here, ahead of the mute guard: a round of x50 or more is
    // the one thing the owner wants seen on every phone, even with the gift effects switched off.
    if (outcome.multiplier >= noticeMultiplier) {
      notice.value = outcome;
      _noticeTimer?.cancel();
      _noticeTimer = Timer(noticeTime, () {
        if (notice.value?.roundId == outcome.roundId) notice.value = null;
      });
    }

    if (_effectsMuted) return;

    if (outcome.hitMultiplier) {
      if (_balls.add(outcome)) ball.value = outcome;
      if (outcome.showsBanner) {
        banner.value = outcome;
        _bannerTimer?.cancel();
        // the khasbck sheet is a route over the room while the sender taps "Keep giving": the banner waits for it to close
        if (!comboOpen) _bannerTimer = Timer(bannerTime, () => banner.value = null);
      }
    }
  }

  /// Puts [outcome] on its sender's row: a sender already on screen keeps their row (refreshed in place), a new sender takes the next
  /// free row below the ones who started before. With every row taken, a newcomer waits for nothing: the row of whoever has been
  /// quiet the longest is given up for them, so a new sender is always seen.
  void _putStrip(LuckyCashbackOutcome outcome) {
    final key = outcome.sender.id.toString();
    final rows = List<LuckyCashbackOutcome>.from(strips.value);
    final at = rows.indexWhere((o) => o.sender.id.toString() == key);
    if (at >= 0) {
      rows[at] = outcome;
    } else {
      if (rows.length >= maxStrips) {
        final gone = rows.removeAt(0);
        _stripTimers.remove(gone.sender.id.toString())?.cancel();
      }
      rows.add(outcome);
    }
    strips.value = rows;

    _stripTimers[key]?.cancel();
    // while the sheet covers the room the row must not expire unseen: it is armed when the sheet closes
    if (comboOpen) return;
    _stripTimers[key] = Timer(stripTime, () {
      _stripTimers.remove(key);
      final left = List<LuckyCashbackOutcome>.from(strips.value);
      final i = left.indexWhere((o) => o.sender.id.toString() == key);
      if (i < 0) return;
      final last = left.removeAt(i);
      strips.value = left;
      if (strip.value != null && strip.value!.sender.id.toString() == key) strip.value = left.isEmpty ? null : left.last;
      if (last.combo.win > 0) comboResult.value = last;
    });
  }

  /// The frame a place received (the server's payload as a map). Malformed frames draw nothing.
  void showFrame(Object? frame) {
    final outcome = LuckyCashbackOutcome.fromJson(frame);
    if (outcome != null) show(outcome);
  }

  /// The ball finished its animation: the next waiting win (or nothing) takes the screen.
  void ballDone() => ball.value = _balls.next();

  /// The place is left: nothing stays on screen and nothing waits.
  void clear() {
    _combo.end();
    _balls.clear();
    _bannerTimer?.cancel();
    _noticeTimer?.cancel();
    notice.value = null;
    _stripTimer?.cancel();
    for (final t in _stripTimers.values) {
      t.cancel();
    }
    _stripTimers.clear();
    strips.value = const [];
    ball.value = null;
    banner.value = null;
    strip.value = null;
  }
}
