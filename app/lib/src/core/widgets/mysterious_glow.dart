import 'package:flutter/material.dart';

/// The shining gold halo the ranking draws around a row whose owner turned Hide ranking on: the anonymous
/// picture keeps a soft glow that breathes, so the row reads as the mysterious one instead of a plain avatar.
class MysteriousGlow extends StatefulWidget {
  const MysteriousGlow({super.key, required this.child, this.radius = 40, this.enabled = true});

  final Widget child;

  /// The radius of the round picture inside, so the halo follows its edge.
  final double radius;

  /// false draws [child] untouched (a normal ranking row).
  final bool enabled;

  @override
  State<MysteriousGlow> createState() => _MysteriousGlowState();
}

class _MysteriousGlowState extends State<MysteriousGlow> with SingleTickerProviderStateMixin {
  late final AnimationController _breathe =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void initState() {
    super.initState();
    if (widget.enabled) _breathe.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant MysteriousGlow old) {
    super.didUpdateWidget(old);
    if (widget.enabled && !_breathe.isAnimating) {
      _breathe.repeat(reverse: true);
    } else if (!widget.enabled && _breathe.isAnimating) {
      _breathe.stop();
    }
  }

  @override
  void dispose() {
    _breathe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return AnimatedBuilder(
      animation: _breathe,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_breathe.value);
        return Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(color: const Color(0xFFFFD700).withValues(alpha: 0.30 + 0.35 * t), blurRadius: 12 + 14 * t, spreadRadius: 1 + 3 * t),
              BoxShadow(color: const Color(0xFFFFF3B0).withValues(alpha: 0.20 + 0.25 * t), blurRadius: 22 + 20 * t, spreadRadius: 0),
            ],
            border: Border.all(color: const Color(0xFFFFE066).withValues(alpha: 0.65 + 0.35 * t), width: 1.6),
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}
