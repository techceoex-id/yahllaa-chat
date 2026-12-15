import 'package:flutter/material.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/features/special_id/special_id_models.dart';
import 'package:general/src/features/special_id/special_id_remote.dart';

/// The number on its plate: the colours and radius the panel set for this ID.
class SpecialIdNumber extends StatelessWidget {
  const SpecialIdNumber({super.key, required this.ware, this.fontSize = 20});

  final SpecialIdWare ware;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final colors = ware.colors.isEmpty ? <Color>[const Color(0xFF7C4DFF), const Color(0xFF00B0FF)] : ware.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(ware.radius),
        gradient: LinearGradient(colors: colors.length == 1 ? [colors.first, colors.first] : colors),
      ),
      child: Text(
        ware.value,
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: fontSize, letterSpacing: 1.5),
      ),
    );
  }
}

/// The ID Cantik store tab: every ID on sale with its price, and the IDs the user holds with wear / take off.
class SpecialIdPage extends StatefulWidget {
  const SpecialIdPage({super.key});

  @override
  State<SpecialIdPage> createState() => _SpecialIdPageState();
}

class _SpecialIdPageState extends State<SpecialIdPage> {
  late final SpecialIdRemote _remote = SpecialIdRemote(di<DioFactory>());
  SpecialIdData? _data;
  bool _loading = true;
  bool _busy = false;
  int _category = 0;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final data = await _remote.list();
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
      if (data == null) _notice = 'Gagal memuat ID. Tarik ke bawah untuk coba lagi.';
    });
  }

  Future<void> _buy(SpecialIdWare ware) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Beli ID ${ware.value}?'),
        content: Text('${ware.price} koin untuk ${ware.days} hari.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Batal')),
          ElevatedButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Beli')),
        ],
      ),
    );
    if (yes != true || _busy) return;
    setState(() => _busy = true);
    final key = 'sid-${ware.id}-${DateTime.now().microsecondsSinceEpoch}';
    final ok = await _remote.buy(ware.id, key);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _notice = ok ? 'ID ${ware.value} sekarang milikmu.' : 'Pembelian gagal. Cek saldo koinmu lalu coba lagi.';
    });
    if (ok) await _load();
  }

  Future<void> _wear(SpecialIdWare ware, {required bool on}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = on ? await _remote.wear(ware.id) : await _remote.takeOff(ware.id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _notice = ok ? (on ? 'ID ${ware.value} dipakai.' : 'ID ${ware.value} dilepas.') : 'Gagal mengubah ID.';
    });
    if (ok) await _load();
  }

  List<SpecialIdWare> get _shown {
    final wares = _data?.wares ?? const <SpecialIdWare>[];
    if (_category == 0) return wares;
    return [for (final w in wares) if (w.categoryId == _category) w];
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final data = _data;
    final mine = data?.mine ?? const <SpecialIdWare>[];
    final categories = data?.categories ?? const <SpecialIdCategory>[];
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (_notice != null) ...[
            Text(_notice!, style: const TextStyle(fontSize: 12, color: Colors.orange)),
            const SizedBox(height: 8),
          ],
          if (categories.isNotEmpty)
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const Text('Semua'),
                      selected: _category == 0,
                      onSelected: (_) => setState(() => _category = 0),
                    ),
                  ),
                  for (final c in categories)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(c.name.isEmpty ? 'Kategori ${c.id}' : c.name),
                        selected: _category == c.id,
                        onSelected: (_) => setState(() => _category = c.id),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          if (mine.isNotEmpty) ...[
            const Text('ID milikku', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 6),
            for (final ware in mine)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: SpecialIdNumber(ware: ware, fontSize: 16),
                  title: Text(ware.value),
                  subtitle: Text(ware.expiresAt == null ? 'Milikmu' : 'Sampai ${ware.expiresAt}'),
                  trailing: TextButton(
                    onPressed: _busy ? null : () => _wear(ware, on: !ware.worn),
                    child: Text(ware.worn ? 'Lepas' : 'Pakai'),
                  ),
                ),
              ),
            const SizedBox(height: 10),
          ],
          const Text('ID dijual', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 6),
          if (_shown.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text('Belum ada ID yang dijual.', textAlign: TextAlign.center),
            ),
          for (final ware in _shown)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: SpecialIdNumber(ware: ware, fontSize: 16),
                title: Text(ware.value),
                subtitle: Text('${ware.price} koin · ${ware.days} hari${ware.categoryName.isEmpty ? '' : ' · ${ware.categoryName}'}'),
                trailing: ware.taken
                    ? const Text('Sudah diambil', style: TextStyle(fontSize: 11, color: Colors.grey))
                    : TextButton(
                        onPressed: _busy ? null : () => _buy(ware),
                        child: const Text('Beli'),
                      ),
              ),
            ),
        ],
      ),
    );
  }
}
