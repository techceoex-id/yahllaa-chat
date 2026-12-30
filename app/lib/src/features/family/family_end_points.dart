import 'package:general/src/core/index.dart';

abstract final class FamilyEndPoints {
  static const String base = "${EndPoints.baseURL}/families";
  static const String config = "$base/config";
  static const String list = "$base/list";
  static const String ranking = "$base/ranking";
  static const String create = "$base/create";
  static String show(int id) => "$base/$id";
  static String update(int id) => "$base/$id/update";
  static String delete(int id) => "$base/$id/delete";
  static String join(int id) => "$base/$id/join";
  static String requests(int id) => "$base/$id/requests";
  static String accept(int requestId) => "$base/requests/$requestId/accept";
  static String reject(int requestId) => "$base/requests/$requestId/reject";
  static String leave(int id) => "$base/$id/leave";
  static String addMember(int id) => "$base/$id/members/add";
  static String removeMember(int id, int userId) => "$base/$id/members/$userId/remove";
  static String setRole(int id, int userId) => "$base/$id/members/$userId/role";
  static String report(int id) => "$base/$id/report";
}
