import 'package:general/src/core/index.dart';
import 'package:general/src/features/family/family_end_points.dart';

class FamilyReply {
  const FamilyReply({required this.ok, required this.message, this.data});

  final bool ok;
  final String message;
  final Map<String, dynamic>? data;
}

class FamilyRemote {
  FamilyRemote(this._dio);

  final DioFactory _dio;

  Future<FamilyReply> _send(Future<dynamic> Function() call) async {
    final result = await execute<FamilyReply>(() async {
      final response = await call();
      final body = response.data;
      final map = body is Map ? Map<String, dynamic>.from(body) : <String, dynamic>{};
      final ok = map['success'] == true;
      final message = map['message']?.toString() ?? '';
      final data = map['data'] is Map ? Map<String, dynamic>.from(map['data'] as Map) : null;
      return FamilyReply(ok: ok, message: message, data: data);
    });
    return result.fold(
      (failure) => FamilyReply(ok: false, message: NetworkExceptions.getErrorMessage(failure)),
      (reply) => reply,
    );
  }

  Future<FamilyReply> config() => _send(() => _dio.get(FamilyEndPoints.config));

  Future<FamilyReply> list({String? q, int page = 1}) {
    final query = <String, dynamic>{'page': page};
    if (q != null && q.trim().isNotEmpty) query['q'] = q.trim();
    return _send(() => _dio.get(FamilyEndPoints.list, queryParameters: query));
  }

  Future<FamilyReply> ranking(String period) =>
      _send(() => _dio.get(FamilyEndPoints.ranking, queryParameters: {'period': period}));

  Future<FamilyReply> show(int id) => _send(() => _dio.get(FamilyEndPoints.show(id)));

  Future<FamilyReply> create({
    required String name,
    String intro = '',
    String notice = '',
    String? imagePath,
  }) async =>
      _send(() async {
        final data = <String, dynamic>{
          'name': name,
          'intro': intro,
          'notice': notice,
        };
        if (imagePath != null && imagePath.isNotEmpty) {
          data['image'] = await MultipartFile.fromFile(imagePath, filename: imagePath.split('/').last);
        }
        return _dio.post(FamilyEndPoints.create, data: imagePath != null && imagePath.isNotEmpty ? FormData.fromMap(data) : data);
      });

  Future<FamilyReply> update(
    int id, {
    required String name,
    String intro = '',
    String notice = '',
    String? imagePath,
    bool removeImage = false,
  }) async =>
      _send(() async {
        final data = <String, dynamic>{
          'name': name,
          'intro': intro,
          'notice': notice,
        };
        if (removeImage) {
          data['remove_image'] = true;
        } else if (imagePath != null && imagePath.isNotEmpty) {
          data['image'] = await MultipartFile.fromFile(imagePath, filename: imagePath.split('/').last);
        }
        return _dio.post(
          FamilyEndPoints.update(id),
          data: (removeImage || (imagePath != null && imagePath.isNotEmpty)) ? FormData.fromMap(data) : data,
        );
      });

  Future<FamilyReply> delete(int id) => _send(() => _dio.post(FamilyEndPoints.delete(id)));

  Future<FamilyReply> join(int id) => _send(() => _dio.post(FamilyEndPoints.join(id)));

  Future<FamilyReply> requests(int id) => _send(() => _dio.get(FamilyEndPoints.requests(id)));

  Future<FamilyReply> accept(int requestId) => _send(() => _dio.post(FamilyEndPoints.accept(requestId)));

  Future<FamilyReply> reject(int requestId) => _send(() => _dio.post(FamilyEndPoints.reject(requestId)));

  Future<FamilyReply> leave(int id) => _send(() => _dio.post(FamilyEndPoints.leave(id)));

  Future<FamilyReply> addMember(int id, String uid) =>
      _send(() => _dio.post(FamilyEndPoints.addMember(id), data: {'uid': uid}));

  Future<FamilyReply> removeMember(int id, int userId) =>
      _send(() => _dio.post(FamilyEndPoints.removeMember(id, userId)));

  Future<FamilyReply> setRole(int id, int userId, String role) =>
      _send(() => _dio.post(FamilyEndPoints.setRole(id, userId), data: {'role': role}));

  Future<FamilyReply> report(int id, String reason, String details) =>
      _send(() => _dio.post(FamilyEndPoints.report(id), data: {'reason': reason, 'details': details}));
}
