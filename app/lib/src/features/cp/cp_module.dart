import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

import 'package:general/src/core/base/feature_module.dart';
import 'package:general/src/core/base/slots.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/features/cp/cp_center_page.dart';
import 'package:general/src/features/cp/cp_remote.dart';

/// Plugs the CP (Couples) feature in: its remote and its row in the profile menu.
class CpModule implements FeatureModule {
  @override
  void registerDependencies(GetIt di) {
    di.registerLazySingleton<CpRemote>(() => CpRemote(di<DioFactory>()));
    profileMenuEntries.register(cpMenuEntry);
  }

  @override
  Route<dynamic>? generateRoute(RouteSettings settings) => null;
}

/// The CP Center row of the profile menu.
final ProfileMenuEntry cpMenuEntry = ProfileMenuEntry(
  id: 'cp',
  order: 47,
  iconKey: 'cp.menu.center',
  titleKey: 'CP Center',
  iconBuilder: (_) => const Icon(Icons.favorite_border, size: 24),
  onTap: (context) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const CpCenterPage()),
  ),
);
