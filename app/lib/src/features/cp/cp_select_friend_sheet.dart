import 'dart:async';

import 'package:flutter/material.dart';
import 'package:general/src/features/cp/cp_remote.dart';

/// Picks the friend a CP card is sent to. Friends that already have a relation or a pending request
/// with this user come back from the server with `busy: true` and cannot be picked.
class CpSelectFriendSheet extends StatefulWidget {
  const CpSelectFriendSheet({super.key, required this.remote});

  final CpRemote remote;

  @override
  State<CpSelectFriendSheet> createState() => _CpSelectFriendSheetState();
}

class _CpSelectFriendSheetState extends State<CpSelectFriendSheet> {
  final TextEditingController _search = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _friends = const <Map<String, dynamic>>[];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load(String q) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.remote.friends(q);
      setState(() {
        _friends = list;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _load(value.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height * 0.8;
    return Container(
      height: height,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(width: 42, height: 4, decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(2))),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
            child: Row(
              children: [
                const Icon(Icons.arrow_back, size: 20),
                const SizedBox(width: 10),
                const Text('Send a CP request', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const Spacer(),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close, size: 20)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: TextField(
              controller: _search,
              onChanged: _onSearch,
              decoration: InputDecoration(
                hintText: 'Search a name or an ID',
                prefixIcon: const Icon(Icons.search, size: 20),
                isDense: true,
                filled: true,
                fillColor: const Color(0xFFF3F1FA),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: 8),
                            FilledButton(onPressed: () => _load(_search.text.trim()), child: const Text('Retry')),
                          ],
                        ),
                      )
                    : _friends.isEmpty
                        ? const Center(child: Text('No friends found', style: TextStyle(color: Colors.black54)))
                        : ListView.separated(
                            itemCount: _friends.length,
                            separatorBuilder: (_, __) => const Divider(height: 1, indent: 68),
                            itemBuilder: (context, i) {
                              final f = _friends[i];
                              final busy = f['busy'] == true;
                              return Opacity(
                                opacity: busy ? 0.45 : 1,
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: const Color(0xFFEDE7FF),
                                    child: Text(
                                      '${f['name'] ?? '?'}'.characters.first.toUpperCase(),
                                      style: const TextStyle(color: Color(0xFF6C4BD8), fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                  title: Text('${f['name'] ?? ''}'),
                                  subtitle: Text('ID: ${f['uid'] ?? f['id'] ?? ''}'),
                                  trailing: FilledButton(
                                    onPressed: busy ? null : () => Navigator.pop(context, f),
                                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2FA36B)),
                                    child: const Text('Send'),
                                  ),
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
