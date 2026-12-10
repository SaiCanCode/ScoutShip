class SubmissionResult {
  final int id;
  final String status;

  SubmissionResult({required this.id, required this.status});

  factory SubmissionResult.fromJson(Map<String, dynamic> json) {
    return SubmissionResult(
      id: json['id'] as int,
      status: json['status'] as String,
    );
  }
}
