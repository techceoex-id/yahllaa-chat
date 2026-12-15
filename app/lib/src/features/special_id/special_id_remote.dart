import 'package:general/src/core/index.dart';
import 'package:general/src/features/special_id/special_id_end_points.dart';
import 'package:general/src/features/special_id/special_id_models.dart';

/// The Special ID calls. Every one of them answers null when it fails, so the page can say so instead of throwing.
class SpecialIdRemote {
  SpecialIdRemote(this._dio);

  final DioFactory _dio;

  Future<SpecialIdData?> list() async {
    final result = await execute<SpecialIdData?>(() async {
      final response = await _dio.get(SpecialIdEndPoints.list);
      final body = response.data;
      final data = body is Map ? body['data'] : null;
      return data is Map ? SpecialIdData.fromJson(Map<String, dynamic>.from(data)) : null;
    });
    return result.fold((_) => null, (data) => data);
  }

  Future<bool> _post(String url, Map<String, dynamic> body) async {
    final result = await execute<bool>(() async {
      final response = await _dio.post(url, data: body);
      final data = response.data;
      if (data is! Map) return false;
      final code = data['code'];
      return code == null || (code is num && code == 1) || '$code' == '1';
    });
    return result.fold((_) => false, (ok) => ok);
  }

  Future<bool> buy(int id, String key) => _post(SpecialIdEndPoints.buy, {'id': id, 'key': key});

  Future<bool> wear(int id) => _post(SpecialIdEndPoints.wear, {'id': id});

  Future<bool> takeOff(int id) => _post(SpecialIdEndPoints.takeOff, {'id': id});
}
