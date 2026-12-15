import 'package:general/src/core/index.dart';

/// Endpoints of the Special ID add-on (server: `Modules/SpecialId/Routes/api.php`).
abstract final class SpecialIdEndPoints {
  static const String list = "${EndPoints.baseURL}/v2/special-ids";
  static const String buy = "${EndPoints.baseURL}/v2/special-ids/buy";
  static const String wear = "${EndPoints.baseURL}/v2/special-ids/wear";
  static const String takeOff = "${EndPoints.baseURL}/v2/special-ids/take-off";
}
