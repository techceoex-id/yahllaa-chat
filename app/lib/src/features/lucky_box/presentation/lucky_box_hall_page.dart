import 'dart:async';

import 'package:flutter/material.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/features/lucky_box/data/lucky_box_remote.dart';
import 'package:general/src/features/lucky_box/domain/lucky_box_types.dart';
import 'package:general/src/features/lucky_box/lucky_box_events.dart';
import 'package:general/src/features/lucky_box/lucky_box_room_state.dart';
import 'package:general/src/features/lucky_box/lucky_box_strings.dart';

/// Halaman arena Lucky Box: daftar kotak terbuka (arena atau satu room lewat `venue_id`), tombol lempar kotak,
/// tombol tangkap/ikut daftar, banner pemenang Super Box dan riwayat.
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
    setState(() {
      _settings = data['settings'] is Map ? Map<String, dynamic>.from(data['settings'] as Map) : const {};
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
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        backgroundColor: error ? Colors.red.shade700 : null,
      ));
  }

  Future<void> _pick(Map<String, dynamic> box) async {
    final id = (box['id'] as num?)?.toInt() ?? 0;
    if (id <= 0) return;
    final reply = await _remote.pick(id);
    if (!mounted) return;
    if (!reply.ok) {
      _toast(reply.message.isEmpty ? LuckyBoxStrings.of('pick_failed') : reply.message, error: true);
      return;
    }
    final type = reply.data?['type']?.toString() ?? 'normal';
    final coins = (reply.data?['coins'] as num?)?.toInt() ?? 0;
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
      builder: (sheetContext) {
        var typeIndex = 0;
        var count = (_types[typeIndex]['users_num'] as num?)?.toInt() ?? 1;
        var sendGlobal = widget.venueId == null;
        return StatefulBuilder(builder: (context, setSheetState) {
          final type = _types[typeIndex];
          final maxCount = (type['users_num'] as num?)?.toInt() ?? 1;
          final coins = (type['coins'] as num?)?.toInt() ?? 0;
          final per = maxCount > 0 ? coins ~/ maxCount : coins;
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.venueId != null) ...[
                    Text(LuckyBoxStrings.of('send_to'),
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            label: Text(LuckyBoxStrings.of('to_global')),
                            selected: sendGlobal,
                            onSelected: (_) => setSheetState(() => sendGlobal = true),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ChoiceChip(
                            label: Text(LuckyBoxStrings.of('to_room')),
                            selected: !sendGlobal,
                            onSelected: (_) => setSheetState(() => sendGlobal = false),
                          ),
                        ),
                      ],
                    ),
                    if (sendGlobal)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(LuckyBoxStrings.of('to_global_hint'),
                            style: Theme.of(context).textTheme.bodySmall),
                      ),
                    const SizedBox(height: 10),
                  ],
                  Text(LuckyBoxStrings.of('choose_type'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  for (var i = 0; i < _types.length; i++)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        i == typeIndex ? Icons.radio_button_checked : Icons.radio_button_off,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      title: Text(_types[i]['name']?.toString() ?? ''),
                      subtitle: Text(
                        '${( _types[i]['type'] as num?)?.toInt() == 0 ? LuckyBoxStrings.of('normal') : LuckyBoxStrings.of('super')}'
                        ' · ${LuckyBoxStrings.coins((_types[i]['coins'] as num?)?.toInt() ?? 0)}'
                        ' · ${(_types[i]['users_num'] as num?)?.toInt() ?? 1}',
                      ),
                      onTap: () => setSheetState(() {
                        typeIndex = i;
                        count = (_types[i]['users_num'] as num?)?.toInt() ?? 1;
                      }),
                    ),
                  const Divider(),
                  Text(LuckyBoxStrings.of('choose_count', {'count': '$count'}),
                      style: Theme.of(context).textTheme.bodyMedium),
                  Slider(
                    value: count.clamp(1, maxCount).toDouble(),
                    min: 1,
                    max: maxCount < 1 ? 1 : maxCount.toDouble(),
                    divisions: maxCount > 1 ? maxCount - 1 : null,
                    label: '$count',
                    onChanged: (v) => setSheetState(() => count = v.round()),
                  ),
                  Text('${LuckyBoxStrings.of('share_each', {'coins': LuckyBoxStrings.coins(per)})} · ${LuckyBoxStrings.of('coins')}: ${LuckyBoxStrings.coins(coins)}',
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(sheetContext),
                          child: Text(LuckyBoxStrings.of('cancel')),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => Navigator.pop(
                            sheetContext,
                            LuckyBoxParam(
                              boxId: '${type['id']}',
                              quantity: '$count',
                              venueId: sendGlobal ? null : widget.venueId,
                            ),
                          ),
                          child: Text(LuckyBoxStrings.of('send')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        });
      },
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
    _toast(LuckyBoxStrings.of('sent'));
    _loadBoxes();
  }

  Future<void> _openHistory() async {
    final reply = await _remote.history();
    if (!mounted) return;
    final data = reply.data;
    final sent = (data?['sent'] is List) ? (data!['sent'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];
    final picked = (data?['picked'] is List) ? (data!['picked'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.65,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(LuckyBoxStrings.of('history'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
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
                          child: Text(LuckyBoxStrings.of('history_sent'), style: Theme.of(context).textTheme.labelLarge),
                        ),
                      for (final box in sent) _historyTile(box, sent: true),
                      if (picked.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(LuckyBoxStrings.of('history_picked'), style: Theme.of(context).textTheme.labelLarge),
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
    final theme = Theme.of(context);
    final title = widget.venueId != null ? LuckyBoxStrings.of('room_boxes') : LuckyBoxStrings.of('arena');
    return Scaffold(
      appBar: AppBar(
        title: Text(LuckyBoxStrings.of('title')),
        actions: [
          IconButton(
            tooltip: LuckyBoxStrings.of('history'),
            icon: const Icon(Icons.history),
            onPressed: _openHistory,
          ),
          IconButton(
            tooltip: LuckyBoxStrings.of('refresh'),
            icon: const Icon(Icons.refresh),
            onPressed: _loadBoxes,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openSendSheet,
        icon: const Icon(Icons.card_giftcard),
        label: Text(LuckyBoxStrings.of('send_box')),
      ),
      body: RefreshIndicator(
        onRefresh: _loadBoxes,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
          children: [
            Row(
              children: [
                Icon(widget.venueId != null ? Icons.meeting_room_outlined : Icons.public, size: 20, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_banner != null) _buildBanner(theme),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_boxes.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 48),
                child: Center(child: Text(LuckyBoxStrings.of('empty'))),
              )
            else
              for (final box in _boxes) _buildBoxCard(theme, box),
          ],
        ),
      ),
    );
  }

  Widget _buildBanner(ThemeData theme) {
    final banner = _banner!;
    final winners = (banner['winners'] is List) ? (banner['winners'] as List) : const [];
    final coins = (banner['coins'] as num?)?.toInt() ?? 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(colors: [Colors.deepPurple.shade400, Colors.purple.shade700]),
      ),
      child: Row(
        children: [
          const Icon(Icons.emoji_events, color: Colors.amber, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(LuckyBoxStrings.of('super_banner'),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                Text(
                  LuckyBoxStrings.of('super_banner_line', {
                    'count': '${winners.length}',
                    'coins': LuckyBoxStrings.coins(coins),
                  }),
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBoxCard(ThemeData theme, Map<String, dynamic> box) {
    final type = (box['type'] as num?)?.toInt() ?? 0;
    final coins = (box['coins'] as num?)?.toInt() ?? 0;
    final usersNum = (box['users_num'] as num?)?.toInt() ?? 1;
    final usedNum = (box['used_num'] as num?)?.toInt() ?? 0;
    final share = (box['share'] as num?)?.toInt() ?? (usersNum > 0 ? coins ~/ usersNum : coins);
    final endAt = (box['end_at'] as num?)?.toInt() ?? 0;
    final isOwner = box['is_owner'] == true;
    final sender = box['sender'] is Map ? Map<String, dynamic>.from(box['sender'] as Map) : const <String, dynamic>{};
    final remaining = endAt - _nowSeconds;
    final isSuper = type == 1;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isSuper ? Colors.deepPurple.shade50 : Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    isSuper ? LuckyBoxStrings.of('super') : LuckyBoxStrings.of('normal'),
                    style: TextStyle(
                      color: isSuper ? Colors.deepPurple.shade700 : Colors.orange.shade800,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    sender['name']?.toString() ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  remaining > 0 ? LuckyBoxStrings.of('ends_in', {'time': LuckyBoxStrings.duration(remaining)}) : LuckyBoxStrings.of('expired'),
                  style: theme.textTheme.bodySmall?.copyWith(color: remaining > 0 ? null : theme.colorScheme.error),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const Icon(Icons.monetization_on, color: Colors.amber, size: 26),
                const SizedBox(width: 6),
                Text(
                  LuckyBoxStrings.coins(coins),
                  style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                if (!isSuper)
                  Text(LuckyBoxStrings.of('share_each', {'coins': LuckyBoxStrings.coins(share)}),
                      style: theme.textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: usersNum > 0 ? (usedNum / usersNum).clamp(0.0, 1.0) : 0,
              minHeight: 6,
              borderRadius: BorderRadius.circular(6),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    LuckyBoxStrings.of('catchers', {'used': '$usedNum', 'total': '$usersNum'}),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                if (isOwner)
                  Text(LuckyBoxStrings.of('your_box'), style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600))
                else
                  FilledButton(
                    onPressed: remaining > 0 ? () => _pick(box) : null,
                    child: Text(isSuper
                        ? LuckyBoxStrings.of('join_super')
                        : LuckyBoxStrings.of('catch', {'coins': LuckyBoxStrings.coins(share)})),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
