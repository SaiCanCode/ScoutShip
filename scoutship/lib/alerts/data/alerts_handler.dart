import 'package:scoutship/core/api/api_client.dart';
import 'package:scoutship/alerts/model/saved_search.dart';

class AlertsHandler {
  final ApiClient _api;

  AlertsHandler(this._api);

  Future<List<SavedSearch>> list() async {
    final response = await _api.dio.get('/saved-searches');
    if (response.statusCode == 200) {
      final list = response.data as List<dynamic>;
      return list
          .map((e) => SavedSearch.fromJson(e as Map<String, dynamic>))
          .toList();
    } else {
      throw Exception('Failed to load saved searches');
    }
  }

  Future<int> create({
    String? roleQuery,
    String? locationQuery,
    List<String>? skillTags,
    String frequency = 'daily',
    String? field,
    String? opportunityType,
  }) async {
    final response = await _api.dio.post(
      '/saved-searches',
      data: {
        if (roleQuery != null && roleQuery.isNotEmpty)
          'role_query': roleQuery,
        if (locationQuery != null && locationQuery.isNotEmpty)
          'location_query': locationQuery,
        if (skillTags != null && skillTags.isNotEmpty)
          'skill_tags': skillTags,
        if (field != null && field.isNotEmpty) 'field': field,
        if (opportunityType != null && opportunityType.isNotEmpty)
          'opportunity_type': opportunityType,
        'frequency': frequency,
      },
    );

    if (response.statusCode == 201) {
      return response.data['id'] as int;
    } else {
      throw Exception('Failed to create saved search');
    }
  }

  Future<SavedSearch> patch({
    required int id,
    String? roleQuery,
    String? locationQuery,
    List<String>? skillTags,
    int? deadlineWindowDays,
    String? frequency,
    String? field,
    String? opportunityType,
    bool? isActive,
  }) async {
    final data = <String, dynamic>{};
    if (roleQuery != null) data['role_query'] = roleQuery;
    if (locationQuery != null) data['location_query'] = locationQuery;
    if (skillTags != null) data['skill_tags'] = skillTags;
    if (deadlineWindowDays != null) data['deadline_window_days'] = deadlineWindowDays;
    if (frequency != null) data['frequency'] = frequency;
    if (field != null) data['field'] = field;
    if (opportunityType != null) data['opportunity_type'] = opportunityType;
    if (isActive != null) data['is_active'] = isActive;

    final response = await _api.dio.patch(
      '/saved-searches/$id',
      data: data,
    );

    if (response.statusCode == 200) {
      return SavedSearch.fromJson(response.data as Map<String, dynamic>);
    } else {
      throw Exception('Failed to update saved search');
    }
  }

  /// Deactivates a saved search. The row is kept so the Undo action in the
  /// delete toast can restore it.
  Future<void> delete(int id) async {
    final response = await _api.dio.delete('/saved-searches/$id');
    if (response.statusCode != 200) {
      throw Exception('Failed to delete saved search');
    }
  }

  /// Brings a deleted saved search back.
  Future<void> restore(int id) async {
    final response = await _api.dio.patch(
      '/saved-searches/$id',
      data: const {'is_active': true},
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to restore saved search');
    }
  }
}
