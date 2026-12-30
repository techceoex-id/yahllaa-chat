import 'package:flutter/material.dart';
import 'package:general/src/core/base/slots.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/features/family/family_strings.dart';
import 'package:general/src/features/family/presentation/family_level_icon.dart';
import 'package:general/src/features/family/presentation/family_detail_page.dart';

class FamilyProfileSection extends StatelessWidget {
  const FamilyProfileSection({super.key, required this.family});

  final Map<String, dynamic>? family;

  @override
  Widget build(BuildContext context) {
    final data = family;
    if (data == null || (data['id'] as num?) == null) return const SizedBox.shrink();
    final id = (data['id'] as num).toInt();
    final name = data['name']?.toString() ?? '';
    final image = data['image_url']?.toString() ?? '';
    final role = data['role']?.toString() ?? 'member';
    final level = data['level'] is Map ? Map<String, dynamic>.from(data['level'] as Map) : const <String, dynamic>{};
    final members = (data['member_count'] as num?)?.toInt() ?? 0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 18,
                decoration: BoxDecoration(
                  color: ColorManager.primary,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                FamilyStrings.of('title'),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ColorManager.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FamilyDetailPage(familyId: id))),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: ColorManager.surfaceCardColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: ColorManager.primary.withValues(alpha: 0.15),
                    backgroundImage: image.isNotEmpty ? NetworkImage(image) : null,
                    child: image.isEmpty ? Icon(Icons.groups, color: ColorManager.primary) : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ColorManager.textPrimary)),
                            ),
                            FamilyLevelIcon(level: level, size: 20),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${level['name'] ?? FamilyStrings.of('level')} · ${FamilyStrings.of('members_count', {'count': '$members'})} · ${FamilyStrings.of(role)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: ColorManager.secondaryText),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: ColorManager.secondaryText),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

final UserProfileSection familyProfileSection = UserProfileSection(
  id: 'family',
  order: 20,
  feature: 'family_center',
  subjectBuilder: (context, subject) {
    final raw = subject.data['family_data'];
    final map = raw is Map ? Map<String, dynamic>.from(raw) : null;
    return FamilyProfileSection(family: map);
  },
);
