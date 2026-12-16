import 'package:flutter/material.dart';

import 'package:general/src/core/index.dart';
import 'package:general/src/core/base/slots.dart';
import 'package:general/src/features/mall/mall_strings.dart';
import 'package:general/src/features/special_id/special_id_end_points.dart';

/// The My ID Special row of the profile menu: the IDs this user holds, which one is in use, and the Wear / Take off buttons.
/// The feature slug `id_khusus` can close the row from App Features.
final ProfileMenuEntry specialIdMenuEntry = ProfileMenuEntry(
  id: 'special_id',
  order: 46,
  feature: 'id_khusus',
  titleKey: MallStrings.specialIdMenu,
  iconBuilder: (_) => const Icon(Icons.tag, size: 24),
  onTap: (context) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const SpecialIdMinePage()),
  ),
);

/// The IDs this user owns. The server marks the one in use; wearing one replaces the UID right away.
class SpecialIdMinePage extends StatefulWidget {
  const SpecialIdMinePage({super.key});

  @override
  State<SpecialIdMinePage> createState() => _SpecialIdMinePageState();
}

class _SpecialIdMinePageState extends State<SpecialIdMinePage> {
  final DioFactory _dio = di<DioFactory>();
  List<Map<String, dynamic>> _mine = const <Map<String, dynamic>>[];
  int _wornOwnerId = 0;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await _dio.get(SpecialIdEndPoints.list);
      final body = response.data;
      final data = body is Map ? body['data'] : null;
      final rows = data is Map && data['mine'] is List ? data['mine'] as List : const <dynamic>[];
      final worn = data is Map ? data['worn'] : null;
      if (!mounted) return;
      setState(() {
        _mine = <Map<String, dynamic>>[
          for (final row in rows)
            if (row is Map) Map<String, dynamic>.from(row),
        ];
        _wornOwnerId = worn is Map ? int.tryParse('${worn['owner_id'] ?? ''}') ?? 0 : 0;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = MallStrings.specialIdLoadFailed.tr();
        _loading = false;
      });
    }
  }

  Future<void> _post(String path, Map<String, dynamic> data) async {
    setState(() => _busy = true);
    try {
      await _dio.post(path, data: data);
    } catch (_) {
      // the reload below shows the state the server actually kept
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _load();
  }

  int _ownerId(Map<String, dynamic> row) => int.tryParse('${row['owner_id'] ?? ''}') ?? 0;

  String _left(Map<String, dynamic> row) {
    if (row['permanent'] == true) return MallStrings.specialIdPermanent.tr();
    final at = DateTime.tryParse('${row['expires_at'] ?? ''}')?.toLocal();
    if (at == null) return '';
    final left = at.difference(DateTime.now());
    if (left.isNegative) return '0';
    final days = left.inDays;
    if (days >= 1) return '$days ${MallStrings.specialIdDays.tr()}';
    final hours = left.inHours;
    return hours >= 1 ? '$hours h' : '${left.inMinutes} m';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(MallStrings.specialIdMenu.tr())),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _body(),
      ),
    );
  }

  Widget _body() {
    if (_loading && _mine.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _mine.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 120),
          Center(child: Text(_error!)),
          const SizedBox(height: 12),
          Center(
            child: FilledButton(
              onPressed: _load,
              child: Text(MallStrings.specialIdRetry.tr()),
            ),
          ),
        ],
      );
    }
    if (_mine.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 120),
          Center(child: Text(MallStrings.specialIdMineEmpty.tr())),
        ],
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: _mine.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final row = _mine[index];
        final id = _ownerId(row);
        final worn = id > 0 && id == _wornOwnerId;
        final colors = row['colors'] is List ? (row['colors'] as List) : const <dynamic>[];
        final color = colors.isEmpty ? null : Methods.safeHexColor('${colors.first}');

        return Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${row['value'] ?? ''}',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: color ?? Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        worn ? MallStrings.specialIdInUse.tr() : _left(row),
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                      ),
                    ],
                  ),
                ),
                if (worn)
                  OutlinedButton(
                    onPressed: _busy ? null : () => _post('${SpecialIdEndPoints.list}/take-off', const <String, dynamic>{}),
                    child: Text(MallStrings.specialIdTakeOff.tr()),
                  )
                else
                  FilledButton(
                    onPressed: _busy ? null : () => _post('${SpecialIdEndPoints.list}/wear', <String, dynamic>{'owner_id': id}),
                    child: Text(MallStrings.specialIdWear.tr()),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
