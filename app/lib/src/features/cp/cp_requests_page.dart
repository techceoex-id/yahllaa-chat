import 'package:flutter/material.dart';

import 'package:general/src/core/index.dart';
import 'package:general/src/features/cp/cp_remote.dart';

/// The CP requests: the ones this user received (accept / decline) and the ones still waiting for the other side (cancel).
class CpRequestsPage extends StatefulWidget {
  const CpRequestsPage({super.key});

  @override
  State<CpRequestsPage> createState() => _CpRequestsPageState();
}

class _CpRequestsPageState extends State<CpRequestsPage> {
  final CpRemote _remote = di<CpRemote>();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _received = const <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _sent = const <Map<String, dynamic>>[];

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
      final d = await _remote.requests();
      List<Map<String, dynamic>> list(String key) {
        final v = d[key];
        return v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];
      }

      setState(() {
        _received = list('received');
        _sent = list('sent');
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _respond(int id, bool accept) async {
    try {
      await _remote.respond(id, accept);
      _toast(accept ? 'Relation created' : 'Request declined');
      await _load();
    } catch (e) {
      _toast('$e');
    }
  }

  Future<void> _cancel(int id) async {
    try {
      await _remote.cancel(id);
      _toast('Request cancelled');
      await _load();
    } catch (e) {
      _toast('$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F5FC),
      appBar: AppBar(title: const Text('CP requests')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 8),
                      FilledButton(onPressed: _load, child: const Text('Retry')),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const _SectionTitle('Received'),
                    if (_received.isEmpty) const _Hint('No incoming requests'),
                    ..._received.map((r) {
                      final id = (r['id'] as num).toInt();
                      return _RequestTile(
                        request: r,
                        actions: [
                          FilledButton(onPressed: () => _respond(id, true), child: const Text('Accept')),
                          const SizedBox(width: 8),
                          OutlinedButton(onPressed: () => _respond(id, false), child: const Text('Decline')),
                        ],
                      );
                    }),
                    const SizedBox(height: 20),
                    const _SectionTitle('Sent'),
                    if (_sent.isEmpty) const _Hint('No pending requests'),
                    ..._sent.map((r) {
                      final id = (r['id'] as num).toInt();
                      return _RequestTile(
                        request: r,
                        actions: [
                          OutlinedButton(onPressed: () => _cancel(id), child: const Text('Cancel')),
                        ],
                      );
                    }),
                  ],
                ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text, style: const TextStyle(color: Colors.black54, fontSize: 13)),
      );
}

class _RequestTile extends StatelessWidget {
  const _RequestTile({required this.request, required this.actions});

  final Map<String, dynamic> request;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final other = (request['other'] is Map) ? Map<String, dynamic>.from(request['other'] as Map) : <String, dynamic>{};
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: const Color(0xFFEDE7FF),
                child: Text(
                  '${other['name'] ?? '?'}'.characters.first.toUpperCase(),
                  style: const TextStyle(color: Color(0xFF6C4BD8), fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${other['name'] ?? 'User'}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text('${request['title'] ?? request['type'] ?? ''}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: actions),
        ],
      ),
    );
  }
}
