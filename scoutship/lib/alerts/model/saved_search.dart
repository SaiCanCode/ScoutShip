/// A saved alert.
///
/// A person saves a search by field, type and location. [field] and
/// [opportunityType] hold taxonomy values; [locationQuery] is free text.
class SavedSearch {
  final int id;
  final String? roleQuery;
  final String? locationQuery;
  final String? field;
  final String? opportunityType;
  final List<String> skillTags;
  final int? deadlineWindowDays;
  final String frequency;
  final String createdAt;

  SavedSearch({
    required this.id,
    this.roleQuery,
    this.locationQuery,
    this.field,
    this.opportunityType,
    required this.skillTags,
    this.deadlineWindowDays,
    required this.frequency,
    required this.createdAt,
  });

  factory SavedSearch.fromJson(Map<String, dynamic> json) {
    return SavedSearch(
      id: json['id'] as int,
      roleQuery: json['role_query'] as String?,
      locationQuery: json['location_query'] as String?,
      field: json['field'] as String?,
      opportunityType: json['opportunity_type'] as String?,
      skillTags: (json['skill_tags'] as List<dynamic>?)
              ?.cast<String>()
              .toList() ??
          const [],
      deadlineWindowDays: json['deadline_window_days'] as int?,
      frequency: json['frequency'] as String? ?? 'daily',
      createdAt: json['created_at'] as String? ?? '',
    );
  }
}
