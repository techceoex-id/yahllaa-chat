import 'package:general/src/core/index.dart';
import 'package:general/src/features/cp/cp_end_points.dart';

/// The CP calls the screens make. Every method returns the `data` map the server sent.
class CpRemote {
  CpRemote(this._dio);

  final DioFactory _dio;

  Map<String, dynamic> _data(dynamic body) {
    if (body is Map && body['data'] is Map) {
      return Map<String, dynamic>.from(body['data'] as Map);
    }
    return const <String, dynamic>{};
  }

  String _message(dynamic body) {
    if (body is Map) {
      final m = body['message'];
      if (m is String && m.isNotEmpty) return m;
    }
    return '';
  }

  Future<Map<String, dynamic>> center() async {
    final r = await _dio.get(CpEndPoints.center);
    return _data(r.data);
  }

  /// The CP board: `{user, top, other}` in the same shape the wealth board sends.
  Future<Map<String, dynamic>> ranking({int type = 0, bool isHome = false}) async {
    final r = await _dio.post(
      CpEndPoints.ranking,
      data: {'class': 'cp', 'type': '$type', 'is_home': '$isHome'},
    );
    return _data(r.data);
  }

  Future<Map<String, dynamic>> requests() async {
    final r = await _dio.get(CpEndPoints.requests);
    return _data(r.data);
  }

  Future<List<Map<String, dynamic>>> friends(String query) async {
    final r = await _dio.get(CpEndPoints.friends, queryParameters: {'q': query});
    final d = _data(r.data);
    final list = d['friends'];
    if (list is List) {
      return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return const <Map<String, dynamic>>[];
  }

  /// The live CP partner of [userId] for the profile badge, or null when the user has none.
  /// Never throws for an empty answer: a profile must open whether or not the user has a partner.
  Future<Map<String, dynamic>?> partner(String userId) async {
    final r = await _dio.get('${CpEndPoints.partner}/$userId');
    final d = _data(r.data);
    // the server answers {partner: {cp_id, level, card, partner: {id, name, image}}} or {partner: null}
    final whole = d['partner'];
    if (whole is! Map || whole['partner'] is! Map) return null;
    return Map<String, dynamic>.from(whole);
  }

  /// Buys [qty] of [cardId]. Throws [CpRefused] with the server's own words.
  Future<void> buy(int cardId, {int qty = 1}) async {
    final r = await _dio.post(CpEndPoints.buy, data: {'card_id': cardId, 'qty': qty});
    final body = r.data;
    if (body is Map && body['success'] == false) throw CpRefused(_message(body));
  }

  Future<void> sendRequest(int cardId, int receiverId) async {
    final r = await _dio.post(CpEndPoints.makeRequest, data: {'card_id': cardId, 'receiver_id': receiverId});
    final body = r.data;
    if (body is Map && body['success'] == false) throw CpRefused(_message(body));
  }

  Future<void> respond(int requestId, bool accept) async {
    final r = await _dio.post(CpEndPoints.respond, data: {'request_id': requestId, 'accept': accept});
    final body = r.data;
    if (body is Map && body['success'] == false) throw CpRefused(_message(body));
  }

  Future<void> cancel(int requestId) async {
    final r = await _dio.post(CpEndPoints.cancel(requestId));
    final body = r.data;
    if (body is Map && body['success'] == false) throw CpRefused(_message(body));
  }

  Future<void> unbind(int cpId) async {
    final r = await _dio.post(CpEndPoints.unbind(cpId));
    final body = r.data;
    if (body is Map && body['success'] == false) throw CpRefused(_message(body));
  }

  Future<void> setPrimary(int cpId) async {
    await _dio.post(CpEndPoints.primary(cpId));
  }
}

/// The server said no (closed card, limit reached, not enough coins). Its own words are the message.
class CpRefused implements Exception {
  CpRefused(this.message);
  final String message;
  @override
  String toString() => message.isEmpty ? 'CP: refused' : message;
}
