import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import 'package:general/src/core/index.dart';
import 'package:general/src/core/base/user_fields.dart';
import 'package:general/src/features/animated_media/widgets/cache_svga_widget.dart';

/// The look of one special ID as the server sends it: the `special_id` field of a user card, or `worn` in `GET /v2/special-ids`.
/// The profile draws exactly what the store draws from these fields, so the panel alone decides the capsule, the plate and the colours.
class SpecialIdLook {
  const SpecialIdLook({
    required this.value,
    this.colors = const <String>[],
    this.effect = '',
    this.shineStyle = '',
    this.shineColor = '#FFFFFF',
    this.shineSeconds = 3,
    this.capsuleColors = const <String>[],
    this.capsuleRadius = 20,
    this.capsuleHeight = 22,
    this.numberSize = 15,
    this.plateUrl = '',
    this.plateType = 'svga',
  });

  final String value;
  final List<String> colors;
  final String effect;
  final String shineStyle;
  final String shineColor;
  final int shineSeconds;
  final List<String> capsuleColors;
  final int capsuleRadius;
  final int capsuleHeight;
  final int numberSize;
  final String plateUrl;
  final String plateType;

  static int _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
  static String _str(Object? v) => '${v ?? ''}';

  static List<String> _colors(Object? raw) => [
        if (raw is List)
          for (final c in raw)
            if (_str(c).trim().isNotEmpty) _str(c).trim(),
      ];

  /// Reads the server's shape; null when there is no ID (or it has no value).
  static SpecialIdLook? fromJson(Object? json) {
    if (json is! Map) return null;
    final map = Map<String, dynamic>.from(json);
    final value = _str(map['value']).trim();
    if (value.isEmpty) return null;
    final capsule = map['capsule'] is Map ? Map<String, dynamic>.from(map['capsule'] as Map) : const <String, dynamic>{};
    final shine = map['shine'] is Map ? Map<String, dynamic>.from(map['shine'] as Map) : const <String, dynamic>{};
    final plate = map['plate'] is Map ? Map<String, dynamic>.from(map['plate'] as Map) : const <String, dynamic>{};

    return SpecialIdLook(
      value: value,
      colors: _colors(map['colors']),
      effect: _str(map['effect']),
      shineStyle: _str(shine['style']),
      shineColor: _str(shine['color']).isEmpty ? '#FFFFFF' : _str(shine['color']),
      shineSeconds: _int(shine['seconds']) == 0 ? 3 : _int(shine['seconds']),
      capsuleColors: _colors(capsule['colors']),
      capsuleRadius: _int(capsule['radius']) == 0 ? 20 : _int(capsule['radius']),
      capsuleHeight: _int(capsule['height']) == 0 ? 22 : _int(capsule['height']),
      numberSize: _int(capsule['number_size']) == 0 ? 15 : _int(capsule['number_size']),
      plateUrl: _str(plate['url']).trim(),
      plateType: _str(plate['type']).isEmpty ? 'svga' : _str(plate['type']),
    );
  }

  /// The worn ID a user card carries (`special_id`), null when the user wears none.
  static SpecialIdLook? fromExtras(UserExtras? extras) {
    final values = extras?.values;
    if (values == null) return null;
    return fromJson(values['special_id']);
  }
}

/// One short line: the capsule in the panel's colours, the SVGA plate beside it and the number, exactly as the store cell draws them.
class SpecialIdLookLine extends StatelessWidget {
  const SpecialIdLookLine({super.key, required this.look, this.animate = true, this.capsule = true});

  final SpecialIdLook look;
  final bool animate;

  /// False inside an identity chip: the chip is already the capsule, so only the plate and the number are drawn.
  final bool capsule;

  @override
  Widget build(BuildContext context) {
    final height = look.capsuleHeight.toDouble();
    final stops = [for (final c in look.capsuleColors) Methods.safeHexColor(c)].whereType<Color>().toList();
    final plate = look.plateUrl;

    final row = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (plate.isNotEmpty) ...[
            SpecialIdPlateBox(
              height: height,
              child: CacheSvgaWidget(url: plate, width: 26, height: 26, boxFit: BoxFit.contain, pauseWhenHidden: true),
            ),
            const SizedBox(width: 4),
          ],
          SpecialIdRunningNumber(
            value: look.value,
            colors: look.colors,
            effect: look.effect,
            shineStyle: look.shineStyle,
            shineColor: look.shineColor,
            shineSeconds: look.shineSeconds,
            fontSize: look.numberSize.toDouble(),
            animate: animate,
          ),
        ],
      );
    if (!capsule) return row;
    return Container(
      height: height,
      clipBehavior: Clip.none,
      padding: const EdgeInsets.only(left: 2, right: 10),
      decoration: BoxDecoration(
        color: stops.isEmpty ? AppRole.shadow(0.35) : (stops.length == 1 ? stops.first : null),
        gradient: stops.length > 1 ? LinearGradient(colors: stops) : null,
        borderRadius: BorderRadius.circular(999),
      ),
      child: row,
    );
  }
}

/// The plate keeps its whole 26x26 picture inside a shorter capsule: it takes 26 of height without making the capsule taller.
class SpecialIdPlateBox extends StatelessWidget {
  const SpecialIdPlateBox({super.key, required this.child, this.height = 22});

  final Widget child;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 26,
        height: height,
        child: OverflowBox(minHeight: 26, maxHeight: 26, minWidth: 26, maxWidth: 26, child: child),
      );
}

/// The number alone (no "ID:" before it) in the panel's 1-4 colours and with the panel's shine.
class SpecialIdRunningNumber extends StatefulWidget {
  const SpecialIdRunningNumber({
    super.key,
    required this.value,
    required this.colors,
    required this.effect,
    required this.shineStyle,
    required this.shineColor,
    required this.shineSeconds,
    required this.fontSize,
    this.animate = true,
  });

  final String value;
  final List<String> colors;
  final String effect;
  final String shineStyle;
  final String shineColor;
  final int shineSeconds;
  final double fontSize;
  final bool animate;

  @override
  State<SpecialIdRunningNumber> createState() => _SpecialIdRunningNumberState();
}

class _SpecialIdRunningNumberState extends State<SpecialIdRunningNumber> with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  List<Color> get _stops => [for (final c in widget.colors) Methods.safeHexColor(c)].whereType<Color>().toList();

  bool get _runs => widget.animate && _stops.length > 1 && widget.effect.isNotEmpty && widget.effect != 'none';

  bool get _shines => widget.animate && widget.shineStyle.isNotEmpty && widget.shineStyle != 'none';

  bool get _animated => _runs || _shines;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant SpecialIdRunningNumber old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (_animated) {
      final wanted = Duration(seconds: widget.shineSeconds.clamp(1, 10));
      if (_ctrl == null) {
        _ctrl = AnimationController(vsync: this, duration: wanted)..repeat();
      } else if (_ctrl!.duration != wanted) {
        _ctrl!..duration = wanted..repeat();
      }
    } else {
      _ctrl?.dispose();
      _ctrl = null;
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  TextStyle get _style {
    final stops = _stops;
    return TextStyle(
      fontSize: widget.fontSize,
      fontWeight: FontWeight.w800,
      height: 1.1,
      color: stops.isEmpty ? Colors.white : stops.first,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  Widget _text(TextStyle style) => Text(widget.value, maxLines: 1, softWrap: false, style: style);

  Widget _coloured(double t) {
    final text = _text(_style);
    final stops = _stops;
    if (stops.length < 2) return text;
    final loop = [...stops, stops.first];
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (rect) => LinearGradient(
        colors: loop,
        tileMode: TileMode.repeated,
        transform: _SpecialIdSlide(rect.width * t),
      ).createShader(Rect.fromLTWH(0, 0, rect.width, rect.height)),
      child: text,
    );
  }

  Widget _shine(double t) {
    final light = Methods.safeHexColor(widget.shineColor) ?? Colors.white;
    final clear = light.withValues(alpha: 0.0);
    final orbit = widget.shineStyle == 'orbit';
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (rect) {
        final box = Rect.fromLTWH(0, 0, rect.width, rect.height);
        if (orbit) {
          return SweepGradient(
            colors: [clear, light, clear],
            stops: const [0.0, 0.5, 1.0],
            transform: _SpecialIdTurn(t),
          ).createShader(box);
        }
        return LinearGradient(
          colors: [clear, light, clear],
          stops: const [0.38, 0.5, 0.62],
          transform: _SpecialIdSlide(rect.width * (t * 2 - 1) * 1.8),
        ).createShader(box);
      },
      child: _text(_style.copyWith(color: Colors.white)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _ctrl;
    if (ctrl == null) return _coloured(0);
    return AnimatedBuilder(
      animation: ctrl,
      builder: (_, __) {
        final t = ctrl.value;
        final base = _coloured(_runs ? t : 0);
        if (!_shines) return base;
        return Stack(
          alignment: Alignment.center,
          children: [base, _shine(t)],
        );
      },
    );
  }
}

class _SpecialIdSlide extends GradientTransform {
  const _SpecialIdSlide(this.dx);
  final double dx;
  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) => Matrix4.translationValues(dx, 0, 0);
}

class _SpecialIdTurn extends GradientTransform {
  const _SpecialIdTurn(this.t);
  final double t;
  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) => Matrix4.rotationZ(t * 6.283185307179586);
}
