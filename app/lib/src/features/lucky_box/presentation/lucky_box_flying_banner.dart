import 'package:flutter/material.dart';
import 'package:general/src/features/lucky_box/lucky_box_controller.dart';
import 'package:general/src/features/lucky_box/lucky_box_strings.dart';

const String _bannerIconAsset = 'lib/src/features/lucky_box/assets/icons/ic_lucky_bag_small.webp';
const String _hallRoute = '/lucky-box/hall';

/// Banner Lucky Box yang terbang melintasi bagian atas room saat ada kiriman global (Normal/Super)
/// atau pengumuman pemenang Super Box. Bisa diketuk untuk membuka halaman arena Lucky Box.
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

      final id = LuckyBoxVariables.activeBanners.first;
      if (LuckyBoxVariables.bannerData[id] == null) {
        LuckyBoxVariables.removeBanner(id);
        return;
      }

      _controller?.dispose();
      final controller = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 5200),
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

  @override
  Widget build(BuildContext context) {
    final id = _currentId;
    final controller = _controller;
    final data = id == null ? null : LuckyBoxVariables.bannerData[id];
    final width = MediaQuery.of(context).size.width;
    final topInset = MediaQuery.of(context).padding.top;

    return Positioned(
      top: topInset + 68,
      left: 0,
      child: (id == null || controller == null || data == null)
          ? const SizedBox.shrink()
          : GestureDetector(
              key: const ValueKey('lucky_box_flying_banner'),
              onTap: () => Navigator.of(context).pushNamed(_hallRoute),
              child: AnimatedBuilder(
                animation: controller,
                builder: (context, child) {
                  final t = Curves.easeInOutCubic.transform(controller.value);
                  final x = -320 + (width + 660) * t;
                  return Transform.translate(offset: Offset(x, 0), child: child);
                },
                child: SizedBox(
                  width: 300,
                  child: _bannerContent(context, data),
                ),
              ),
            ),
    );
  }

  Widget _bannerContent(BuildContext context, Map<String, dynamic> data) {
    final box = data['box'] is Map ? Map<String, dynamic>.from(data['box'] as Map) : const <String, dynamic>{};
    final isSuper = ((box['type'] as num?)?.toInt() ?? 0) == 1;
    final sender = box['sender'] is Map ? Map<String, dynamic>.from(box['sender'] as Map) : const <String, dynamic>{};
    final senderName = sender['name']?.toString() ?? '';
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
      subtitle = LuckyBoxStrings.of('super_banner_line', {
        'count': '${winners.length}',
        'coins': LuckyBoxStrings.coins(wonCoins),
      });
    } else {
      title = isSuper ? LuckyBoxStrings.of('banner_super') : LuckyBoxStrings.of('banner_global');
      subtitle = LuckyBoxStrings.of('banner_sent', {
        'name': senderName,
        'coins': LuckyBoxStrings.coins(coins),
      });
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFFFFB300), Color(0xFFE65100)]),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFFFF3C4), width: 1.6),
        boxShadow: const [
          BoxShadow(color: Color(0x66000000), blurRadius: 12, offset: Offset(0, 4)),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(color: Color(0xFFFFF8E1), shape: BoxShape.circle),
            child: Center(
              child: Image.asset(
                _bannerIconAsset,
                width: 30,
                height: 30,
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.monetization_on_rounded,
                  color: Color(0xFFD4A017),
                  size: 24,
                ),
              ),
            ),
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
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w900),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFFFFF8E1), fontSize: 11, fontWeight: FontWeight.w600),
                ),
                Text(
                  LuckyBoxStrings.of('banner_tap'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 9),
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
