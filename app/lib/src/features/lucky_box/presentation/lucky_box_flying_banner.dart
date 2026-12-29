import 'dart:async';

import 'package:flutter/material.dart';
import 'package:general/src/features/lucky_box/lucky_box_controller.dart';
import 'package:general/src/features/lucky_box/presentation/lucky_box_banner_svga.dart';
import 'package:general/src/features/lucky_box/lucky_box_strings.dart';
import 'package:general/src/features/room/presentation/share/open_shared_room.dart';

const String _bannerIconAsset = 'lib/src/features/lucky_box/assets/icons/ic_lucky_bag_red.webp';
const String _hallRoute = '/lucky-box/hall';

/// Banner Lucky Box yang terbang melintasi bagian atas room saat ada kiriman global (Normal/Super)
/// atau pengumuman pemenang Super Box. Menampilkan logo kantong, avatar dan nama pengirim;
/// sekali ketuk langsung menuju room tempat Lucky Box dilempar (atau arena bila dikirim global dari arena).
class LuckyBoxFlyingBanner extends StatefulWidget {
  const LuckyBoxFlyingBanner({super.key});

  @override
  State<LuckyBoxFlyingBanner> createState() => _LuckyBoxFlyingBannerState();
}

class _LuckyBoxFlyingBannerState extends State<LuckyBoxFlyingBanner> with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  String? _currentId;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    LuckyBoxVariables.activeBannersNotifier.addListener(_onBannersChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onBannersChanged();
    });
  }

  @override
  void dispose() {
    LuckyBoxVariables.activeBannersNotifier.removeListener(_onBannersChanged);
    _controller?.dispose();
    super.dispose();
  }

  void _onBannersChanged() {
    if (!mounted || _currentId != null || _starting) return;
    _showNext();
  }

  void _showNext() {
    if (!mounted || _currentId != null || _starting) return;
    _starting = true;
    try {
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final expired = LuckyBoxVariables.activeBanners
          .where((id) => (LuckyBoxVariables.bannerExpiresAt[id] ?? 0) <= now)
          .toList();
      for (final id in expired) {
        LuckyBoxVariables.removeBanner(id);
      }
      if (!mounted || _currentId != null) return;
      if (LuckyBoxVariables.activeBanners.isEmpty) return;

      if (!LuckyBoxVariables.bannerEnabled) {
        for (final id in List<String>.from(LuckyBoxVariables.activeBanners)) {
          LuckyBoxVariables.removeBanner(id);
        }
        return;
      }

      final id = LuckyBoxVariables.activeBanners.first;
      if (LuckyBoxVariables.bannerData[id] == null) {
        LuckyBoxVariables.removeBanner(id);
        return;
      }

      _controller?.dispose();
      final totalMs = LuckyBoxVariables.bannerTotalMs.clamp(600, 25000).toInt();
      final controller = AnimationController(
        vsync: this,
        duration: Duration(milliseconds: totalMs),
      );
      _controller = controller;
      setState(() => _currentId = id);
      controller.addStatusListener((status) {
        if (status != AnimationStatus.completed || !mounted) return;
        if (_currentId == id) {
          _controller?.dispose();
          _controller = null;
          setState(() => _currentId = null);
        }
        LuckyBoxVariables.removeBanner(id);
        Future.microtask(() {
          if (mounted) _showNext();
        });
      });
      controller.forward();
    } finally {
      _starting = false;
    }
  }

  void _openTarget(BuildContext context, Map<String, dynamic> data) {
    final box = data['box'] is Map ? Map<String, dynamic>.from(data['box'] as Map) : const <String, dynamic>{};
    final rawVenue = box['from_venue_id'] ?? box['venue_id'];
    final venueId = rawVenue is num ? rawVenue.toInt() : int.tryParse('${rawVenue ?? ''}');
    if (venueId != null && venueId > 0) {
      // Pakai alur yang sama dengan share room: keluar dulu dari room sekarang
      // dengan benar, baru masuk ke room tujuan supaya tidak macet di room lama.
      unawaited(openSharedRoomFromChat(venueId.toString()));
      return;
    }
    Navigator.of(context).pushNamed(_hallRoute);
  }

  @override
  Widget build(BuildContext context) {
    final id = _currentId;
    final controller = _controller;
    final data = id == null ? null : LuckyBoxVariables.bannerData[id];
    final width = MediaQuery.of(context).size.width;
    final topInset = MediaQuery.of(context).padding.top;
    final extraWidth = LuckyBoxVariables.bannerExtraNumber('width');
    final bannerWidth = extraWidth != null ? extraWidth.clamp(220.0, width).toDouble() : 326.0;
    final extraHeight = LuckyBoxVariables.bannerExtraNumber('height');

    return Positioned(
      top: topInset + 68,
      left: 0,
      child: (id == null || controller == null || data == null)
          ? const SizedBox.shrink()
          : GestureDetector(
              key: const ValueKey('lucky_box_flying_banner'),
              onTap: () {
                LuckyBoxVariables.removeBanner(id);
                _openTarget(context, data);
              },
              child: AnimatedBuilder(
                animation: controller,
                builder: (context, child) {
                  final enterMs = LuckyBoxVariables.bannerEnterMs;
                  final holdMs = LuckyBoxVariables.bannerHoldMs;
                  final exitMs = LuckyBoxVariables.bannerExitMs;
                  final totalMs = (enterMs + holdMs + exitMs).clamp(1, 30000).toInt();
                  final elapsed = controller.value * totalMs;
                  final startX = width + 24.0;
                  final centerX = (width - bannerWidth) / 2.0;
                  final endX = -bannerWidth - 24.0;
                  double x;
                  if (elapsed < enterMs) {
                    final p = (elapsed / enterMs).clamp(0.0, 1.0).toDouble();
                    x = startX + (centerX - startX) * Curves.easeOutCubic.transform(p);
                  } else if (elapsed < enterMs + holdMs) {
                    x = centerX;
                  } else {
                    final p = ((elapsed - enterMs - holdMs) / exitMs).clamp(0.0, 1.0).toDouble();
                    x = centerX + (endX - centerX) * Curves.easeInCubic.transform(p);
                  }
                  return Transform.translate(offset: Offset(x, 0), child: child);
                },
                child: SizedBox(
                  width: bannerWidth,
                  child: _bannerContent(context, data, bannerWidth, extraHeight),
                ),
              ),
            ),
    );
  }

  Widget _bannerContent(BuildContext context, Map<String, dynamic> data, double bannerWidth, double? bannerHeight) {
    final box = data['box'] is Map ? Map<String, dynamic>.from(data['box'] as Map) : const <String, dynamic>{};
    final isSuper = ((box['type'] as num?)?.toInt() ?? 0) == 1;
    final sender = box['sender'] is Map ? Map<String, dynamic>.from(box['sender'] as Map) : const <String, dynamic>{};
    final senderName = sender['name']?.toString() ?? '';
    final senderImage = sender['image_url']?.toString() ?? '';
    final initial = senderName.trim().isEmpty ? '?' : senderName.trim().substring(0, 1);
    final coins = (box['coins'] as num?)?.toInt() ?? 0;
    final winnersRaw = data['winners'];
    final winners = winnersRaw is List ? winnersRaw.whereType<Map>().toList() : const <Map>[];

    String title;
    String subtitle;
    if (winners.isNotEmpty) {
      var wonCoins = 0;
      for (final winner in winners) {
        wonCoins += (winner['coins'] as num?)?.toInt() ?? 0;
      }
      title = LuckyBoxStrings.of('super_banner');
      final line = LuckyBoxStrings.of('super_banner_line', {
        'count': '${winners.length}',
        'coins': LuckyBoxStrings.coins(wonCoins),
      });
      subtitle = senderName.isEmpty ? line : '$senderName · $line';
    } else {
      title = LuckyBoxStrings.of('banner_fly_sent', {
        'name': senderName,
        'coins': LuckyBoxStrings.coins(coins),
      });
      subtitle = isSuper ? LuckyBoxStrings.of('banner_super') : '';
    }

    final fallback = _gradientBanner(
      senderName: senderName,
      senderImage: senderImage,
      initial: initial,
      title: title,
      subtitle: subtitle,
    );
    if (LuckyBoxVariables.bannerSvgaUrl.isEmpty) return fallback;

    return LuckyBoxBannerSvga(
      url: LuckyBoxVariables.bannerSvgaUrl,
      senderName: senderName,
      senderImage: senderImage,
      keyMap: Map<String, dynamic>.from(LuckyBoxVariables.bannerExtra),
      width: bannerWidth,
      height: bannerHeight,
      fallback: fallback,
    );
  }

  Widget _gradientBanner({
    required String senderName,
    required String senderImage,
    required String initial,
    required String title,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFFF57C00), Color(0xFFD84315)]),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: const Color(0xFFFFE082), width: 2),
        boxShadow: const [
          BoxShadow(color: Color(0x80000000), blurRadius: 14, offset: Offset(0, 5)),
        ],
      ),
      child: Row(
        children: [
          Image.asset(
            _bannerIconAsset,
            width: 40,
            height: 40,
            errorBuilder: (_, __, ___) => const Icon(
              Icons.card_giftcard_rounded,
              color: Color(0xFFFFE082),
              size: 34,
            ),
          ),
          const SizedBox(width: 6),
          CircleAvatar(
            radius: 17,
            backgroundColor: const Color(0xFF5D4037),
            backgroundImage: senderImage.isNotEmpty ? NetworkImage(senderImage) : null,
            child: senderImage.isEmpty
                ? Text(initial, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800))
                : null,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800),
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFFFFF8E1), fontSize: 10, fontWeight: FontWeight.w700),
                  ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 20),
        ],
      ),
    );
  }
}
