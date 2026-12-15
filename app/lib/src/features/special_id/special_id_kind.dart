import 'package:flutter/material.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/features/mall/mall.dart';
import 'package:general/src/features/special_id/special_id_models.dart';
import 'package:general/src/features/special_id/special_id_page.dart';
import 'package:general/src/features/special_id/special_id_remote.dart';

/// The ID Cantik tab of the store. Its items come from the Special ID module's own list, not from `mall/wares`, and the tab draws its own
/// page: the number on its plate, the price, and the IDs the user holds.
class SpecialIdKind extends StoreKind {
  const SpecialIdKind();

  static const int type = 79;

  @override
  int get wareType => type;

  @override
  String get label => 'ID Cantik';

  @override
  String get emptyTitle => 'Belum ada ID';

  @override
  String get emptySub => 'ID yang dijual muncul di sini';

  @override
  Future<Object?> loadExtra() async {
    final data = await SpecialIdRemote(di<DioFactory>()).list();
    if (data == null) return const <SpecialIdWare>[];
    return data.wares;
  }

  @override
  List<MallEntity> visibleItems(List<MallEntity> items, Object? extra, int? picked) => [
        if (extra is List)
          for (final ware in extra)
            if (ware is SpecialIdWare)
              MallModel(id: '${ware.id}', name: ware.value, price: ware.price, imageType: 'png'),
      ];

  @override
  Widget? buildTab(BuildContext context, StoreKindTab tab) => const SpecialIdPage();
}
