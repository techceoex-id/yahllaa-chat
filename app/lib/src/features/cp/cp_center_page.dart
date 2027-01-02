import 'package:flutter/material.dart';

import 'package:general/src/core/index.dart';
import 'package:general/src/features/cp/cp_remote.dart';
import 'package:general/src/features/cp/cp_requests_page.dart';
import 'package:general/src/features/cp/cp_select_friend_sheet.dart';

/// The CP Center: my relations, the store and my bag, exactly the three tabs of the UTD CP feature.
class CpCenterPage extends StatefulWidget {
  const CpCenterPage({super.key});

  @override
  State<CpCenterPage> createState() => _CpCenterPageState();
}

class _CpCenterPageState extends State<CpCenterPage> with SingleTickerProviderStateMixin {
  final CpRemote _remote = di<CpRemote>();
  late final TabController _tabs = TabController(length: 3, vsync: this);

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _relations = const <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _store = const <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _bag = const <Map<String, dynamic>>[];
  int _maxRelations = 15;
  int _incoming = 0;
  int _outgoing = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await _remote.center();
      List<Map<String, dynamic>> list(String key) {
        final v = d[key];
        return v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];
      }

      setState(() {
        _relations = list('relations');
        _store = list('store');
        _bag = list('bag');
        _maxRelations = (d['max_relations'] as num?)?.toInt() ?? 15;
        _incoming = (d['requests_received'] as num?)?.toInt() ?? 0;
        _outgoing = (d['requests_sent'] as num?)?.toInt() ?? 0;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _buy(Map<String, dynamic> card) async {
    final price = (card['price'] as num?)?.toInt() ?? 0;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${card['title'] ?? 'CP card'}'),
        content: Text('Buy this card for $price coins?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Buy')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final id = ((card['id'] ?? card['card_id']) as num?)?.toInt() ?? 0;
      if (id <= 0) {
        _toast('Kartu ini tidak dikenali, muat ulang halaman.');
        return;
      }
      await _remote.buy(id);
      _toast('Card added to your bag');
      await _load();
      if (mounted) _tabs.animateTo(2);
    } catch (e) {
      _toast('$e');
    }
  }

  Future<void> _connect(Map<String, dynamic> card) async {
    final friend = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CpSelectFriendSheet(remote: _remote),
    );
    if (friend == null) return;
    try {
      final cardId = ((card['id'] ?? card['card_id']) as num?)?.toInt() ?? 0;
      final friendId = (friend['id'] as num?)?.toInt() ?? 0;
      if (cardId <= 0 || friendId <= 0) {
        _toast('Kartu atau teman tidak dikenali, muat ulang halaman.');
        return;
      }
      await _remote.sendRequest(cardId, friendId);
      _toast('Request sent');
      await _load();
    } catch (e) {
      _toast('$e');
    }
  }

  Future<void> _openRequests() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CpRequestsPage()));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.white,
        title: const Text('CP Center', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            tooltip: 'Requests',
            onPressed: _openRequests,
            icon: Badge(
              isLabelVisible: _incoming > 0,
              label: Text('$_incoming'),
              child: const Icon(Icons.mail_outline),
            ),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF6C4BD8), Color(0xFF9B7BF0)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              TabBar(
                controller: _tabs,
                indicatorColor: Colors.white,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white70,
                tabs: const [
                  Tab(text: 'My relations'),
                  Tab(text: 'Store'),
                  Tab(text: 'My bag'),
                ],
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: Colors.white))
                    : _error != null
                        ? _ErrorView(message: _error!, onRetry: _load)
                        : TabBarView(
                            controller: _tabs,
                            children: [
                              _relationsTab(),
                              _storeTab(),
                              _bagTab(),
                            ],
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _relationsTab() {
    if (_relations.isEmpty) {
      return const _Empty(text: 'No relations yet. Open the Store, buy a card and connect.');
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _relations.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              '${_relations.length} of $_maxRelations relations',
              style: const TextStyle(color: Colors.white70),
            ),
          );
        }
        final r = _relations[i - 1];
        final cpId = (r['id'] as num).toInt();
        final partner = (r['partner'] is Map) ? Map<String, dynamic>.from(r['partner'] as Map) : <String, dynamic>{};
        final level = (r['level'] as num?)?.toInt() ?? 1;
        final points = (r['points'] as num?)?.toInt() ?? 0;
        final next = (r['next_level_points'] as num?)?.toInt();
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: const Color(0xFFEDE7FF),
                    child: Text(
                      '${partner['name'] ?? '?'}'.characters.first.toUpperCase(),
                      style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6C4BD8)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${partner['name'] ?? 'Partner'}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        Text('${r['title'] ?? r['type'] ?? ''} · level $level', style: const TextStyle(color: Colors.black54, fontSize: 12)),
                      ],
                    ),
                  ),
                  if (r['is_primary'] == true)
                    const Chip(label: Text('Main'), visualDensity: VisualDensity.compact),
                ],
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: next == null || next <= 0 ? 1 : (points / next).clamp(0, 1).toDouble(),
                minHeight: 6,
                backgroundColor: const Color(0xFFEDE7FF),
                color: const Color(0xFF6C4BD8),
              ),
              const SizedBox(height: 6),
              Text(
                next == null ? '$points points · max level' : '$points / $next points',
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  TextButton(
                    onPressed: () async {
                      await _remote.setPrimary(cpId);
                      await _load();
                    },
                    child: const Text('Set main'),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: const Text('Break this relation?'),
                          content: const Text('The relation ends for both sides.'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Break')),
                          ],
                        ),
                      );
                      if (ok != true) return;
                      try {
                        await _remote.unbind(cpId);
                        _toast('Relation ended');
                        await _load();
                      } catch (e) {
                        _toast('$e');
                      }
                    },
                    child: const Text('Break', style: TextStyle(color: Colors.redAccent)),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _storeTab() => _cardGrid(_store, action: 'Buy', onTap: _buy);

  Widget _bagTab() {
    if (_bag.isEmpty) {
      return const _Empty(text: 'Your bag is empty. Buy a card in the Store first.');
    }
    return _cardGrid(_bag, action: 'Connect', onTap: _connect, showCount: true);
  }

  Widget _cardGrid(
    List<Map<String, dynamic>> cards, {
    required String action,
    required Future<void> Function(Map<String, dynamic>) onTap,
    bool showCount = false,
  }) {
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.05,
      ),
      itemCount: cards.length,
      itemBuilder: (context, i) {
        final c = cards[i];
        final count = ((c['qty'] ?? c['quantity']) as num?)?.toInt() ?? 0;
        final price = (c['price'] as num?)?.toInt() ?? 0;
        final limit = (c['relations_number'] as num?)?.toInt() ?? 0;
        final cardId = ((c['id'] ?? c['card_id']) as num?)?.toInt() ?? 0;
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.favorite, color: Color(0xFFE0559B), size: 22),
                  const Spacer(),
                  if (showCount && count > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: const Color(0xFF6C4BD8), borderRadius: BorderRadius.circular(8)),
                      child: Text('x$count', style: const TextStyle(color: Colors.white, fontSize: 11)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text('${c['title'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 2),
              Text(
                limit == 0 ? 'closed' : 'up to $limit people',
                style: const TextStyle(fontSize: 11, color: Colors.black54),
              ),
              const Spacer(),
              if (!showCount)
                Text('$price coins', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF6C4BD8))),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF2FA36B),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                  ),
                  onPressed: () => onTap(c),
                  child: Text(action, style: const TextStyle(fontSize: 13)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
        ),
      );
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.white, size: 40),
              const SizedBox(height: 10),
              Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
              const SizedBox(height: 12),
              FilledButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ),
        ),
      );
}
