class SavedSearch {
  final int id;
  final String? roleQuery;
  final String? locationQuery;
  final List<String> skillTags;
  final int? deadlineWindowDays;
  final String frequency;
  final String createdAt;

  SavedSearch({
    required this.id,
    this.roleQuery,
    this.locationQuery,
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
      skillTags: (json['skill_tags'] as List<dynamic>?)
          ?.cast<String>()
          .toList() ?? [],
      deadlineWindowDays: json['deadline_window_days'] as int?,
      frequency: json['frequency'] as String? ?? 'daily',
      createdAt: json['created_at'] as String? ?? '',
    );
  }
}
