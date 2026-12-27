import 'package:general/src/core/index.dart';

/// Endpoint fitur Lucky Box (server: `Modules/LuckyBox/Routes/api.php`).
abstract final class LuckyBoxEndPoints {
  static const String config = "${EndPoints.baseURL}/box/config";
  static const String open = "${EndPoints.baseURL}/box/open";
  static const String send = "${EndPoints.baseURL}/box/send";
  static const String pick = "${EndPoints.baseURL}/box/pick";
  static const String history = "${EndPoints.baseURL}/box/history";
}
