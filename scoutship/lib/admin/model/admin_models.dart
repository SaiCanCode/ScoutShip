/// A pending crowd submission in the reviewer queue.
class AdminSubmission {
  final int id;
  final int? submittedByUserId;
  final String? submittedByEmail;
  final String rawText;
  final String? note;
  final String? imagePath;
  final Map<String, dynamic>? parsedFields;
  final String status;
  final String createdAt;

  AdminSubmission({
    required this.id,
    this.submittedByUserId,
    this.submittedByEmail,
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
      submittedByEmail: json['submitted_by_email'] as String?,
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

  /// The field the extractor chose, if any.
  String? get field => parsedFields?['field'] as String?;

  /// The opportunity type the extractor chose, if any.
  String? get opportunityType => parsedFields?['opportunity_type'] as String?;

  /// How long ago the submission arrived, in the compact wording the
  /// specification asks for ("2h ago", "3d ago").
  ///
  /// Returns an empty string when the timestamp cannot be parsed, so the
  /// row simply omits the time rather than showing a broken one.
  String get relativeTime {
    final parsed = DateTime.tryParse(createdAt);
    if (parsed == null) return '';

    final elapsed = clock().difference(parsed.toLocal());
    if (elapsed.isNegative) return 'just now';
    if (elapsed.inMinutes < 1) return 'just now';
    if (elapsed.inHours < 1) return '${elapsed.inMinutes}m ago';
    if (elapsed.inHours < 24) return '${elapsed.inHours}h ago';
    if (elapsed.inDays < 7) return '${elapsed.inDays}d ago';
    if (elapsed.inDays < 30) return '${(elapsed.inDays / 7).floor()}w ago';
    return '${(elapsed.inDays / 30).floor()}mo ago';
  }

  /// The clock used to turn a timestamp into a relative time.
  ///
  /// Golden tests override this so the rendered relative time does not
  /// change every hour and invalidate the reference images.
  static DateTime Function() clock = DateTime.now;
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
