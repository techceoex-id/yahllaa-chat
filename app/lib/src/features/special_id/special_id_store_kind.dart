import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/features/animated_media/widgets/cache_svga_widget.dart';
import 'package:general/src/features/mall/bag_time_left.dart';
import 'package:general/src/features/mall/bag_types.dart';
import 'package:general/src/features/mall/mall.dart';
import 'package:general/src/features/mall/mall_strings.dart';
import 'package:general/src/features/room/presentation/component/profile/profile_card_preview.dart';
import 'package:general/src/features/special_id/special_id_models.dart';
import 'package:general/src/features/special_id/special_id_remote.dart';

/// The ID Cantik tab of the store. Nothing here draws a page: the store draws its own grid, cell, balance bar and Send / Purchase for every
/// kind; this kind gives it the IDs (from the Special ID module, not from `mall/wares`), the picture of a cell (the animated plate beside the
/// number, in the number's colours), the preview (my own profile card wearing this ID) and the purchase.
class SpecialIdStoreKind extends StoreKind {
  SpecialIdStoreKind();

  /// The ware type of the tab. The panel's store types list names the same number to order or stop the tab.
  static const int type = 25;

  /// The key of a cell's preview, for tests.
  static const Key cellKey = Key('special_id_cell');

  /// The IDs of the last load, by store id: the cell reads the plate and colours from here.
  final Map<String, SpecialIdWare> _byId = {};
  List<SpecialIdCategory> _categories = const [];

  @override
  int get wareType => type;

  // translation keys: the language of the app decides the words
  @override
  String get label => MallStrings.specialIdTab;
  @override
  String get emptyTitle => MallStrings.specialIdEmptyTitle;
  @override
  String get emptySub => MallStrings.specialIdEmptySub;

  @override
  Future<Object?> loadExtra() async {
    final data = await SpecialIdRemote(di<DioFactory>()).list();
    _categories = data.categories;
    _byId
      ..clear()
      ..addEntries([for (final w in data.wares) MapEntry('${w.id}', w)]);
    return data;
  }

  /// The store's grid is built from its own list; this tab's IDs come from the Special ID module, so the tab hands the grid its own items.
  @override
  Widget? buildTab(BuildContext context, StoreKindTab tab) {
    final data = tab.state.extras[type];
    if (data is! SpecialIdData) return null;
    return tab.grid(
      items: visibleItems(const [], data, tab.state.picks[type]),
      isLoading: tab.state.tab(type).request.isLoading,
      gridKey: const ValueKey('special_id_grid'),
    );
  }

  @override
  List<MallEntity> visibleItems(List<MallEntity> items, Object? extra, int? picked) {
    final data = extra is SpecialIdData ? extra : null;
    if (data == null) return const [];
    final pick = effectivePick(items, extra, picked);
    return [
      for (final w in data.wares)
        if (pick == null || pick == 0 || w.categoryId == pick) w.toMall(),
    ];
  }

  @override
  int? effectivePick(List<MallEntity> items, Object? extra, int? picked) => picked;

  @override
  List<int> pickIds(Object? extra) => const [];

  @override
  StoreKindCell? cell(BuildContext context, MallEntity item, {required VoidCallback preview}) {
    final ware = _byId[item.id ?? ''];
    final plate = ware?.plate;
    return StoreKindCell(
      topLine: daysOfAWare(item.expire ?? 0),
      dimmed: item.isHeld,
      center: GestureDetector(
        key: cellKey,
        behavior: HitTestBehavior.opaque,
        onTap: preview,
        child: _Capsule(
          colors: ware?.capsuleColors ?? const <String>[],
          height: (ware?.capsuleHeight ?? 22).toDouble(),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (plate != null) ...[
                // the plate is exactly the height of the capsule, so the two are one short line
                _PlateBox(height: (ware?.capsuleHeight ?? 22).toDouble(), child: CacheSvgaWidget(url: plate.url, width: 26, height: 26, boxFit: BoxFit.contain, pauseWhenHidden: true)),
                const SizedBox(width: 4),
              ],
              _RunningNumber(
                value: item.title?.isNotEmpty == true ? item.title! : (item.name ?? ''),
                colors: ware?.colors ?? const <String>[],
                effect: ware?.effect ?? '',
                shineStyle: ware?.shineStyle ?? '',
                shineColor: ware?.shineColor ?? '#FFFFFF',
                shineSeconds: ware?.shineSeconds ?? 3,
                fontSize: (ware?.numberSize ?? 15).toDouble(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void previewTap(BuildContext context, MallEntity item, MallOrBagType tabType) {
    // my own profile card wearing this ID: its value, colour and effect
    showDialog<void>(
      context: context,
      barrierColor: AppRole.shadow(0.6),
      builder: (_) => Center(
        child: Material(
          color: Colors.transparent,
          child: ProfileCardPreview(
            idValue: item.title?.isNotEmpty == true ? item.title : item.name,
            idStyle: item.idStyle,
          ),
        ),
      ),
    );
  }

  @override
  Widget? confirmPreview(MallEntity item) {
    final ware = _byId[item.id ?? ''];
    return _Capsule(
      colors: ware?.capsuleColors ?? const <String>[],
      height: (ware?.capsuleHeight ?? 22).toDouble(),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ware?.plate != null) ...[
            _PlateBox(height: (ware?.capsuleHeight ?? 22).toDouble(), child: CacheSvgaWidget(url: ware!.plate!.url, width: 26, height: 26, boxFit: BoxFit.contain)),
            const SizedBox(width: 5),
          ],
          _RunningNumber(
            value: item.title?.isNotEmpty == true ? item.title! : (item.name ?? ''),
            colors: ware?.colors ?? const <String>[],
            effect: ware?.effect ?? '',
            shineStyle: ware?.shineStyle ?? '',
            shineColor: ware?.shineColor ?? '#FFFFFF',
            shineSeconds: ware?.shineSeconds ?? 3,
            fontSize: (ware?.numberSize ?? 15).toDouble() + 1,
          ),
        ],
      ),
    );
  }

  @override
  String? heldLabel(MallEntity item, BuildContext context) => item.isHeld ? MallStrings.specialIdTaken.tr() : null;

  @override
  bool get hasOwnPurchase => true;

  @override
  ResultFuture<BaseResponse<String>>? buy(String itemId, String idempotencyKey) {
    final id = int.tryParse(itemId);
    if (id == null) return null;
    return SpecialIdRemote(di<DioFactory>()).buy(id, idempotencyKey);
  }

  @override
  bool isReservedFailure(Object failure) => '$failure'.toLowerCase().contains('pemilik') || '$failure'.toLowerCase().contains('taken');

  @override
  String reservedMessage() => MallStrings.specialIdTaken.tr();
}

/// The pill the number sits in: fully round ends (stadium), the panel's colours when it gives them, and a low, tight body so the plate and
/// the number stay one short line.
class _Capsule extends StatelessWidget {
  const _Capsule({required this.colors, required this.child, this.height = 22});

  final double height;

  final List<String> colors;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final stops = [for (final c in colors) Methods.safeHexColor(c)].whereType<Color>().toList();
    // the capsule is shorter than the plate: the plate (26) stays whole and rises a little above and below the pill
    return Container(
      height: height,
      clipBehavior: Clip.none,
      padding: const EdgeInsets.only(left: 2, right: 10),
      decoration: BoxDecoration(
        color: stops.isEmpty ? AppRole.shadow(0.35) : (stops.length == 1 ? stops.first : null),
        gradient: stops.length > 1 ? LinearGradient(colors: stops) : null,
        borderRadius: BorderRadius.circular(999),
      ),
      child: child,
    );
  }
}

/// The number alone (no "ID:" before it), in the panel's 1-4 colours and with the panel's shine: the colours slide across the digits
/// when there are two or more, and the shine passes over them (or turns around them) for the seconds the panel asks for.
class _RunningNumber extends StatefulWidget {
  const _RunningNumber({
    required this.value,
    required this.colors,
    required this.effect,
    required this.shineStyle,
    required this.shineColor,
    required this.shineSeconds,
    required this.fontSize,
  });

  final String value;
  final List<String> colors;
  final String effect;
  final String shineStyle;
  final String shineColor;
  final int shineSeconds;
  final double fontSize;

  @override
  State<_RunningNumber> createState() => _RunningNumberState();
}

class _RunningNumberState extends State<_RunningNumber> with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  List<Color> get _stops => [for (final c in widget.colors) Methods.safeHexColor(c)].whereType<Color>().toList();

  /// The colours run only when there are two or more and the panel's effect is not off.
  bool get _runs => _stops.length > 1 && widget.effect.isNotEmpty && widget.effect != 'none';

  bool get _shines => widget.shineStyle.isNotEmpty && widget.shineStyle != 'none';

  bool get _animated => _runs || _shines;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _RunningNumber old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (_animated) {
      final seconds = widget.shineSeconds.clamp(1, 10);
      final wanted = Duration(seconds: seconds);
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

  /// The digits in the panel's colours, sliding when there is more than one.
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
        transform: _Slide(rect.width * t),
      ).createShader(Rect.fromLTWH(0, 0, rect.width, rect.height)),
      child: text,
    );
  }

  /// A light in the panel's shine colour: a band passing over the digits, or turning around them.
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
            transform: _Turn(t),
          ).createShader(box);
        }
        return LinearGradient(
          colors: [clear, light, clear],
          stops: const [0.38, 0.5, 0.62],
          transform: _Slide(rect.width * (t * 2 - 1) * 1.8),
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

/// Moves a gradient sideways by [dx] pixels (the running colours and the passing shine).
class _Slide extends GradientTransform {
  const _Slide(this.dx);
  final double dx;
  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) => Matrix4.translationValues(dx, 0, 0);
}

/// Turns a sweep gradient by [t] of a full circle (the shine that goes around the digits).
class _Turn extends GradientTransform {
  const _Turn(this.t);
  final double t;
  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.rotationZ(t * 6.283185307179586);
}

/// The plate keeps its whole 26x26 picture inside a shorter capsule: it takes 26 of height without making the capsule taller, so the
/// animation is never squeezed or cut.
class _PlateBox extends StatelessWidget {
  const _PlateBox({required this.child, this.height = 22});
  final Widget child;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 26,
        height: height,
        child: OverflowBox(minHeight: 26, maxHeight: 26, minWidth: 26, maxWidth: 26, child: child),
      );
}
