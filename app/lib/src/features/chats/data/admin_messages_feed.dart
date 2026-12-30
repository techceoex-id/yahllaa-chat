import 'package:flutter/foundation.dart';
import 'package:general/src/core/index.dart';
import 'package:general/src/core/network/dio_factory.dart';

const String adminMessagesPlace = 'admin_messages';

@immutable
class AdminMessage {
  const AdminMessage({
    required this.id,
    this.title = '',
    this.content = '',
    this.img = '',
    this.url = '',
    this.buttonLabel = '',
    this.createdAt = '',
    this.isRead = true,
  });

  factory AdminMessage.fromMap(Map<String, Object?> m) => AdminMessage(
        id: m['id'] is int ? m['id'] as int : int.tryParse('${m['id']}') ?? 0,
        title: '${m['title'] ?? ''}',
        content: '${m['content'] ?? ''}',
        img: '${m['img'] ?? ''}',
        url: '${m['url'] ?? ''}',
        buttonLabel: '${m['button_label'] ?? ''}',
        createdAt: '${m['created_at'] ?? ''}',
        isRead: m['is_read'] == true || m['is_read'] == 1,
      );

  final int id;
  final String title;
  final String content;
  final String img;
  final String url;
  final String buttonLabel;
  final String createdAt;
  final bool isRead;

  AdminMessage get asRead => AdminMessage(
      id: id,
      title: title,
      content: content,
      img: img,
      url: url,
      buttonLabel: buttonLabel,
      createdAt: createdAt,
      isRead: true);

  @override
  bool operator ==(Object other) =>
      other is AdminMessage &&
      other.id == id &&
      other.title == title &&
      other.content == content &&
      other.img == img &&
      other.url == url &&
      other.buttonLabel == buttonLabel &&
      other.createdAt == createdAt &&
      other.isRead == isRead;

  @override
  int get hashCode => Object.hash(id, title, content, img, url, buttonLabel, createdAt, isRead);
}

@immutable
class AdminMessagesSnapshot {
  const AdminMessagesSnapshot({
    this.state = RequestState.idle,
    this.messages = const [],
    this.unread = 0,
  });

  final RequestState state;
  final List<AdminMessage> messages;
  final int unread;

  @override
  bool operator ==(Object other) =>
      other is AdminMessagesSnapshot &&
      other.state == state &&
      other.unread == unread &&
      listEquals(other.messages, messages);

  @override
  int get hashCode => Object.hash(state, unread, Object.hashAll(messages));
}

/// Official announcements / app updates shown as the "Official" chat in the
/// chat list. Reads the app notifications inbox (type 1 = official/system).
class AdminMessagesFeed {
  AdminMessagesFeed(this._dio);

  final DioFactory _dio;
  final ValueNotifier<AdminMessagesSnapshot> snapshot = ValueNotifier(const AdminMessagesSnapshot());

  int _page = 0;
  bool _more = true;
  bool _busy = false;

  bool get available => true;

  Future<Map<String, Object?>?> _list(int page) async {
    try {
      final response = await _dio.get('${EndPoints.baseURL}/community/notifications?type=1&page=$page');
      final body = response.data;
      if (body is! Map) return null;
      final raw = body['data'];
      final items = <Map<String, Object?>>[];
      if (raw is List) {
        for (final e in raw) {
          if (e is Map) {
            final map = Map<String, Object?>.from(e);
            final kind = '${map['kind'] ?? ''}';
            // Only the "visited your profile" notice is hidden here; every
            // other notification (announcements, updates, level ups, ...) stays.
            if (kind == 'profile.visit_profile' || kind == 'social.visit_profile') continue;
            final haystack = '${map['title'] ?? ''} ${map['content'] ?? ''}'.toLowerCase();
            if (haystack.contains('visited your profile')) continue;
            final data = map['data'];
            if (data is Map) {
              final label = '${data['button_label'] ?? ''}';
              if (label.isNotEmpty) map['button_label'] = label;
              if ((map['content'] == null || '${map['content']}'.isEmpty) && data['content'] != null) {
                map['content'] = '${data['content']}';
              }
              if ((map['img'] == null || '${map['img']}'.isEmpty) && data['img'] != null) {
                map['img'] = '${data['img']}';
              }
            }
            items.add(map);
          }
        }
      }
      final unread = items.where((m) => !(m['is_read'] == true || m['is_read'] == 1)).length;
      return {'ok': true, 'messages': items, 'unread': unread};
    } catch (_) {
      return null;
    }
  }

  Future<void> load({bool showLoading = true}) async {
    if (_busy) return;
    _busy = true;
    final before = snapshot.value;
    if (showLoading && before.messages.isEmpty) {
      snapshot.value = const AdminMessagesSnapshot(state: RequestState.loading);
    }
    final answer = await _list(1);
    _busy = false;
    if (answer == null || answer['ok'] != true) {
      snapshot.value = AdminMessagesSnapshot(
        state: before.messages.isEmpty ? RequestState.error : before.state,
        messages: before.messages,
        unread: before.unread,
      );
      return;
    }
    final list = _messages(answer);
    _page = 1;
    _more = list.length >= 10;
    snapshot.value = AdminMessagesSnapshot(
      state: list.isEmpty ? RequestState.empty : RequestState.loaded,
      messages: list,
      unread: _unread(answer),
    );
  }

  Future<void> loadMore() async {
    if (_busy || !_more || _page == 0) return;
    _busy = true;
    final answer = await _list(_page + 1);
    _busy = false;
    if (answer == null || answer['ok'] != true) return;
    final list = _messages(answer);
    _more = list.length >= 10;
    if (list.isEmpty) return;
    _page++;
    final known = {for (final m in snapshot.value.messages) m.id};
    snapshot.value = AdminMessagesSnapshot(
      state: RequestState.loaded,
      messages: [...snapshot.value.messages, for (final m in list) if (!known.contains(m.id)) m],
      unread: _unread(answer),
    );
  }

  Future<void> markRead() async {
    final before = snapshot.value;
    if (before.unread == 0) return;
    snapshot.value = AdminMessagesSnapshot(
      state: before.state,
      messages: [for (final m in before.messages) m.asRead],
    );
    try {
      await _dio.post('${EndPoints.baseURL}/community/notifications/read_all', data: {'type': 1});
    } catch (_) {
      snapshot.value = before;
    }
  }

  static List<AdminMessage> _messages(Map<String, Object?> answer) {
    final raw = answer['messages'];
    return [
      if (raw is List)
        for (final m in raw)
          if (m is Map<String, Object?>) AdminMessage.fromMap(m),
    ];
  }

  static int _unread(Map<String, Object?> answer) {
    final v = answer['unread'];
    return v is int ? v : int.tryParse('$v') ?? 0;
  }
}
