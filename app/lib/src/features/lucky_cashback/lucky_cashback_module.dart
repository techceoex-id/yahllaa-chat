import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

import 'package:general/src/components/idempotency_key/idempotency_key.dart';
import 'package:general/src/core/base/feature_module.dart';
import 'package:general/src/core/base/app_hooks.dart';
import 'package:general/src/core/base/payload_keys.dart';
import 'package:general/src/core/base/place_value.dart';
import 'package:general/src/core/base/places.dart';
import 'package:general/src/core/base/slots.dart';
import 'package:general/src/core/realtime/realtime_event_handlers.dart';
import 'package:general/src/features/gift/domain/gift_lucky_port.dart';
import 'package:general/src/features/lucky_cashback/data/lucky_cashback_remote.dart';
import 'package:general/src/features/lucky_cashback/domain/lucky_cashback_config.dart';
import 'package:general/src/features/lucky_cashback/lucky_cashback_strings.dart';
import 'package:general/src/features/lucky_cashback/presentation/lucky_cashback_controller.dart';
import 'package:general/src/features/lucky_cashback/presentation/lucky_cashback_port.dart';
import 'package:general/src/features/lucky_cashback/presentation/view/lucky_cashback_overlay.dart';
import 'package:general/src/features/lucky_cashback/presentation/view/widgets/lucky_combo_strip.dart';
import 'package:general/src/features/room/api.dart'
    show FrameSource, RoomMessage, RoomWireHandler, roomWireHandlers;

/// The layer of the lucky cashback pictures (the banner, the ball, the combo strip), drawn by the app shell above the place.
/// Gated, so it follows the shell's own rules: the ball is not left floating over another screen when the room is minimized
/// ([AppWindow.floating]) or when a quiet screen is on top. Top-level so a container rebuild registers the very same object.
final luckyCashbackLayerSlot = StripRenderer(
  id: 'lucky_cashback',
  order: 12,
  feature: 'lucky_cashback',
  gated: true,
  builder: (context, _, __) {
    final controller = LuckyCashbackController.instance;
    if (controller == null) return const SizedBox();
    return Positioned.fill(child: LuckyCashbackOverlay(controller: controller));
  },
);

/// The frame a place sends everybody in it when a lucky send finishes: the server's round payload (what the sender's own phone got
/// as the reply of the send). The place's server feature publishes it under this id (it answers `lucky_cashback.announce.<kind>`).
final luckyCashbackRoundEvent = RealtimeEventHandler(
  id: 'lucky_cashback_round',
  feature: 'lucky_cashback',
  sessionIdOf: (p) => p is Map ? p['place_id'] : null,
  handle: (p) {
    if (p is! Map || p.isEmpty) return;
    LuckyCashbackController.instance?.showFrame(p);
  },
);

/// Lucky gift cashback, as one feature: an add-on of the gifts.
///
/// It takes the lucky seat of the gift sheet ([GiftLucky.provide]), so the lucky category shows, its send button starts a "keep
/// giving" combo, and every send goes to the add-on's own server route, which answers with what the send won. The pictures are
/// drawn from that answer on the sender's phone and from the place's frame on everybody else's.
///
/// Install it INSTEAD of `features/lucky_gift`: the sheet has one lucky seat, and the module leaves it alone when it is taken.
class LuckyCashbackModule implements FeatureModule, LanguageAware {
  @override
  void registerDependencies(GetIt di) {
    di.registerLazySingleton(() => LuckyCashbackRemote(di()));

    final controller = LuckyCashbackController(
      sender: (request) => di<LuckyCashbackRemote>().send(request),
      makeId: IdempotencyKey.generate,
      onBalance: _showBalance,
      onComboEnd: LuckyCashbackPort.closeCandy,
    );
    LuckyCashbackController.instance = controller;

    if (!GiftLucky.installed) GiftLucky.provide(LuckyCashbackPort(controller));

    // what the panel set, on every app-check
    PayloadKeys.listen('lucky_cashback', LuckyCashbackConfig.applyFromJson);
    stripRenderers.register(luckyCashbackLayerSlot);
    realtimeEventHandlers.register(luckyCashbackRoundEvent);

    // The room hands everybody in it the round of somebody else's send as a wire frame named `lucky_cashback_round`; the frame IS the
    // round payload. Only the server may publish it (a member could otherwise draw a win that never happened), and a round this phone
    // already drew (the sender's own) is ignored by the controller.
    // A `room.wire` place entry is NOT read by the room: its message processor only wires entries that carry `types`, and it hands
    // the frame to `roomWireHandlers` — so the frame was dropped and only the sender's own phone ever drew it. The handler below is
    // the registration the room actually dispatches: the entry id IS the wire type, and only the server may publish it (a member
    // could otherwise draw a win that never happened).
    roomWireHandlers.register(RoomWireHandler(
      id: 'lucky_cashback_round',
      feature: 'lucky_cashback',
      source: FrameSource.server,
      handle: (RoomMessage message) {
        // the room broadcast carries the round at the top; a frame handed straight to one phone may keep it under messageContent
        final raw = message.data;
        final inner = raw['messageContent'];
        final round = raw['round'] ??
            (inner is Map ? inner['round'] : null) ??
            (inner is String && inner.isNotEmpty ? (jsonDecode(inner) is Map ? (jsonDecode(inner) as Map)['round'] : null) : null);
        if (round is Map) controller.showFrame(Map<String, dynamic>.from(round));
      },
    ));

    // what a place asks of the add-on without naming its classes: draw a round it received, the "won in total" chat line of a
    // finished combo, and the notifier that says when one finished
    Places.register(
      'lucky_cashback.rounds',
      PlaceEntry(id: 'lucky_cashback', feature: 'lucky_cashback', data: {
        'show': (Map<String, dynamic> frame) => controller.showFrame(frame),
        'clear': () => controller.clear(),
        'comboResult': controller.comboResult,
        'line': () {
          final last = controller.comboResult.value;
          return last == null ? const SizedBox.shrink() : LuckyWinLine(outcome: last);
        },
      }),
    );
  }

  /// The sender's coins after a send of their own, written where the wallet shows them (when the wallet lets a feature write it).
  static void _showBalance(int balance) {
    final coins = PlaceValue.listenable<String>('wallet.balance', 'coins');
    if (coins is ValueNotifier<String?>) coins.value = '$balance';
  }

  @override
  Future<void> onLanguageChanged(String languageCode) async {
    LuckyCashbackStrings.language = languageCode;
  }

  /// The lucky cashback lives inside the gift sheet and over a place, never on a route of its own.
  @override
  Route<dynamic>? generateRoute(RouteSettings settings) => null;
}
