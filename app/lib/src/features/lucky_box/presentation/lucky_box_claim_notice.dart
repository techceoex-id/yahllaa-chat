import 'dart:async';

import 'package:flutter/material.dart';
import 'package:general/src/features/lucky_box/lucky_box_strings.dart';

/// Notifikasi singkat di bawah area chat saat berhasil klaim Lucky Box, misalnya "Saya mendapatkan 5,000 koin".
class LuckyBoxClaimNotice {
  LuckyBoxClaimNotice._();

  static final ValueNotifier<Map<String, dynamic>?> current = ValueNotifier<Map<String, dynamic>?>(null);
  static Timer? _timer;

  static void show({required int coins, bool isBiggest = false}) {
    _timer?.cancel();
    current.value = {
      'id': DateTime.now().microsecondsSinceEpoch,
      'coins': coins,
      'is_biggest': isBiggest,
    };
    _timer = Timer(const Duration(seconds: 4), () {
      current.value = null;
    });
  }

  static void clear() {
    _timer?.cancel();
    current.value = null;
  }
}

class LuckyBoxClaimNoticeOverlay extends StatelessWidget {
  const LuckyBoxClaimNoticeOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: LuckyBoxClaimNotice.current,
      builder: (context, notice, _) {
        if (notice == null) return const SizedBox.shrink();
        final coins = (notice['coins'] as num?)?.toInt() ?? 0;
        final biggest = notice['is_biggest'] == true;
        final bottom = 86.0 + MediaQuery.of(context).padding.bottom;
        return Positioned(
          left: 12,
          right: 12,
          bottom: bottom,
          child: IgnorePointer(
            child: Center(
              child: Container(
                key: const ValueKey('lucky_box_claim_notice'),
                constraints: const BoxConstraints(maxWidth: 340),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xE6B83E08), Color(0xE67A2604)]),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFFFE082), width: 1.4),
                  boxShadow: const [
                    BoxShadow(color: Color(0x80000000), blurRadius: 12, offset: Offset(0, 4)),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.monetization_on_rounded, color: Color(0xFFFFD54F), size: 18),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        LuckyBoxStrings.of('claim_notice', {'coins': LuckyBoxStrings.coins(coins)}),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (biggest) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFD54F),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          LuckyBoxStrings.of('biggest_badge'),
                          style: const TextStyle(color: Color(0xFF4A2500), fontSize: 10, fontWeight: FontWeight.w900),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
