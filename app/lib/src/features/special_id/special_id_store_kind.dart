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
          height: ware?.capsuleHeight ?? 22,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (plate != null) ...[
                // the plate is exactly the height of the capsule, so the two are one short line
                _PlateBox(height: ware?.capsuleHeight ?? 22, child: CacheSvgaWidget(url: plate.url, width: 26, height: 26, boxFit: BoxFit.contain, pauseWhenHidden: true)),
                const SizedBox(width: 4),
              ],
              _RunningNumber(
                value: item.title?.isNotEmpty == true ? item.title! : (item.name ?? ''),
                colors: ware?.colors ?? const <String>[],
                effect: ware?.effect ?? '',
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
      height: ware?.capsuleHeight ?? 22,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ware?.plate != null) ...[
            _PlateBox(height: ware?.capsuleHeight ?? 22, child: CacheSvgaWidget(url: ware!.plate!.url, width: 26, height: 26, boxFit: BoxFit.contain)),
            const SizedBox(width: 5),
          ],
          _RunningNumber(
            value: item.title?.isNotEmpty == true ? item.title! : (item.name ?? ''),
            colors: ware?.colors ?? const <String>[],
            effect: ware?.effect ?? '',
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

/// The number alone (no "ID:" before it), in the panel's 1-4 colours. With a running effect the colours slide across the digits.
class _RunningNumber extends StatefulWidget {
  const _RunningNumber({required this.value, required this.colors, required this.effect, required this.fontSize});

  final String value;
  final List<String> colors;
  final String effect;
  final double fontSize;

  @override
  State<_RunningNumber> createState() => _RunningNumberState();
}

class _RunningNumberState extends State<_RunningNumber> with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  List<Color> get _stops => [for (final c in widget.colors) Methods.safeHexColor(c)].whereType<Color>().toList();

  bool get _runs => _stops.length > 1 && widget.effect.isNotEmpty && widget.effect != 'none';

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
    if (_runs) {
      _ctrl ??= AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();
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

  @override
  Widget build(BuildContext context) {
    final stops = _stops;
    final style = TextStyle(
      fontSize: widget.fontSize,
      fontWeight: FontWeight.w800,
      height: 1.1,
      color: stops.isEmpty ? Colors.white : stops.first,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final text = Text(widget.value, maxLines: 1, softWrap: false, style: style);
    if (stops.length < 2) return text;
    // a loop of the colours (the first again at the end) so the slide has no seam
    final loop = [...stops, stops.first];
    final ctrl = _ctrl;
    Widget shade(double t) => ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (rect) => LinearGradient(
            colors: loop,
            tileMode: TileMode.repeated,
            transform: GradientTranslation(rect.width * t),
          ).createShader(Rect.fromLTWH(0, 0, rect.width, rect.height)),
          child: text,
        );
    return ctrl == null ? shade(0) : AnimatedBuilder(animation: ctrl, builder: (_, __) => shade(ctrl.value));
  }
}

/// Moves a gradient sideways by [dx] pixels (the running colours).
class GradientTranslation extends GradientTransform {
  const GradientTranslation(this.dx);
  final double dx;
  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) => Matrix4.translationValues(dx, 0, 0);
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
