import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../data/vip_api.dart';
import '../data/vip_models.dart';

const _bg = Color(0xFF0B0A08), _card = Color(0xFF1A1712), _gold = Color(0xFFD9B46A), _goldLight = Color(0xFFF7DD9C);

/// The server's own sentence (not enough coins, gifting closed...), never the raw network exception.
String vipReason(Object e) {
  if (e is DioException) {
    final body = e.response?.data;
    if (body is Map && '${body['message'] ?? ''}'.trim().isNotEmpty) return '${body['message']}';
  }
  return 'Something went wrong, try again';
}

String vipDate(DateTime? d) {
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

AppBar _bar(String title) => AppBar(
      backgroundColor: _bg, foregroundColor: _goldLight, elevation: 0,
      title: Text(title, style: const TextStyle(color: _goldLight, fontWeight: FontWeight.w700)),
    );

Widget _empty(String text) => Center(child: Text(text, style: const TextStyle(color: _gold)));

/// The coin icon of the bar: the VIPs this user holds, with the day each one ends.
class VipBagScreen extends StatefulWidget {
  const VipBagScreen({super.key, required this.api});
  final VipApi api;
  @override
  State<VipBagScreen> createState() => _VipBagScreenState();
}

class _VipBagScreenState extends State<VipBagScreen> {
  List<VipBagRow>? _rows; String? _error;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    try { final r = await widget.api.bag(); if (mounted) setState(() => _rows = r); }
    catch (e) { if (mounted) setState(() => _error = vipReason(e)); }
  }
  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      backgroundColor: _bg, appBar: _bar('VIP Bag'),
      body: _error != null ? _empty(_error!)
          : rows == null ? const Center(child: CircularProgressIndicator(color: _gold))
          : rows.isEmpty ? _empty('You hold no VIP yet')
          : ListView(padding: const EdgeInsets.all(16), children: [
              for (final r in rows)
                Container(
                  margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(14), border: Border.all(color: _gold.withOpacity(.4))),
                  child: Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.name, style: const TextStyle(color: _goldLight, fontSize: 18, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(r.expiresAt == null ? 'Never ends' : 'Ends ${vipDate(r.expiresAt)}', style: const TextStyle(color: _gold)),
                    ])),
                    if (r.worn) const Icon(Icons.check_circle, color: _goldLight),
                  ]),
                ),
            ]),
    );
  }
}

/// The gift icon of the bar: send a VIP to a friend by their ID, and the list of VIPs sent and received.
class VipGiftScreen extends StatefulWidget {
  const VipGiftScreen({super.key, required this.api, required this.levels});
  final VipApi api; final List<VipLevel> levels;
  @override
  State<VipGiftScreen> createState() => _VipGiftScreenState();
}

class _VipGiftScreenState extends State<VipGiftScreen> {
  final _id = TextEditingController();
  List<VipGiftRow>? _rows; String? _error; bool _busy = false; int? _level;

  List<VipLevel> get _giftable => [for (final l in widget.levels) if (l.canGift) l];

  @override
  void initState() { super.initState(); _level = _giftable.isEmpty ? null : _giftable.first.level; _load(); }
  @override
  void dispose() { _id.dispose(); super.dispose(); }

  Future<void> _load() async {
    try { final r = await widget.api.gifts(); if (mounted) setState(() { _rows = r; _error = null; }); }
    catch (e) { if (mounted) setState(() => _error = vipReason(e)); }
  }
  void _say(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _send() async {
    final uid = int.tryParse(_id.text.trim());
    if (uid == null || uid <= 0) return _say('Enter the ID of the person');
    if (_level == null) return _say('Pick a VIP to send');
    setState(() => _busy = true);
    try {
      final m = await widget.api.gift(_level!, uid);
      _say(m.isEmpty ? 'VIP sent as a gift' : m);
      _id.clear();
      await _load();
    } catch (e) { _say(vipReason(e)); }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final giftable = _giftable;
    return Scaffold(
      backgroundColor: _bg, appBar: _bar('VIP Gifts'),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(14), border: Border.all(color: _gold.withOpacity(.4))),
          child: giftable.isEmpty
              ? const Text('No VIP can be gifted right now', style: TextStyle(color: _gold))
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Send a VIP', style: TextStyle(color: _goldLight, fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final l in giftable)
                      ChoiceChip(
                        label: Text('${l.name} · ${l.price}'), selected: _level == l.level,
                        selectedColor: _goldLight, backgroundColor: _bg,
                        labelStyle: TextStyle(color: _level == l.level ? _bg : _gold),
                        onSelected: (_) => setState(() => _level = l.level),
                      ),
                  ]),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _id, keyboardType: TextInputType.number, style: const TextStyle(color: _goldLight),
                    decoration: InputDecoration(
                      hintText: 'ID of the person', hintStyle: TextStyle(color: _gold.withOpacity(.6)),
                      enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: _gold.withOpacity(.5))),
                      focusedBorder: const OutlineInputBorder(borderSide: BorderSide(color: _goldLight)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(width: double.infinity, child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: _goldLight, foregroundColor: _bg),
                    onPressed: _busy ? null : _send,
                    child: _busy ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Send'),
                  )),
                ]),
        ),
        const SizedBox(height: 20),
        const Text('History', style: TextStyle(color: _goldLight, fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        if (_error != null) _empty(_error!)
        else if (rows == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: _gold)))
        else if (rows.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No gifts yet', style: TextStyle(color: _gold))))
        else for (final r in rows)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(r.sent ? Icons.call_made : Icons.call_received, color: _gold),
            title: Text('VIP ${r.level} · ${r.days} days', style: const TextStyle(color: _goldLight)),
            subtitle: Text('${r.sent ? 'To' : 'From'} ${r.userName.isEmpty ? '#${r.userId}' : r.userName} · ${vipDate(r.at)}', style: TextStyle(color: _gold.withOpacity(.8))),
          ),
      ]),
    );
  }
}

/// The gear icon of the bar: the switches of the VIP worn, and what the panel's settings allow.
class VipSettingsScreen extends StatefulWidget {
  const VipSettingsScreen({super.key, required this.api, required this.levels, required this.reload});
  final VipApi api; final List<VipLevel> levels; final VoidCallback reload;
  @override
  State<VipSettingsScreen> createState() => _VipSettingsScreenState();
}

class _VipSettingsScreenState extends State<VipSettingsScreen> {
  VipSettings? _settings; String? _error;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    try { final r = await widget.api.settings(); if (mounted) setState(() => _settings = r); }
    catch (e) { if (mounted) setState(() => _error = vipReason(e)); }
  }
  void _say(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _wear(VipLevel l) async {
    try { await widget.api.wear(l.level); widget.reload(); if (mounted) Navigator.of(context).pop(); }
    catch (e) { _say(vipReason(e)); }
  }
  Future<void> _toggle(VipLevel l, VipPrivilege p, bool on) async {
    final before = p.on;
    setState(() => p.on = on);
    try { await widget.api.toggle(l.level, p.kind, on); }
    catch (e) { if (mounted) setState(() => p.on = before); _say(vipReason(e)); }
  }

  @override
  Widget build(BuildContext context) {
    final levels = widget.levels;
    final s = _settings;
    // the level whose privileges this person can actually move: the one worn, else the highest one they own
    final held = levels.where((l) => l.owned).toList();
    VipLevel? mine;
    for (final l in levels) {
      if (l.worn && l.owned) { mine = l; break; }
    }
    if (mine == null && held.isNotEmpty) {
      mine = held.reduce((a, b) => a.level >= b.level ? a : b);
    }
    final mineLevel = mine;
    final int mineNumber = mine?.level ?? 0;
    final String mineName = mine?.name ?? '';
    final bool mineWorn = mine?.worn ?? false;
    // the label and the panel's switch mode come from the highest level that sets the kind; the level a person needs is the lowest
    // one that grants it; the switch's own state comes only from the level they hold
    final defByKind = <int, VipPrivilege>{};
    final minLevelByKind = <int, int>{};
    final mineByKind = <int, VipPrivilege>{};
    final order = <int>[];
    for (final l in levels) {
      for (final p in l.privileges) {
        if (!order.contains(p.kind)) order.add(p.kind);
        defByKind[p.kind] = p;
        final low = minLevelByKind[p.kind];
        if (low == null || l.level < low) minLevelByKind[p.kind] = l.level;
        if (mineLevel != null && mineLevel.level == l.level) mineByKind[p.kind] = p;
      }
    }
    return Scaffold(
      backgroundColor: _bg, appBar: _bar('VIP Privileges'),
      body: _error != null ? _empty(_error!)
          : ListView(padding: const EdgeInsets.all(16), children: [
              // ONE row per privilege, not one block per level: the same kind set on several levels is shown once. The level the user
              // holds decides whether the switch can move, so a privilege a VIP 7 row grants stays locked for someone who only bought
              // VIP 1, exactly as the panel sets it.
              if (mineLevel == null)
                const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('No VIP yet: buy a level to switch its privileges', style: TextStyle(color: Colors.white38)))
              else ...[
                Row(children: [
                  Expanded(child: Text('VIP ${mineNumber} · ${mineName}', style: const TextStyle(color: _goldLight, fontSize: 17, fontWeight: FontWeight.w700))),
                  if (mineWorn) const Text('Worn', style: TextStyle(color: _gold)),
                ]),
                const SizedBox(height: 4),
              ],
              if (order.isEmpty)
                const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('No privilege set for this level', style: TextStyle(color: Colors.white38)))
              else
                for (final kind in order)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero, activeColor: _goldLight,
                    title: Text(defByKind[kind]!.name, style: const TextStyle(color: _goldLight)),
                    subtitle: mineByKind[kind] == null
                        ? Text('Needs VIP ${minLevelByKind[kind]}', style: const TextStyle(color: Colors.white38, fontSize: 12))
                        : (mineByKind[kind]!.userSwitch ? null : const Text('Fixed by the panel', style: TextStyle(color: Colors.white38, fontSize: 12))),
                    value: mineByKind[kind]?.on ?? false,
                    onChanged: (mineLevel != null && mineByKind[kind] != null && mineByKind[kind]!.userSwitch)
                        ? (v) => _toggle(mineLevel!, mineByKind[kind]!, v)
                        : null,
                  ),
              const Divider(color: Color(0x33D9B46A)),
              const SizedBox(height: 8),
              const Text('About gifting', style: TextStyle(color: _goldLight, fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (s == null) const Center(child: CircularProgressIndicator(color: _gold)) else ...[
                _line(s.giftEnabled ? Icons.check_circle : Icons.cancel, s.giftEnabled ? 'Gifting is open' : 'Gifting is closed'),
                if (s.giftEnabled) _line(Icons.people, s.giftFriendsOnly ? 'You can only gift friends' : 'You can gift anyone'),
                _line(Icons.timer, 'A VIP lasts ${s.defaultDays} days by default'),
              ],
            ]),
    );
  }

  Widget _line(IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [Icon(icon, color: _gold, size: 20), const SizedBox(width: 10), Expanded(child: Text(text, style: const TextStyle(color: _goldLight)))]),
      );
}
