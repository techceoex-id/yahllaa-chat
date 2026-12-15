import 'package:general/src/core/index.dart';
import 'package:general/src/features/special_id/special_id_end_points.dart';
import 'package:general/src/features/special_id/special_id_models.dart';

/// The Special ID calls the store needs.
class SpecialIdRemote {
  SpecialIdRemote(this._dio);

  final DioFactory _dio;

  /// The categories and the IDs on sale. THROWS when the call fails, so the store shows its error with "retry"
  /// (an empty list on failure would show the tab as empty).
  Future<SpecialIdData> list() async {
    final response = await _dio.get(SpecialIdEndPoints.list);
    final body = response.data;
    final data = body is Map ? body['data'] : null;
    if (data is! Map) throw StateError('special ids: no data');
    return SpecialIdData.fromJson(Map<String, dynamic>.from(data));
  }

  /// Buys the ID [wareId] with coins. The server charges nothing when the ID was taken meanwhile.
  ResultFuture<BaseResponse<String>> buy(int wareId, String key) => execute<BaseResponse<String>>(() async {
        final response = await _dio.post(SpecialIdEndPoints.buy, data: {'ware_id': wareId, 'key': key});
        final body = response.data;
        final map = body is Map ? body : const {};
        final ok = '${map['code']}' == '1';
        final message = '${map['message'] ?? ''}';
        if (!ok) throw SpecialIdRefused(message);
        return BaseResponse<String>(success: true, message: message, data: message);
      });
}

/// The server said no (taken, closed category, not enough coins). Its own words are the message.
class SpecialIdRefused implements Exception {
  SpecialIdRefused(this.message);
  final String message;
  @override
  String toString() => message;
}
