import 'package:flutter/material.dart';

/// Small family-level badge shown next to the family name.
class FamilyLevelIcon extends StatelessWidget {
  const FamilyLevelIcon({super.key, required this.level, this.size = 22});

  final Map<String, dynamic> level;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = level['icon_url']?.toString() ?? '';
    if (url.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      ),
    );
  }
}
