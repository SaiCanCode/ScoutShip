import 'package:scoutship/core/api/api_client.dart';

class UserInterests {
  final int id;
  final String email;
  final String role;
  final bool canRepost;
  final List<String> interestedTypes;
  final List<String> interestedFields;

  UserInterests({
    required this.id,
    required this.email,
    required this.role,
    required this.canRepost,
    required this.interestedTypes,
    required this.interestedFields,
  });

  factory UserInterests.fromJson(Map<String, dynamic> json) {
    return UserInterests(
      id: json['id'] as int,
      email: json['email'] as String,
      role: json['role'] as String,
      canRepost: json['can_repost'] as bool,
      interestedTypes: (json['interested_types'] as List<dynamic>?)
          ?.cast<String>()
          .toList() ?? [],
      interestedFields: (json['interested_fields'] as List<dynamic>?)
          ?.cast<String>()
          .toList() ?? [],
    );
  }
}

class InterestsHandler {
  final ApiClient _api;

  InterestsHandler(this._api);

  Future<UserInterests> getMe() async {
    final response = await _api.dio.get('/me');
    if (response.statusCode == 200) {
      return UserInterests.fromJson(response.data as Map<String, dynamic>);
    } else {
      throw Exception('Failed to load profile');
    }
  }

  Future<UserInterests> updateInterests({
    required List<String> types,
    required List<String> fields,
  }) async {
    final response = await _api.dio.patch(
      '/me/interests',
      data: {
        'types': types,
        'fields': fields,
      },
    );
    if (response.statusCode == 200) {
      return UserInterests.fromJson(response.data as Map<String, dynamic>);
    } else {
      throw Exception('Failed to update interests');
    }
  }
}
