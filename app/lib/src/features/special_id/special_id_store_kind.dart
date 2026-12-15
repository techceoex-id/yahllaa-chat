import 'package:flutter/material.dart';
import 'package:general/src/components/id_look/decorated_id_view.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/features/animated_media/widgets/cache_svga_widget.dart';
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
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (plate != null)
              CacheSvgaWidget(url: plate.url, width: 34, height: 34, boxFit: BoxFit.contain, pauseWhenHidden: true),
            DecoratedIdView(
              value: item.title?.isNotEmpty == true ? item.title! : (item.name ?? ''),
              color: item.idStyle?.color,
              animation: item.idStyle?.animation,
              copyable: false,
            ),
          ],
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
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (ware?.plate != null) CacheSvgaWidget(url: ware!.plate!.url, width: 40, height: 40, boxFit: BoxFit.contain),
        DecoratedIdView(
          value: item.title?.isNotEmpty == true ? item.title! : (item.name ?? ''),
          color: item.idStyle?.color,
          animation: item.idStyle?.animation,
          copyable: false,
        ),
      ],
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
