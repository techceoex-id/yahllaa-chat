import 'package:general/src/core/index.dart';
import 'package:general/src/features/lucky_box/domain/lucky_box_types.dart';
import 'package:general/src/features/lucky_box/lucky_box_end_points.dart';

/// Balasan satu panggilan Lucky Box: sukses + pesan server + data (map), atau gagal + pesan.
class LuckyBoxReply {
  const LuckyBoxReply({required this.ok, required this.message, this.data});

  final bool ok;
  final String message;
  final Map<String, dynamic>? data;
}

/// Semua panggilan HTTP fitur Lucky Box. Tidak pernah melempar: penolakan server atau koneksi putus kembali sebagai [LuckyBoxReply] gagal.
class LuckyBoxRemote {
  LuckyBoxRemote(this._dio);

  final DioFactory _dio;

  Future<LuckyBoxReply> _send(Future<dynamic> Function() call) async {
    final result = await execute<LuckyBoxReply>(() async {
      final response = await call();
      final body = response.data;
      final map = body is Map ? Map<String, dynamic>.from(body) : <String, dynamic>{};
      final ok = map['success'] == true;
      final message = map['message']?.toString() ?? '';
      final data = map['data'] is Map ? Map<String, dynamic>.from(map['data'] as Map) : null;
      return LuckyBoxReply(ok: ok, message: message, data: data);
    });
    return result.fold(
      (failure) => LuckyBoxReply(ok: false, message: NetworkExceptions.getErrorMessage(failure)),
      (reply) => reply,
    );
  }

  Future<LuckyBoxReply> config() => _send(() => _dio.get(LuckyBoxEndPoints.config));

  Future<LuckyBoxReply> open({String? venueId}) {
    final path = (venueId != null && venueId.isNotEmpty)
        ? '${LuckyBoxEndPoints.open}?venue_id=$venueId'
        : LuckyBoxEndPoints.open;
    return _send(() => _dio.get(path));
  }

  Future<LuckyBoxReply> send(LuckyBoxParam param) => _send(() => _dio.post(
        LuckyBoxEndPoints.send,
        data: {
          'box_id': int.tryParse(param.boxId) ?? param.boxId,
          'count': int.tryParse(param.quantity) ?? 1,
          if (param.venueId != null && param.venueId!.isNotEmpty) 'venue_id': int.tryParse(param.venueId!) ?? param.venueId,
          if (param.fromVenueId != null && param.fromVenueId!.isNotEmpty)
            'from_venue_id': int.tryParse(param.fromVenueId!) ?? param.fromVenueId,
        },
      ));

  Future<LuckyBoxReply> pick(int boxUseId) => _send(() => _dio.post(
        LuckyBoxEndPoints.pick,
        data: {'box_use_id': boxUseId},
      ));

  Future<LuckyBoxReply> history() => _send(() => _dio.get(LuckyBoxEndPoints.history));

  /// Kotak aktif di satu room (endpoint extra-data room milik VoiceRooms).
  Future<LuckyBoxReply> roomExtraData(String roomId) =>
      _send(() => _dio.get('${EndPoints.baseURL}/rooms/extra-data?room_id=$roomId'));
}
