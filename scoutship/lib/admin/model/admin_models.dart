/// A pending crowd submission in the reviewer queue.
class AdminSubmission {
  final int id;
  final int? submittedByUserId;
  final String rawText;
  final String? note;
  final String? imagePath;
  final Map<String, dynamic>? parsedFields;
  final String status;
  final String createdAt;

  AdminSubmission({
    required this.id,
    this.submittedByUserId,
    required this.rawText,
    this.note,
    this.imagePath,
    this.parsedFields,
    required this.status,
    required this.createdAt,
  });

  factory AdminSubmission.fromJson(Map<String, dynamic> json) {
    return AdminSubmission(
      id: json['id'] as int,
      submittedByUserId: json['submitted_by_user_id'] as int?,
      rawText: json['raw_text'] as String? ?? '',
      note: json['note'] as String?,
      imagePath: json['image_path'] as String?,
      parsedFields:
          json['parsed_fields'] as Map<String, dynamic>? ?? <String, dynamic>{},
      status: json['status'] as String? ?? 'pending_review',
      createdAt: json['created_at'] as String? ?? '',
    );
  }

  /// Convenience accessors over the frozen Gemini-extracted fields.
  String? get title => parsedFields?['title'] as String?;
  String? get company => parsedFields?['company'] as String?;
  String? get location => parsedFields?['location'] as String?;
}

/// A user in the admin directory.
class AdminUser {
  final int id;
  final String email;
  final String role;
  final bool canRepost;

  AdminUser({
    required this.id,
    required this.email,
    required this.role,
    required this.canRepost,
  });

  factory AdminUser.fromJson(Map<String, dynamic> json) {
    return AdminUser(
      id: json['id'] as int,
      email: json['email'] as String,
      role: json['role'] as String? ?? 'user',
      canRepost: json['can_repost'] as bool? ?? false,
    );
  }
}
