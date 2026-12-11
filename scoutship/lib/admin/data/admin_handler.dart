import 'package:scoutship/admin/model/admin_models.dart';
import 'package:scoutship/core/api/api_client.dart';

class AdminHandler {
  final ApiClient _api;

  AdminHandler(this._api);

  Future<List<AdminSubmission>> listPendingSubmissions() async {
    final response = await _api.dio.get(
      '/admin/submissions',
      queryParameters: {'limit': 100},
    );
    if (response.statusCode == 200) {
      final list = response.data as List<dynamic>;
      return list
          .map((e) => AdminSubmission.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    throw Exception('Failed to load review queue');
  }

  Future<void> approveSubmission(
    int id, {
    String? field,
    String? opportunityType,
  }) async {
    final response = await _api.dio.post(
      '/admin/submissions/$id/approve',
      data: {
        if (field != null && field.isNotEmpty) 'field': field,
        if (opportunityType != null && opportunityType.isNotEmpty)
          'opportunity_type': opportunityType,
      },
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to approve submission');
    }
  }

  Future<void> rejectSubmission(int id) async {
    final response = await _api.dio.post(
      '/admin/submissions/$id/reject',
      data: {},
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to reject submission');
    }
  }

  Future<List<AdminUser>> listUsers() async {
    final response = await _api.dio.get('/admin/users');
    if (response.statusCode == 200) {
      final list = response.data as List<dynamic>;
      return list
          .map((e) => AdminUser.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    throw Exception('Failed to load users');
  }

  Future<void> updateUserRole({
    required int id,
    required String role,
    bool? canRepost,
  }) async {
    final response = await _api.dio.patch(
      '/admin/users/$id/role',
      data: {
        'role': role,
        if (canRepost != null) 'can_repost': canRepost,
      },
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to update role');
    }
  }

  Future<void> deleteUser(int id) async {
    final response = await _api.dio.delete('/admin/users/$id');
    if (response.statusCode != 200) {
      throw Exception('Failed to delete user');
    }
  }
}
