import 'package:general/src/core/index.dart';

/// The CP (Couples) calls. Same names as the UTD CP feature.
class CpEndPoints {
  CpEndPoints._();

  static String get center => '${EndPoints.baseURL}/v1/cp/cp-center';
  static String get relations => '${EndPoints.baseURL}/v1/cp/cp-relations';
  static String get store => '${EndPoints.baseURL}/v1/cp/cp-store';
  static String get buy => '${EndPoints.baseURL}/v1/cp/cp-cards/buy';
  static String get requests => '${EndPoints.baseURL}/v1/cp/cp-requests';
  static String get respond => '${EndPoints.baseURL}/v1/cp/respond-request';
  static String get makeRequest => '${EndPoints.baseURL}/v1/cp/make-cp-request';
  static String get friends => '${EndPoints.baseURL}/v1/cp/cp-friends';
  static String get profile => '${EndPoints.baseURL}/v1/cp/cp-profile';
  static String cancel(int id) => '${EndPoints.baseURL}/v1/cp/cp/$id/cancel';
  static String unbind(int id) => '${EndPoints.baseURL}/v1/cp/cp/$id/unbind';
  static String primary(int id) => '${EndPoints.baseURL}/v1/cp/cp/$id/primary';

  static String get partner => '${EndPoints.baseURL}/v1/cp/cp-partner';
  static String get ranking => '${EndPoints.baseURL}/v1/cp/cp-ranking';
}
