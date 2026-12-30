import 'dart:io';

import 'package:flutter/material.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/features/family/data/family_remote.dart';
import 'package:general/src/features/family/family_strings.dart';
import 'package:general/src/features/family/presentation/family_level_icon.dart';
import 'package:general/src/features/family/presentation/family_detail_page.dart';

class FamilyHomePage extends StatefulWidget {
  const FamilyHomePage({super.key});

  @override
  State<FamilyHomePage> createState() => _FamilyHomePageState();
}

class _FamilyHomePageState extends State<FamilyHomePage> with SingleTickerProviderStateMixin {
  FamilyRemote get _remote => di<FamilyRemote>();

  late final TabController _tabs;
  bool _loading = true;
  String? _error;
  String _period = 'week';
  String _query = '';
  Map<String, dynamic> _config = const {};
  List<Map<String, dynamic>> _families = const [];
  List<Map<String, dynamic>> _ranking = const [];
  Map<String, dynamic>? _myFamily;
  final TextEditingController _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    _tabs.addListener(() {
      if (!_tabs.indexIsChanging && mounted) setState(() {});
    });
    _reload();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  void _toast(String message, {bool error = false}) {
    if (!mounted) return;
    if (error) {
      AppToast.error(context, message);
    } else {
      AppToast.success(context, message);
    }
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final configReply = await _remote.config();
    if (!mounted) return;
    if (!configReply.ok || configReply.data == null) {
      setState(() {
        _loading = false;
        _error = configReply.message.isEmpty ? FamilyStrings.of('failed') : configReply.message;
      });
      return;
    }
    _config = configReply.data!;
    final myId = (_config['my_family_id'] as num?)?.toInt();
    final listReply = await _remote.list(q: _query);
    final rankReply = await _remote.ranking(_period);
    FamilyReply? myReply;
    if (myId != null && myId > 0) {
      myReply = await _remote.show(myId);
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _families = listReply.ok && listReply.data?['families'] is List
          ? (listReply.data!['families'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : const [];
      _ranking = rankReply.ok && rankReply.data?['families'] is List
          ? (rankReply.data!['families'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : const [];
      _myFamily = myReply != null && myReply.ok && myReply.data?['family'] is Map
          ? Map<String, dynamic>.from(myReply.data!['family'] as Map)
          : null;
    });
  }

  Future<void> _loadList() async {
    final reply = await _remote.list(q: _query);
    if (!mounted) return;
    if (!reply.ok) {
      _toast(reply.message.isEmpty ? FamilyStrings.of('failed') : reply.message, error: true);
      return;
    }
    setState(() {
      _families = reply.data?['families'] is List
          ? (reply.data!['families'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : const [];
    });
  }

  Future<void> _loadRanking(String period) async {
    setState(() => _period = period);
    final reply = await _remote.ranking(period);
    if (!mounted) return;
    if (!reply.ok) {
      _toast(reply.message.isEmpty ? FamilyStrings.of('failed') : reply.message, error: true);
      return;
    }
    setState(() {
      _ranking = reply.data?['families'] is List
          ? (reply.data!['families'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : const [];
    });
  }

  Future<void> _openDetail(int id) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => FamilyDetailPage(familyId: id)));
    if (mounted) _reload();
  }

  Future<void> _openCreate() async {
    final price = (_config['family_price'] as num?)?.toInt() ?? 0;
    if (price <= 0) {
      _toast(FamilyStrings.of('not_available'), error: true);
      return;
    }
    final nameCtrl = TextEditingController();
    final introCtrl = TextEditingController();
    final noticeCtrl = TextEditingController();
    XFile? pickedImage;
    var saving = false;
    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 16,
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(FamilyStrings.of('create'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(FamilyStrings.of('price', {'price': FamilyStrings.number(price)}),
                    style: TextStyle(fontSize: 13, color: ColorManager.secondaryText)),
                const SizedBox(height: 12),
                Center(
                  child: Stack(
                    children: [
                      CircleAvatar(
                        radius: 40,
                        backgroundColor: ColorManager.primary.withValues(alpha: 0.15),
                        backgroundImage: pickedImage != null ? FileImage(File(pickedImage!.path)) : null,
                        child: pickedImage == null ? Icon(Icons.groups, size: 34, color: ColorManager.primary) : null,
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: InkWell(
                          onTap: () async {
                            final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
                            if (x != null && sheetContext.mounted) {
                              setSheetState(() => pickedImage = x);
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(color: ColorManager.primary, shape: BoxShape.circle),
                            child: const Icon(Icons.camera_alt, size: 16, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
                    if (x != null && sheetContext.mounted) {
                      setSheetState(() => pickedImage = x);
                    }
                  },
                  child: Text(FamilyStrings.of('change_photo')),
                ),
                TextField(controller: nameCtrl, maxLength: 100, decoration: InputDecoration(labelText: FamilyStrings.of('name'))),
                TextField(controller: introCtrl, maxLength: 500, maxLines: 2, decoration: InputDecoration(labelText: FamilyStrings.of('intro'))),
                TextField(controller: noticeCtrl, maxLength: 500, maxLines: 2, decoration: InputDecoration(labelText: FamilyStrings.of('notice'))),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: saving ? null : () => Navigator.pop(sheetContext, false),
                        child: Text(FamilyStrings.of('cancel')),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: saving
                            ? null
                            : () async {
                                final name = nameCtrl.text.trim();
                                if (name.isEmpty) {
                                  _toast(FamilyStrings.of('failed'), error: true);
                                  return;
                                }
                                setSheetState(() => saving = true);
                                final reply = await _remote.create(
                                  name: name,
                                  intro: introCtrl.text.trim(),
                                  notice: noticeCtrl.text.trim(),
                                  imagePath: pickedImage?.path,
                                );
                                if (!sheetContext.mounted) return;
                                if (!reply.ok) {
                                  setSheetState(() => saving = false);
                                  _toast(reply.message.isEmpty ? FamilyStrings.of('failed') : reply.message, error: true);
                                  return;
                                }
                                Navigator.pop(sheetContext, true);
                              },
                        child: Text(saving ? '...' : FamilyStrings.of('create')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (submitted == true && mounted) {
      _toast(FamilyStrings.of('created'));
      await _reload();
      final myId = (_config['my_family_id'] as num?)?.toInt();
      if (myId != null && myId > 0 && mounted) _openDetail(myId);
    }
  }

  Widget _familyCard(Map<String, dynamic> family, {bool ranking = false}) {
    final id = (family['id'] as num?)?.toInt() ?? 0;
    final name = family['name']?.toString() ?? '';
    final image = family['image_url']?.toString() ?? '';
    final level = family['level'] is Map ? Map<String, dynamic>.from(family['level'] as Map) : const <String, dynamic>{};
    final members = (family['member_count'] as num?)?.toInt() ?? 0;
    final score = (family['score'] as num?)?.toInt() ?? (family['experience'] as num?)?.toInt() ?? 0;
    final rank = (family['rank'] as num?)?.toInt();

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        onTap: id > 0 ? () => _openDetail(id) : null,
        leading: SizedBox(
          width: 52,
          height: 52,
          child: Stack(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: ColorManager.primary.withValues(alpha: 0.15),
                backgroundImage: image.isNotEmpty ? NetworkImage(image) : null,
                child: image.isEmpty ? Icon(Icons.groups, color: ColorManager.primary) : null,
              ),
              if (ranking && rank != null)
                Positioned(
                  left: 0,
                  top: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: ColorManager.primary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('#$rank', style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.w700)),
                  ),
                ),
            ],
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            FamilyLevelIcon(level: level, size: 22),
          ],
        ),
        subtitle: Text(
          '${level['name'] ?? FamilyStrings.of('level')} · ${FamilyStrings.of('members_count', {'count': '$members'})}'
          '${ranking ? ' · ${FamilyStrings.number(score)}' : ''}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }

  Widget _rankingTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Row(
            children: [
              for (final period in const ['day', 'week', 'month'])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: ChoiceChip(
                      label: Text(FamilyStrings.of(period)),
                      selected: _period == period,
                      onSelected: (_) => _loadRanking(period),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: _ranking.isEmpty
              ? Center(child: Text(FamilyStrings.of('empty')))
              : ListView(padding: const EdgeInsets.all(12), children: [for (final f in _ranking) _familyCard(f, ranking: true)]),
        ),
      ],
    );
  }

  Widget _familiesTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: FamilyStrings.of('search'),
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onSubmitted: (value) {
              _query = value.trim();
              _loadList();
            },
          ),
        ),
        Expanded(
          child: _families.isEmpty
              ? Center(child: Text(FamilyStrings.of('empty')))
              : ListView(padding: const EdgeInsets.all(12), children: [for (final f in _families) _familyCard(f)]),
        ),
      ],
    );
  }

  Widget _myFamilyTab() {
    final my = _myFamily;
    if (my == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.groups_outlined, size: 56, color: ColorManager.secondaryText),
              const SizedBox(height: 12),
              Text(FamilyStrings.of('not_in_family'), textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _openCreate,
                icon: const Icon(Icons.add),
                label: Text(FamilyStrings.of('create')),
              ),
            ],
          ),
        ),
      );
    }
    final id = (my['id'] as num?)?.toInt() ?? 0;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _familyCard(my),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: id > 0 ? () => _openDetail(id) : null,
          child: Text(FamilyStrings.of('title')),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(FamilyStrings.of('title')),
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: FamilyStrings.of('ranking')),
            Tab(text: FamilyStrings.of('families')),
            Tab(text: FamilyStrings.of('my_family')),
          ],
        ),
        actions: [
          IconButton(onPressed: _loading ? null : _reload, icon: const Icon(Icons.refresh)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreate,
        icon: const Icon(Icons.add),
        label: Text(FamilyStrings.of('create')),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(onPressed: _reload, child: Text(FamilyStrings.of('title'))),
                      ],
                    ),
                  ),
                )
              : TabBarView(
                  controller: _tabs,
                  children: [_rankingTab(), _familiesTab(), _myFamilyTab()],
                ),
    );
  }
}
