import 'package:flutter/material.dart';
import 'package:general/src/features/lucky_box/lucky_box_controller.dart';

/// Menggambar banner Lucky Box yang sedang aktif di room (Super Box). [bannerBuilder] membuat satu banner untuk tiap id di
/// [LuckyBoxVariables.activeBanners].
Widget buildLuckyBoxBanners(
  BuildContext context, {
  required Widget Function(String banner) bannerBuilder,
}) {
  return ValueListenableBuilder<int>(
    valueListenable: LuckyBoxVariables.activeBannersNotifier,
    builder: (context, _, __) {
      final ids = List<String>.from(LuckyBoxVariables.activeBanners);
      if (ids.isEmpty) return const SizedBox.shrink();
      return Stack(
        children: [
          for (final id in ids) Positioned.fill(child: bannerBuilder(id)),
        ],
      );
    },
  );
}
