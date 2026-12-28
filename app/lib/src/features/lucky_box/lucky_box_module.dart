import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

import 'package:general/src/core/base/app_hooks.dart';
import 'package:general/src/core/base/feature_module.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/features/lucky_box/data/lucky_box_remote.dart';
import 'package:general/src/features/lucky_box/lucky_box_controller.dart';
import 'package:general/src/features/lucky_box/lucky_box_events.dart';
import 'package:general/src/features/lucky_box/lucky_box_room_state.dart';
import 'package:general/src/features/lucky_box/lucky_box_strings.dart';
import 'package:general/src/features/lucky_box/presentation/lucky_box_claim_notice.dart';
import 'package:general/src/features/lucky_box/presentation/lucky_box_flying_banner.dart';
import 'package:general/src/features/lucky_box/presentation/lucky_box_hall_page.dart';
import 'package:general/src/features/lucky_box/presentation/lucky_box_room_overlay.dart';
import 'package:general/src/features/room/api.dart'
    show
        FrameSource,
        RoomExtraDataListener,
        RoomExtraDataRequests,
        RoomMessage,
        RoomOverlay,
        RoomTool,
        RoomToolPlacement,
        RoomWireHandler,
        roomExtraDataListeners,
        roomOverlays,
        roomTools,
        roomWireHandlers;

/// Rute halaman arena Lucky Box; room membukanya lewat [RoomBoxesRoutes.hall] dengan argumen `venue_id`.
const String luckyBoxHallRoute = '/lucky-box/hall';

Future<void> _loadBannerSettings() async {
  try {
    final reply = await di<LuckyBoxRemote>().config();
    if (reply.ok && reply.data != null) {
      final raw = reply.data!['settings'];
      if (raw is Map) LuckyBoxVariables.applySettings(Map<String, dynamic>.from(raw));
    }
  } catch (_) {}
}

Future<void> _loadRoomExtraData(String roomId) async {
  try {
    final reply = await di<LuckyBoxRemote>().roomExtraData(roomId);
    if (!reply.ok || reply.data == null) return;
    final raw = reply.data!['boxes'];
    if (raw is List) {
      LuckyBoxRoomState.instance.setRoomBoxes(
        roomId,
        raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)),
      );
      LuckyBoxEvents.ping();
    }
  } catch (_) {}
}

void _handleLuckyBoxFrame(String type, RoomMessage message) {
  final data = message.data;
  final rawBox = data['box'];
  final box = rawBox is Map ? Map<String, dynamic>.from(rawBox) : null;

  final isSuperBox = box != null && LuckyBoxRoomState.asInt(box['type']) == 1;
  if (box != null && (type == 'bannerSuperBox' || type == 'bannerLuckyBox' || (type == 'winnerLuckyBox' && isSuperBox))) {
    final boxId = LuckyBoxRoomState.asInt(box['id']);
    if (boxId > 0) {
      LuckyBoxVariables.showBanner('box$boxId', data);
    }
  }

  final roomId = LuckyBoxRoomState.instance.activeRoomId;
  if (roomId != null) {
    if (type == 'hideluckybox') {
      final boxId = LuckyBoxRoomState.asInt(data['box_id']);
      if (boxId > 0) LuckyBoxRoomState.instance.removeBox(roomId, boxId);
    } else if (box != null) {
      final boxId = LuckyBoxRoomState.asInt(box['id']);
      if (boxId > 0) {
        final venueId = LuckyBoxRoomState.venueIdOf(box);
        // Kotak global (venue_id null) dikirim ke semua room publik; kotak room hanya untuk room pemiliknya.
        if (venueId == null || venueId.toString() == roomId) {
          LuckyBoxRoomState.instance.upsertBox(roomId, box);
        }
      }
    }
  }

  LuckyBoxEvents.ping();
}

/// Fitur Lucky Box (modul server `luckybox`): arena kotak Normal/Super + kotak di voice room.
///
/// Modul ini mendaftarkan remote HTTP-nya, rute halaman arena, overlay kotak di dalam room, dan handler frame room
/// (`showluckybox`, `winnerLuckyBox`, `hideluckybox`, `bannerSuperBox`) yang memperbarui daftar kotak. Tile di room
/// didaftarkan room sendiri (`registerRoomBoxesTool`) dan hanya tampil saat switch server `luckybox` menyala.
class LuckyBoxModule implements FeatureModule, LanguageAware {
  @override
  void registerDependencies(GetIt di) {
    di.registerLazySingleton<LuckyBoxRemote>(() => LuckyBoxRemote(DioFactory()));
    _loadBannerSettings();

    RoomExtraDataRequests.provide((roomId) {
      LuckyBoxRoomState.instance.setActiveRoom(roomId);
      _loadBannerSettings();
      _loadRoomExtraData(roomId);
    });

    roomTools.register(RoomTool(
      id: 'lucky_box_bag',
      order: 40,
      feature: 'luckybox',
      placement: RoomToolPlacement.floating,
      builder: (context, room) => LuckyBoxRoomOverlay(roomId: room.roomId),
    ));

    roomOverlays.register(RoomOverlay(
      id: 'lucky_box_banner',
      order: 41,
      feature: 'luckybox',
      builder: (context, room) => const LuckyBoxFlyingBanner(),
    ));

    roomOverlays.register(RoomOverlay(
      id: 'lucky_box_claim_notice',
      order: 42,
      feature: 'luckybox',
      builder: (context, room) => const LuckyBoxClaimNoticeOverlay(),
    ));

    for (final type in const ['showluckybox', 'winnerLuckyBox', 'hideluckybox', 'bannerSuperBox', 'bannerLuckyBox']) {
      roomWireHandlers.register(RoomWireHandler(
        id: type,
        feature: 'luckybox',
        source: FrameSource.server,
        handle: (RoomMessage message) => _handleLuckyBoxFrame(type, message),
      ));
    }

    roomExtraDataListeners.register(RoomExtraDataListener(
      id: 'lucky_box',
      feature: 'luckybox',
      onData: (data, [roomId]) {
        final rid = roomId ?? LuckyBoxRoomState.instance.activeRoomId;
        final raw = data['boxes'];
        if (rid != null && raw is List) {
          LuckyBoxRoomState.instance.setRoomBoxes(
            rid,
            raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)),
          );
        }
        if (data['boxes'] != null) LuckyBoxEvents.ping();
      },
    ));
  }

  @override
  Future<void> onLanguageChanged(String languageCode) async {
    LuckyBoxStrings.language = languageCode;
  }

  @override
  Route<dynamic>? generateRoute(RouteSettings settings) {
    if (settings.name != luckyBoxHallRoute) return null;
    final args = settings.arguments;
    String? venueId;
    if (args is Map && args['venue_id'] != null) {
      venueId = args['venue_id'].toString();
    } else if (args is String && args.isNotEmpty) {
      venueId = args;
    }
    return MaterialPageRoute(
      settings: settings,
      builder: (_) => LuckyBoxHallPage(venueId: venueId),
    );
  }
}
