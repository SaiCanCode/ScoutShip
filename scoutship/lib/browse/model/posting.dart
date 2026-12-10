class Posting {
  final int id;
  final String title;
  final String? companyName;
  final String? location;
  final List<String> skillTags;
  final String? field;
  final String? opportunityType;
  final String? deadline;

  Posting({
    required this.id,
    required this.title,
    this.companyName,
    this.location,
    this.skillTags = const [],
    this.field,
    this.opportunityType,
    this.deadline,
  });

  factory Posting.fromJson(Map<String, dynamic> json) {
    return Posting(
      id: json['id'] as int,
      title: json['title'] as String,
      companyName: json['company_name'] as String?,
      location: json['location'] as String?,
      skillTags: (json['skill_tags'] as List<dynamic>?)
          ?.cast<String>()
          .toList() ?? [],
      field: json['field'] as String?,
      opportunityType: json['opportunity_type'] as String?,
      deadline: json['deadline'] as String?,
    );
  }
}
