import 'dart:io';

import 'package:flutter/material.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/features/family/data/family_remote.dart';
import 'package:general/src/features/family/family_strings.dart';
import 'package:general/src/features/family/presentation/family_level_icon.dart';

class FamilyDetailPage extends StatefulWidget {
  const FamilyDetailPage({super.key, required this.familyId});

  final int familyId;

  @override
  State<FamilyDetailPage> createState() => _FamilyDetailPageState();
}

class _FamilyDetailPageState extends State<FamilyDetailPage> {
  FamilyRemote get _remote => di<FamilyRemote>();

  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _family;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _toast(String message, {bool error = false}) {
    if (!mounted) return;
    if (error) {
      AppToast.error(context, message);
    } else {
      AppToast.success(context, message);
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final reply = await _remote.show(widget.familyId);
    if (!mounted) return;
    if (!reply.ok || reply.data?['family'] is! Map) {
      setState(() {
        _loading = false;
        _error = reply.message.isEmpty ? FamilyStrings.of('failed') : reply.message;
      });
      return;
    }
    setState(() {
      _loading = false;
      _family = Map<String, dynamic>.from(reply.data!['family'] as Map);
    });
  }

  Future<bool> _act(Future<FamilyReply> Function() call, String successKey) async {
    final reply = await call();
    if (!mounted) return false;
    if (!reply.ok) {
      _toast(reply.message.isEmpty ? FamilyStrings.of('failed') : reply.message, error: true);
      return false;
    }
    _toast(FamilyStrings.of(successKey));
    await _load();
    return true;
  }

  Future<void> _openEdit() async {
    final family = _family;
    if (family == null) return;
    final nameCtrl = TextEditingController(text: family['name']?.toString() ?? '');
    final introCtrl = TextEditingController(text: family['intro']?.toString() ?? '');
    final noticeCtrl = TextEditingController(text: family['notice']?.toString() ?? '');
    XFile? pickedImage;
    var removeImage = false;
    var saving = false;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final currentUrl = removeImage ? '' : (family['image_url']?.toString() ?? '');
          ImageProvider? avatarImage;
          if (pickedImage != null) {
            avatarImage = FileImage(File(pickedImage!.path));
          } else if (currentUrl.isNotEmpty) {
            avatarImage = NetworkImage(currentUrl);
          }
          return Padding(
            padding: EdgeInsets.only(left: 16, right: 16, top: 16, bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 16),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(FamilyStrings.of('edit'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  Center(
                    child: Stack(
                      children: [
                        CircleAvatar(
                          radius: 44,
                          backgroundColor: ColorManager.primary.withValues(alpha: 0.15),
                          backgroundImage: avatarImage,
                          child: avatarImage == null ? Icon(Icons.groups, size: 38, color: ColorManager.primary) : null,
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: InkWell(
                            onTap: () async {
                              final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
                              if (x != null && sheetContext.mounted) {
                                setSheetState(() {
                                  pickedImage = x;
                                  removeImage = false;
                                });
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
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton(
                        onPressed: () async {
                          final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
                          if (x != null && sheetContext.mounted) {
                            setSheetState(() {
                              pickedImage = x;
                              removeImage = false;
                            });
                          }
                        },
                        child: Text(FamilyStrings.of('change_photo')),
                      ),
                      if (avatarImage != null)
                        TextButton(
                          onPressed: () => setSheetState(() {
                            pickedImage = null;
                            removeImage = true;
                          }),
                          child: Text(FamilyStrings.of('remove_photo')),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  TextField(controller: nameCtrl, maxLength: 100, decoration: InputDecoration(labelText: FamilyStrings.of('name'))),
                  TextField(controller: introCtrl, maxLength: 500, maxLines: 2, decoration: InputDecoration(labelText: FamilyStrings.of('intro'))),
                  TextField(controller: noticeCtrl, maxLength: 500, maxLines: 2, decoration: InputDecoration(labelText: FamilyStrings.of('notice'))),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: OutlinedButton(onPressed: saving ? null : () => Navigator.pop(sheetContext, false), child: Text(FamilyStrings.of('cancel')))),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: saving
                              ? null
                              : () async {
                                  final name = nameCtrl.text.trim();
                                  if (name.isEmpty) return;
                                  setSheetState(() => saving = true);
                                  final reply = await _remote.update(
                                    widget.familyId,
                                    name: name,
                                    intro: introCtrl.text.trim(),
                                    notice: noticeCtrl.text.trim(),
                                    imagePath: pickedImage?.path,
                                    removeImage: removeImage,
                                  );
                                  if (!sheetContext.mounted) return;
                                  if (!reply.ok) {
                                    setSheetState(() => saving = false);
                                    _toast(reply.message.isEmpty ? FamilyStrings.of('failed') : reply.message, error: true);
                                    return;
                                  }
                                  Navigator.pop(sheetContext, true);
                                },
                          child: Text(saving ? '...' : FamilyStrings.of('save')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (saved == true && mounted) {
      _toast(FamilyStrings.of('updated'));
      await _load();
    }
  }

  Future<void> _openAddMember() async {
    final uidCtrl = TextEditingController();
    var busy = false;
    final added = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(FamilyStrings.of('add_member')),
          content: TextField(
            controller: uidCtrl,
            autofocus: true,
            decoration: InputDecoration(labelText: FamilyStrings.of('member_uid')),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(dialogContext, false),
              child: Text(FamilyStrings.of('cancel')),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      final uid = uidCtrl.text.trim();
                      if (uid.isEmpty) return;
                      setDialogState(() => busy = true);
                      final reply = await _remote.addMember(widget.familyId, uid);
                      if (!dialogContext.mounted) return;
                      if (!reply.ok) {
                        setDialogState(() => busy = false);
                        _toast(reply.message.isEmpty ? FamilyStrings.of('failed') : reply.message, error: true);
                        return;
                      }
                      Navigator.pop(dialogContext, true);
                    },
              child: Text(busy ? '...' : FamilyStrings.of('add_member')),
            ),
          ],
        ),
      ),
    );
    if (added == true && mounted) {
      _toast(FamilyStrings.of('member_added'));
      await _load();
    }
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Text(FamilyStrings.of('confirm_delete')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(FamilyStrings.of('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(FamilyStrings.of('delete'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final reply = await _remote.delete(widget.familyId);
    if (!mounted) return;
    if (!reply.ok) {
      _toast(reply.message.isEmpty ? FamilyStrings.of('failed') : reply.message, error: true);
      return;
    }
    _toast(FamilyStrings.of('deleted'));
    Navigator.pop(context, true);
  }

  Future<void> _report() async {
    String reason = 'abuse';
    final detailsCtrl = TextEditingController();
    final sent = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(FamilyStrings.of('report')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: reason,
                  decoration: InputDecoration(labelText: FamilyStrings.of('reason')),
                  items: const ['abuse', 'inappropriate_content', 'fraud', 'spam', 'other']
                      .map((r) => DropdownMenuItem(value: r, child: Text(FamilyStrings.of('reason_$r'))))
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setDialogState(() => reason = value);
                  },
                ),
                const SizedBox(height: 8),
                TextField(controller: detailsCtrl, maxLength: 500, maxLines: 3, decoration: InputDecoration(labelText: FamilyStrings.of('details'))),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(FamilyStrings.of('cancel'))),
            FilledButton(
              onPressed: () async {
                final reply = await _remote.report(widget.familyId, reason, detailsCtrl.text.trim());
                if (!dialogContext.mounted) return;
                if (!reply.ok) {
                  _toast(reply.message.isEmpty ? FamilyStrings.of('failed') : reply.message, error: true);
                  return;
                }
                Navigator.pop(dialogContext, true);
              },
              child: Text(FamilyStrings.of('report')),
            ),
          ],
        ),
      ),
    );
    if (sent == true && mounted) _toast(FamilyStrings.of('reported'));
  }

  Widget _levelLine(Map<String, dynamic> family) {
    final level = family['level'] is Map ? Map<String, dynamic>.from(family['level'] as Map) : const <String, dynamic>{};
    final exp = family['experience'];
    return Text(
      '${FamilyStrings.of('level')}: ${level['name'] ?? '-'}'
      '${exp != null ? ' · ${FamilyStrings.of('experience')}: ${FamilyStrings.number((exp as num).toInt())}' : ''}',
      style: TextStyle(fontSize: 13, color: ColorManager.secondaryText),
    );
  }

  Widget _membersSection(Map<String, dynamic> family) {
    final members = family['members'] is List
        ? (family['members'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : const <Map<String, dynamic>>[];
    final myRole = family['my_role']?.toString();
    final isOwner = myRole == 'owner';
    final isAdmin = myRole == 'admin';
    final myId = MyDataModel.getInstance().id;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('${FamilyStrings.of('members')} (${members.length})',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            if (isOwner || isAdmin)
              TextButton.icon(
                onPressed: _openAddMember,
                icon: const Icon(Icons.person_add_alt_1, size: 18),
                label: Text(FamilyStrings.of('add_member')),
              ),
          ],
        ),
        const SizedBox(height: 8),
        for (final m in members)
          Builder(
            builder: (_) {
              final role = m['role']?.toString() ?? 'member';
              final targetId = (m['id'] as num?)?.toInt() ?? 0;
              final canManage = (isOwner || isAdmin) && role != 'owner' && targetId != myId;
              final items = <PopupMenuEntry<String>>[];
              if (canManage) {
                if (isOwner && role != 'admin') {
                  items.add(PopupMenuItem(value: 'promote', child: Text(FamilyStrings.of('promote'))));
                }
                if (isOwner && role == 'admin') {
                  items.add(PopupMenuItem(value: 'demote', child: Text(FamilyStrings.of('demote'))));
                }
                if (isOwner || role == 'member') {
                  items.add(PopupMenuItem(value: 'remove', child: Text(FamilyStrings.of('remove'))));
                }
              }
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundImage: (m['image_url']?.toString() ?? '').isNotEmpty ? NetworkImage(m['image_url'].toString()) : null,
                    child: (m['image_url']?.toString() ?? '').isEmpty ? const Icon(Icons.person) : null,
                  ),
                  title: Text(m['name']?.toString() ?? ''),
                  subtitle: Text('${FamilyStrings.of(role)} · UID ${m['uid'] ?? ''}'),
                  trailing: items.isEmpty
                      ? null
                      : PopupMenuButton<String>(
                          onSelected: (value) async {
                            if (value == 'remove') {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (dialogContext) => AlertDialog(
                                  content: Text(FamilyStrings.of('confirm_remove')),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(dialogContext, false),
                                      child: Text(FamilyStrings.of('cancel')),
                                    ),
                                    FilledButton(
                                      onPressed: () => Navigator.pop(dialogContext, true),
                                      child: Text(FamilyStrings.of('remove')),
                                    ),
                                  ],
                                ),
                              );
                              if (ok == true) {
                                await _act(() => _remote.removeMember(widget.familyId, targetId), 'member_removed');
                              }
                            } else if (value == 'promote' || value == 'demote') {
                              await _act(
                                () => _remote.setRole(widget.familyId, targetId, value == 'promote' ? 'admin' : 'member'),
                                'updated',
                              );
                            }
                          },
                          itemBuilder: (_) => items,
                        ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _requestsSection(Map<String, dynamic> family) {
    final requests = family['requests'] is List
        ? (family['requests'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : const <Map<String, dynamic>>[];
    if (requests.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text('${FamilyStrings.of('requests')} (${requests.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        for (final r in requests)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(r['name']?.toString() ?? ''),
              subtitle: Text('UID ${r['uid'] ?? ''}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: FamilyStrings.of('accept'),
                    icon: const Icon(Icons.check_circle, color: Colors.green),
                    onPressed: () => _act(() => _remote.accept((r['request_id'] as num).toInt()), 'joined'),
                  ),
                  IconButton(
                    tooltip: FamilyStrings.of('reject'),
                    icon: const Icon(Icons.cancel, color: Colors.red),
                    onPressed: () => _act(() => _remote.reject((r['request_id'] as num).toInt()), 'updated'),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final family = _family;
    return Scaffold(
      appBar: AppBar(
        title: Text(family?['name']?.toString() ?? FamilyStrings.of('title')),
        actions: [
          if (family != null && family['my_role'] == 'owner')
            IconButton(onPressed: _openEdit, icon: const Icon(Icons.edit_outlined)),
          IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null || family == null
              ? Center(child: Text(_error ?? FamilyStrings.of('failed')))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 32,
                            backgroundColor: ColorManager.primary.withValues(alpha: 0.15),
                            backgroundImage: (family['image_url']?.toString() ?? '').isNotEmpty ? NetworkImage(family['image_url'].toString()) : null,
                            child: (family['image_url']?.toString() ?? '').isEmpty ? Icon(Icons.groups, size: 30, color: ColorManager.primary) : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(family['name']?.toString() ?? '', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                                    ),
                                    FamilyLevelIcon(
                                      level: family['level'] is Map ? Map<String, dynamic>.from(family['level'] as Map) : const <String, dynamic>{},
                                      size: 26,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                _levelLine(family),
                                Text(
                                  FamilyStrings.of('members_count', {'count': '${family['member_count'] ?? 0}'}),
                                  style: TextStyle(fontSize: 12, color: ColorManager.secondaryText),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if ((family['intro']?.toString() ?? '').isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(family['intro'].toString()),
                      ],
                      if ((family['notice']?.toString() ?? '').isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(10)),
                          child: Text(family['notice'].toString()),
                        ),
                      ],
                      const SizedBox(height: 16),
                      if (!(family['is_member'] == true)) ...[
                        if (family['join_status'] == 'pending')
                          OutlinedButton(onPressed: null, child: Text(FamilyStrings.of('pending')))
                        else
                          FilledButton(onPressed: () => _act(() => _remote.join(widget.familyId), 'joined'), child: Text(FamilyStrings.of('join'))),
                        const SizedBox(height: 8),
                        OutlinedButton(onPressed: _report, child: Text(FamilyStrings.of('report'))),
                      ] else ...[
                        if (family['my_role'] != 'owner')
                          OutlinedButton(onPressed: () async {
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder: (dialogContext) => AlertDialog(
                                content: Text(FamilyStrings.of('confirm_leave')),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(dialogContext, false),
                                    child: Text(FamilyStrings.of('cancel')),
                                  ),
                                  FilledButton(
                                    onPressed: () => Navigator.pop(dialogContext, true),
                                    child: Text(FamilyStrings.of('leave')),
                                  ),
                                ],
                              ),
                            );
                            if (confirm != true) return;
                            final ok = await _act(() => _remote.leave(widget.familyId), 'left');
                            if (ok && mounted) Navigator.pop(context, true);
                          }, child: Text(FamilyStrings.of('leave'))),
                        if (family['my_role'] == 'owner') ...[
                          FilledButton(onPressed: _openEdit, child: Text(FamilyStrings.of('edit'))),
                          const SizedBox(height: 8),
                          OutlinedButton(
                            onPressed: _confirmDelete,
                            style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                            child: Text(FamilyStrings.of('delete')),
                          ),
                        ],
                      ],
                      const SizedBox(height: 18),
                      _requestsSection(family),
                      const SizedBox(height: 12),
                      _membersSection(family),
                    ],
                  ),
                ),
    );
  }
}
