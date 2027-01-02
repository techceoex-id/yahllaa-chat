import 'package:flutter/material.dart';

import 'package:general/src/core/base/places.dart';
import 'package:general/src/core/entities/user_entity.dart';
import 'package:general/src/core/utils/methods.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/core/widgets/user_image.dart';
import 'package:general/src/features/cp/cp_remote.dart';

/// The profile badge of a CP pair: the owner's avatar sits where the header already draws it, and this draws the ribbon
/// with the card's ring in the middle and the partner's avatar at its end. The partner's avatar opens the partner's
/// profile. It draws nothing for a user without a live partner, and nothing while the answer is on its way.
///
/// Registered in the `profile.avatar_mark` place by [CpModule]; the header hands it `{id, name, image}` of the profile owner.
class CpProfileBadge extends StatefulWidget {
  const CpProfileBadge({required this.userId, this.compact = false, super.key});

  final String userId;

  /// The smaller form the room profile sheet draws: the ring, the level and the partner's face only.
  final bool compact;

  @override
  State<CpProfileBadge> createState() => _CpProfileBadgeState();
}

class _CpProfileBadgeState extends State<CpProfileBadge> {
  // one answer per user for the session, so a list of visitors does not ask again for the same person
  static final Map<String, Future<Map<String, dynamic>?>> _cache = {};

  late Future<Map<String, dynamic>?> _future;

  @override
  void initState() {
    super.initState();
    _future = _cache.putIfAbsent(widget.userId, _load);
  }

  @override
  void didUpdateWidget(covariant CpProfileBadge old) {
    super.didUpdateWidget(old);
    if (old.userId != widget.userId) {
      _future = _cache.putIfAbsent(widget.userId, _load);
    }
  }

  Future<Map<String, dynamic>?> _load() async {
    try {
      return await di<CpRemote>().partner(widget.userId);
    } catch (_) {
      // a failed read must never break the profile: the next visit asks again
      _cache.remove(widget.userId);
      return null;
    }
  }

  void _openPartner(BuildContext context, String partnerId) {
    // the same way the room sheet opens a profile: close whatever sheet is open, then push the profile page
    final route = ModalRoute.of(context);
    if (route != null && !route.isFirst && route.settings.name == null) {
      Navigator.of(context).pop();
    }
    Methods().userProfileNavigator(
      context: context,
      user_: const UserEntity(),
      extras: const {'from_room': true},
      userId: partnerId,
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: _future,
      builder: (context, snap) {
        final data = snap.data;
        if (data == null) return const SizedBox.shrink();
        final partner = data['partner'];
        if (partner is! Map) return const SizedBox.shrink();
        final partnerId = '${partner['id'] ?? ''}';
        if (partnerId.isEmpty) return const SizedBox.shrink();
        final card = data['card'] is Map ? Map<String, dynamic>.from(data['card'] as Map) : const <String, dynamic>{};
        final ring = '${card['image'] ?? ''}';
        final level = (data['level'] as num?)?.toInt() ?? 1;
        final size = widget.compact ? 34.0 : 54.0;

        final face = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _openPartner(context, partnerId),
          child: Container(
            width: size,
            height: size,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(colors: [Color(0xFFB9A2FF), Color(0xFF7B5CFF)]),
              boxShadow: [BoxShadow(color: const Color(0xFF7B5CFF).withValues(alpha: 0.5), blurRadius: 8)],
            ),
            child: ClipOval(
              child: UserImage(
                image: '${partner['image'] ?? ''}',
                displayName: '${partner['name'] ?? ''}',
                imageSize: size - 4,
                boxFit: BoxFit.cover,
              ),
            ),
          ),
        );

        final ringWidget = SizedBox(
          width: widget.compact ? 30 : 44,
          height: widget.compact ? 30 : 44,
          child: ring.isEmpty
              ? const Icon(Icons.favorite, color: Color(0xFFFF6FA8), size: 26)
              : Image.network(ring, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.favorite, color: Color(0xFFFF6FA8))),
        );

        final levelChip = Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: BoxDecoration(
            color: const Color(0xFFFF4F9A),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text('$level', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
        );

        if (widget.compact) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.only(left: 8, right: 4, top: 2, bottom: 2),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0x55C77DFF), Color(0x55FF6FA8)]),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [ringWidget, const SizedBox(width: 4), levelChip, const SizedBox(width: 6), face]),
              ),
            ],
          );
        }

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 34,
              padding: const EdgeInsets.only(left: 6, right: 30),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xCC7B3FE4), Color(0xCCFF6FA8)]),
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(17)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [ringWidget, const SizedBox(width: 6), levelChip]),
            ),
            Transform.translate(offset: const Offset(-24, 0), child: face),
          ],
        );
      },
    );
  }
}

/// What the profile header reads for the `profile.avatar_mark` place.
final PlaceEntry cpAvatarMarkEntry = PlaceEntry(
  id: 'cp',
  feature: 'cp',
  order: 20,
  data: {
    'extraWidth': 150.0,
    'builder': (BuildContext context, Map<String, Object?> subject) {
      final id = '${subject['id'] ?? ''}';
      if (id.isEmpty) return null;
      return CpProfileBadge(userId: id);
    },
  },
);
