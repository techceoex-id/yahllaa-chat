import 'dart:async';

import 'package:flutter/material.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/core/base/places.dart';
import 'package:general/src/features/lucky_box/data/lucky_box_remote.dart';
import 'package:general/src/features/lucky_box/domain/lucky_box_types.dart';
import 'package:general/src/features/lucky_box/lucky_box_controller.dart';
import 'package:general/src/features/lucky_box/lucky_box_events.dart';
import 'package:general/src/features/lucky_box/lucky_box_room_state.dart';
import 'package:general/src/features/lucky_box/lucky_box_strings.dart';
import 'package:general/src/features/lucky_box/presentation/lucky_box_picks_dialog.dart';

const Color _boxGreen = Color(0xFF0B5E46);
const Color _boxBg = Color(0xFFF1F2F4);
const Color _boxText = Color(0xFF1F2937);
const Color _boxMuted = Color(0xFF6B7280);
const Color _boxLine = Color(0xFFE3E5E8);
const Color _sheetTop = Color(0xFF8E0B45);
const Color _sheetBottom = Color(0xFFC2185B);
const Color _sheetTabs = Color(0xFF2B1B4D);
const Color _sheetYellow = Color(0xFFFFD54F);

/// Halaman arena Lucky Box: daftar kotak terbuka (arena atau satu room lewat `venue_id`), tombol lempar kotak,
/// tombol buka/ikut undian, banner pemenang Super Box dan riwayat.
class LuckyBoxHallPage extends StatefulWidget {
  const LuckyBoxHallPage({super.key, this.venueId});

  final String? venueId;

  @override
  State<LuckyBoxHallPage> createState() => _LuckyBoxHallPageState();
}

class _LuckyBoxHallPageState extends State<LuckyBoxHallPage> {
  LuckyBoxRemote get _remote => di<LuckyBoxRemote>();

  bool _loading = true;
  String? _error;
  Map<String, dynamic> _settings = const {};
  List<Map<String, dynamic>> _types = const [];
  List<Map<String, dynamic>> _boxes = const [];
  Map<String, dynamic>? _banner;
  int _serverOffset = 0;
  final Set<int> _picking = <int>{};
  Timer? _tick;
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    LuckyBoxEvents.tick.addListener(_onEvent);
    _loadConfig();
    _loadBoxes();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _boxes.isNotEmpty) setState(() {});
    });
    _refresh = Timer.periodic(const Duration(seconds: 15), (_) => _loadBoxes());
  }

  @override
  void dispose() {
    LuckyBoxEvents.tick.removeListener(_onEvent);
    _tick?.cancel();
    _refresh?.cancel();
    super.dispose();
  }

  void _onEvent() {
    if (mounted) _loadBoxes();
  }

  int get _nowSeconds => DateTime.now().millisecondsSinceEpoch ~/ 1000 + _serverOffset;

  Future<void> _loadConfig() async {
    final reply = await _remote.config();
    if (!mounted || !reply.ok || reply.data == null) return;
    final data = reply.data!;
    final settingsMap = data['settings'] is Map ? Map<String, dynamic>.from(data['settings'] as Map) : const <String, dynamic>{};
    LuckyBoxVariables.applySettings(settingsMap);
    setState(() {
      _settings = settingsMap;
      final rawTypes = data['types'];
      _types = rawTypes is List
          ? rawTypes.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : const [];
    });
  }

  Future<void> _loadBoxes() async {
    final reply = await _remote.open(venueId: widget.venueId);
    if (!mounted) return;
    if (!reply.ok || reply.data == null) {
      setState(() {
        _loading = false;
        _error = reply.message.isEmpty ? LuckyBoxStrings.of('pick_failed') : reply.message;
      });
      return;
    }
    final data = reply.data!;
    final serverTime = data['server_time'];
    setState(() {
      _loading = false;
      _error = null;
      final rawBoxes = data['boxes'];
      _boxes = rawBoxes is List
          ? rawBoxes.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : const [];
      _banner = data['banner'] is Map ? Map<String, dynamic>.from(data['banner'] as Map) : null;
      if (serverTime is num) {
        _serverOffset = serverTime.toInt() - (DateTime.now().millisecondsSinceEpoch ~/ 1000);
      }
    });
  }

  void _toast(String message, {bool error = false}) {
    if (!mounted) return;
    if (error) {
      AppToast.error(context, message);
    } else {
      AppToast.success(context, message);
    }
  }

  Future<void> _pick(Map<String, dynamic> box) async {
    final id = (box['id'] as num?)?.toInt() ?? 0;
    if (id <= 0 || _picking.contains(id)) return;
    setState(() => _picking.add(id));
    final reply = await _remote.pick(id);
    if (!mounted) return;
    setState(() => _picking.remove(id));
    if (!reply.ok) {
      _toast(reply.message.isEmpty ? LuckyBoxStrings.of('pick_failed') : reply.message, error: true);
      return;
    }
    final type = reply.data?['type']?.toString() ?? 'normal';
    final coins = (reply.data?['coins'] as num?)?.toInt() ?? 0;
    if (type != 'super' && coins > 0) {
      unawaited(Places.call('wallet.balance', {'op': 'adjust', 'coins': coins}).catchError((_) => null));
    }
    final updated = reply.data?['box'];
    if (updated is Map) {
      final updatedBox = Map<String, dynamic>.from(updated);
      setState(() {
        final list = List<Map<String, dynamic>>.from(_boxes);
        final index = list.indexWhere((b) => ((b['id'] as num?)?.toInt() ?? 0) == id);
        if (index >= 0) {
          list[index] = updatedBox;
        } else {
          list.insert(0, updatedBox);
        }
        _boxes = list;
      });
    }
    _toast(type == 'super'
        ? LuckyBoxStrings.of('joined')
        : LuckyBoxStrings.of('picked', {'coins': LuckyBoxStrings.coins(coins)}));
    _loadBoxes();
  }

  Future<void> _openSendSheet() async {
    if (_types.isEmpty) {
      await _loadConfig();
    }
    if (!mounted) return;
    if (_types.isEmpty) {
      _toast(LuckyBoxStrings.of('send_failed'), error: true);
      return;
    }

    final result = await showModalBottomSheet<LuckyBoxParam>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x99000000),
      builder: (_) => _LuckyBoxSendSheet(types: _types, venueId: widget.venueId),
    );

    if (result == null || !mounted) return;
    final reply = await _remote.send(result);
    if (!mounted) return;
    if (!reply.ok) {
      _toast(reply.message.isEmpty ? LuckyBoxStrings.of('send_failed') : reply.message, error: true);
      return;
    }
    final sentBox = reply.data?['box'];
    if (sentBox is Map) {
      final box = Map<String, dynamic>.from(sentBox);
      final venueId = LuckyBoxRoomState.venueIdOf(box);
      if (venueId != null && LuckyBoxRoomState.instance.activeRoomId == venueId.toString()) {
        LuckyBoxRoomState.instance.upsertBox(venueId.toString(), box);
      }
    }
    unawaited(Places.call('wallet.balance', {'op': 'changed'}).catchError((_) => null));
    _toast(LuckyBoxStrings.of('sent'));
    _loadBoxes();
  }

  Future<void> _openHistory() async {
    final reply = await _remote.history();
    if (!mounted) return;
    final data = reply.data;
    final sent = (data?['sent'] is List)
        ? (data!['sent'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];
    final picked = (data?['picked'] is List)
        ? (data!['picked'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.65,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  LuckyBoxStrings.of('history'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _boxText),
                ),
              ),
              if (sent.isEmpty && picked.isEmpty)
                Expanded(child: Center(child: Text(LuckyBoxStrings.of('history_empty'))))
              else
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      if (sent.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(LuckyBoxStrings.of('history_sent'), style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      for (final box in sent) _historyTile(box, sent: true),
                      if (picked.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(LuckyBoxStrings.of('history_picked'), style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      for (final box in picked) _historyTile(box, sent: false),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _historyTile(Map<String, dynamic> box, {required bool sent}) {
    final type = (box['type'] as num?)?.toInt() ?? 0;
    final coins = (box['coins'] as num?)?.toInt() ?? 0;
    final myPick = box['my_pick'] is Map ? Map<String, dynamic>.from(box['my_pick'] as Map) : null;
    final isWinner = myPick?['is_winner'] == true;
    final won = (myPick?['coins'] as num?)?.toInt() ?? 0;
    final subtitle = sent
        ? LuckyBoxStrings.of('catchers', {
            'used': '${(box['used_num'] as num?)?.toInt() ?? 0}',
            'total': '${(box['users_num'] as num?)?.toInt() ?? 0}',
          })
        : (isWinner
            ? LuckyBoxStrings.of('won', {'coins': LuckyBoxStrings.coins(won)})
            : (type == 1 ? LuckyBoxStrings.of('waiting_draw') : LuckyBoxStrings.of('picked', {'coins': LuckyBoxStrings.coins(won)})));
    return ListTile(
      dense: true,
      leading: Icon(
        type == 0 ? Icons.card_giftcard : Icons.auto_awesome,
        color: type == 0 ? Colors.orange : Colors.deepPurple,
      ),
      title: Text('${type == 0 ? LuckyBoxStrings.of('normal') : LuckyBoxStrings.of('super')} · ${LuckyBoxStrings.coins(coins)}'),
      subtitle: Text(subtitle),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _boxBg,
      appBar: AppBar(
        backgroundColor: _boxBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        foregroundColor: _boxText,
        title: Text(
          LuckyBoxStrings.of('title'),
          style: const TextStyle(color: _boxText, fontSize: 18, fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: LuckyBoxStrings.of('history'),
            icon: const Icon(Icons.history, color: _boxText),
            onPressed: _openHistory,
          ),
          IconButton(
            tooltip: LuckyBoxStrings.of('refresh'),
            icon: const Icon(Icons.refresh, color: _boxText),
            onPressed: _loadBoxes,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openSendSheet,
        backgroundColor: _boxGreen,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.card_giftcard),
        label: Text(LuckyBoxStrings.of('send_box')),
      ),
      body: RefreshIndicator(
        onRefresh: _loadBoxes,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_boxes.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 64),
                child: Center(
                  child: Text(LuckyBoxStrings.of('empty'), style: const TextStyle(color: _boxMuted)),
                ),
              )
            else
              for (final box in _boxes) _buildBoxCard(box),
          ],
        ),
      ),
    );
  }

  Widget _buildBoxCard(Map<String, dynamic> box) {
    final id = (box['id'] as num?)?.toInt() ?? 0;
    final type = (box['type'] as num?)?.toInt() ?? 0;
    final isSuper = type == 1;
    final coins = (box['coins'] as num?)?.toInt() ?? 0;
    final notUsed = (box['not_used_num'] as num?)?.toInt() ?? 0;
    final endAt = (box['end_at'] as num?)?.toInt() ?? 0;
    final remaining = endAt - _nowSeconds;
    final isOwner = box['is_owner'] == true;
    final isJoined = box['is_joined'] == true;
    final showList = isOwner || isJoined || notUsed <= 0;
    final sender = box['sender'] is Map ? Map<String, dynamic>.from(box['sender'] as Map) : const <String, dynamic>{};
    final senderName = sender['name']?.toString() ?? '';
    final imageUrl = sender['image_url']?.toString() ?? '';
    final initial = senderName.trim().isEmpty ? '?' : senderName.trim().substring(0, 1);
    final picking = _picking.contains(id);
    final expired = endAt > 0 && remaining <= 0;

    final Widget action = SizedBox(
      height: 42,
      child: FilledButton(
        onPressed: picking
            ? null
            : (showList ? () => showLuckyBoxPicksDialog(context, box) : (expired ? null : () => _pick(box))),
        style: FilledButton.styleFrom(
          backgroundColor: _boxGreen,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
        ),
        child: picking
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : Text(
                isOwner
                    ? LuckyBoxStrings.of('your_box')
                    : (showList ? LuckyBoxStrings.of('view_list') : (isSuper ? LuckyBoxStrings.of('join_draw') : LuckyBoxStrings.of('open'))),
              ),
      ),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _boxLine),
        boxShadow: const [
          BoxShadow(color: Color(0x0F000000), blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: _boxGreen,
            backgroundImage: imageUrl.isNotEmpty ? NetworkImage(imageUrl) : null,
            child: imageUrl.isEmpty
                ? Text(initial, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold))
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  senderName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _boxText, fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.monetization_on_rounded, color: Color(0xFFD4A017), size: 19),
                    const SizedBox(width: 4),
                    Text(
                      LuckyBoxStrings.coins(coins),
                      style: const TextStyle(color: _boxText, fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: _boxGreen,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        isSuper ? LuckyBoxStrings.of('super') : LuckyBoxStrings.of('normal'),
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE5E7EB),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        LuckyBoxStrings.of('remaining_count', {'count': '$notUsed'}),
                        style: const TextStyle(color: Color(0xFF4B5563), fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.access_time, color: _boxMuted, size: 14),
                        const SizedBox(width: 3),
                        Text(
                          expired ? LuckyBoxStrings.of('expired') : LuckyBoxStrings.clock(remaining),
                          style: const TextStyle(
                            color: _boxMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          action,
        ],
      ),
    );
  }
}

class _LuckyBoxSendSheet extends StatefulWidget {
  const _LuckyBoxSendSheet({required this.types, this.venueId});

  final List<Map<String, dynamic>> types;
  final String? venueId;

  @override
  State<_LuckyBoxSendSheet> createState() => _LuckyBoxSendSheetState();
}

class _LuckyBoxSendSheetState extends State<_LuckyBoxSendSheet> {
  int _tab = 0;
  int _typeIndex = 0;
  int _quantity = 1;
  bool _sendGlobal = false;

  static int _typeOf(Map<String, dynamic> box) => (box['type'] as num?)?.toInt() ?? 0;

  List<Map<String, dynamic>> get _filtered => widget.types.where((t) => _typeOf(t) == _tab).toList();

  Map<String, dynamic>? get _selectedBox {
    final list = _filtered;
    if (list.isEmpty) return null;
    final index = _typeIndex.clamp(0, list.length - 1).toInt();
    return list[index];
  }

  List<int> _quantitiesOf(Map<String, dynamic> box) {
    final raw = box['quantities'];
    final out = <int>[];
    if (raw is List) {
      for (final value in raw) {
        final parsed = value is num ? value.toInt() : int.tryParse('${value ?? ''}');
        if (parsed != null && parsed > 0 && !out.contains(parsed)) out.add(parsed);
      }
    }
    if (out.isEmpty) {
      final fallback = (box['users_num'] as num?)?.toInt() ?? 1;
      out.add(fallback > 0 ? fallback : 1);
    }
    out.sort();
    return out;
  }

  @override
  void initState() {
    super.initState();
    _tab = widget.types.any((t) => _typeOf(t) == 0) ? 0 : 1;
    _sendGlobal = widget.venueId == null;
    _resetSelection();
  }

  void _resetSelection() {
    final list = _filtered;
    if (list.isEmpty) {
      _typeIndex = 0;
      _quantity = 1;
      return;
    }
    _typeIndex = list.length > 1 ? (list.length == 3 ? 1 : 0) : 0;
    final quantities = _quantitiesOf(list[_typeIndex]);
    _quantity = quantities.length > 1 ? quantities[(quantities.length / 2).floor()] : quantities.first;
  }

  void _selectTab(int tab) {
    if (_tab == tab) return;
    setState(() {
      _tab = tab;
      _resetSelection();
    });
  }

  void _selectType(int index) {
    final list = _filtered;
    if (index < 0 || index >= list.length) return;
    setState(() {
      _typeIndex = index;
      final quantities = _quantitiesOf(list[index]);
      if (!quantities.contains(_quantity)) {
        _quantity = quantities.length > 1 ? quantities[(quantities.length / 2).floor()] : quantities.first;
      }
    });
  }

  int _durationMinutes(Map<String, dynamic> box) {
    final minutes = (box['duration_minutes'] as num?)?.toInt() ?? 0;
    if (minutes > 0) return minutes;
    final hours = (box['duration_hours'] as num?)?.toInt() ?? 24;
    return hours > 0 ? hours * 60 : 1440;
  }

  Widget _segment(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: _sheetYellow, width: 1.5),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: selected ? const Color(0xFF2B1B4D) : _sheetYellow,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _segmentedRow(List<Widget> items) {
    if (items.isEmpty) return const SizedBox.shrink();
    if (items.length <= 4) {
      return Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: Padding(
                padding: EdgeInsetsDirectional.only(end: i == items.length - 1 ? 0 : 8),
                child: items[i],
              ),
            ),
        ],
      );
    }
    return Wrap(spacing: 8, runSpacing: 8, children: items);
  }

  @override
  Widget build(BuildContext context) {
    final list = _filtered;
    final selected = _selectedBox;
    final quantities = selected == null ? const <int>[] : _quantitiesOf(selected);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_sheetTop, _sheetBottom],
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: _sheetTabs,
                  child: Row(
                    children: [
                      Expanded(child: _tabButton(0, LuckyBoxStrings.of('tab_normal'))),
                      Expanded(child: _tabButton(1, LuckyBoxStrings.of('tab_super'))),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.venueId != null) ...[
                        Row(
                          children: [
                            Expanded(
                              child: _segment(
                                LuckyBoxStrings.of('to_global'),
                                _sendGlobal,
                                () => setState(() => _sendGlobal = true),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _segment(
                                LuckyBoxStrings.of('to_room'),
                                !_sendGlobal,
                                () => setState(() => _sendGlobal = false),
                              ),
                            ),
                          ],
                        ),
                        if (_sendGlobal)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              LuckyBoxStrings.of('to_global_hint'),
                              style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 11),
                            ),
                          ),
                        const SizedBox(height: 14),
                      ],
                      Text(
                        LuckyBoxStrings.of('coins'),
                        style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      if (list.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Text(
                            LuckyBoxStrings.of('empty'),
                            style: const TextStyle(color: Color(0xCCFFFFFF)),
                          ),
                        )
                      else
                        _segmentedRow([
                          for (var i = 0; i < list.length; i++)
                            _segment(
                              LuckyBoxStrings.coins((list[i]['coins'] as num?)?.toInt() ?? 0),
                              i == _typeIndex.clamp(0, list.length - 1).toInt(),
                              () => _selectType(i),
                            ),
                        ]),
                      const SizedBox(height: 18),
                      Text(
                        LuckyBoxStrings.of('quantity'),
                        style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      _segmentedRow([
                        for (final value in quantities)
                          _segment(
                            '$value',
                            value == _quantity,
                            () => setState(() => _quantity = value),
                          ),
                      ]),
                      if (selected != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Builder(builder: (_) {
                            final coins = (selected['coins'] as num?)?.toInt() ?? 0;
                            final effectiveCount = coins > 0 && _quantity > coins ? coins : _quantity;
                            final average = effectiveCount > 0 ? coins ~/ effectiveCount : 0;
                            final minShare = average > 0 ? (average * 0.5).floor().clamp(1, average).toInt() : 0;
                            return Text(
                              LuckyBoxStrings.of('send_summary', {
                                'coins': LuckyBoxStrings.coins(coins),
                                'count': '$effectiveCount',
                                'min': LuckyBoxStrings.coins(minShare),
                              }),
                              style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 11, fontWeight: FontWeight.w600),
                            );
                          }),
                        ),
                      const SizedBox(height: 22),
                      GestureDetector(
                        onTap: selected == null
                            ? null
                            : () {
                                Navigator.pop(
                                  context,
                                  LuckyBoxParam(
                                    boxId: '${selected['id']}',
                                    quantity: '$_quantity',
                                    venueId: _sendGlobal ? null : widget.venueId,
                                    fromVenueId: widget.venueId,
                                  ),
                                );
                              },
                        child: Container(
                          height: 54,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(colors: [Color(0xFFFFC107), Color(0xFFFF6F00)]),
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: const [
                              BoxShadow(color: Color(0x66000000), blurRadius: 12, offset: Offset(0, 4)),
                            ],
                          ),
                          child: Center(
                            child: Text(
                              LuckyBoxStrings.of('send'),
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF3A1D00)),
                            ),
                          ),
                        ),
                      ),
                      if (selected != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: Text(
                            LuckyBoxStrings.of('send_hint', {
                              'duration': LuckyBoxStrings.durationText(_durationMinutes(selected)),
                            }),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.4),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tabButton(int tab, String label) {
    final selected = _tab == tab;
    return GestureDetector(
      onTap: () => _selectTab(tab),
      behavior: HitTestBehavior.opaque,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? Colors.white : const Color(0xB3FFFFFF),
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Container(
            height: 3,
            width: 76,
            color: selected ? Colors.white : Colors.transparent,
          ),
        ],
      ),
    );
  }
}
