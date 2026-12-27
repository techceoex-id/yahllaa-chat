import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

import 'package:general/src/core/base/app_hooks.dart';
import 'package:general/src/core/base/feature_module.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/features/lucky_box/data/lucky_box_remote.dart';
import 'package:general/src/features/lucky_box/lucky_box_controller.dart';
import 'package:general/src/features/lucky_box/lucky_box_events.dart';
import 'package:general/src/features/lucky_box/lucky_box_strings.dart';
import 'package:general/src/features/lucky_box/presentation/lucky_box_hall_page.dart';
import 'package:general/src/features/room/api.dart'
    show
        FrameSource,
        RoomExtraDataListener,
        RoomMessage,
        RoomWireHandler,
        roomExtraDataListeners,
        roomWireHandlers;

/// Rute halaman arena Lucky Box; room membukanya lewat [RoomBoxesRoutes.hall] dengan argumen `venue_id`.
const String luckyBoxHallRoute = '/lucky-box/hall';

/// Fitur Lucky Box (modul server `luckybox`): arena kotak Normal/Super + kotak di voice room.
///
/// Modul ini mendaftarkan remote HTTP-nya, rute halaman arena, dan handler frame room (`showluckybox`, `winnerLuckyBox`,
/// `hideluckybox`, `bannerSuperBox`) yang memicu halaman arena memuat ulang daftar kotak. Tile di room didaftarkan room sendiri
/// (`registerRoomBoxesTool`) dan hanya tampil saat switch server `luckybox` menyala.
class LuckyBoxModule implements FeatureModule, LanguageAware {
  @override
  void registerDependencies(GetIt di) {
    di.registerLazySingleton<LuckyBoxRemote>(() => LuckyBoxRemote(DioFactory()));

    for (final type in const ['showluckybox', 'winnerLuckyBox', 'hideluckybox', 'bannerSuperBox']) {
      roomWireHandlers.register(RoomWireHandler(
        id: type,
        feature: 'luckybox',
        source: FrameSource.server,
        handle: (RoomMessage message) {
          if (type == 'bannerSuperBox' || type == 'winnerLuckyBox') {
            final inner = message.data['messageContent'];
            if (inner is Map && inner['box'] is Map) {
              final id = 'box${(inner['box'] as Map)['id']}';
              if (!LuckyBoxVariables.activeBanners.contains(id)) {
                LuckyBoxVariables.activeBanners.add(id);
                LuckyBoxVariables.bannerIndexMap[id] = LuckyBoxVariables.activeBanners.length - 1;
              }
              LuckyBoxVariables.activeBannersNotifier.value++;
            }
          }
          LuckyBoxEvents.ping();
        },
      ));
    }

    roomExtraDataListeners.register(RoomExtraDataListener(
      id: 'lucky_box',
      feature: 'luckybox',
      onData: (data, [roomId]) {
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
