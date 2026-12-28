import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:general/src/core/base/app_hooks.dart';
import 'package:general/src/core/base/feature_module.dart';
import 'package:general/src/core/base/slots.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/features/family/data/family_remote.dart';
import 'package:general/src/features/family/family_strings.dart';
import 'package:general/src/features/family/presentation/family_home_page.dart';
import 'package:general/src/features/family/presentation/family_profile_card.dart';

const String familyHomeRoute = '/family';

final ProfileMenuEntry familyMenuEntry = ProfileMenuEntry(
  id: 'family',
  order: 35,
  feature: 'family_center',
  titleKey: 'Families',
  iconBuilder: (_) => const Icon(Icons.groups_outlined, size: 24),
  onTap: (context) => Navigator.pushNamed(context, familyHomeRoute),
);

class FamilyModule implements FeatureModule, LanguageAware {
  @override
  void registerDependencies(GetIt di) {
    di.registerLazySingleton<FamilyRemote>(() => FamilyRemote(DioFactory()));
    profileMenuEntries.register(familyMenuEntry);
    userProfileSections.register(familyProfileSection);
  }

  @override
  Future<void> onLanguageChanged(String languageCode) async {
    FamilyStrings.language = languageCode;
  }

  @override
  Route<dynamic>? generateRoute(RouteSettings settings) {
    if (settings.name != familyHomeRoute) return null;
    return MaterialPageRoute(settings: settings, builder: (_) => const FamilyHomePage());
  }
}
