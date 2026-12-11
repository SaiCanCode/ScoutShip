import 'package:dio/dio.dart';
import 'package:scoutship/core/api/api_client.dart';

class SubmitHandler {
  final ApiClient _api;

  SubmitHandler(this._api);

  /// Submits text and/or an image. Returns the submission id.
  ///
  /// [imageBytes] is raw image data (not a file path) so this works on
  /// every platform — Flutter web has no dart:io, so uploads must be
  /// byte-based, not path-based.
  Future<int> submit({
    required String? text,
    List<int>? imageBytes,
    String? imageFilename,
    String? note,
  }) async {
    if ((text == null || text.isEmpty) && imageBytes == null) {
      throw Exception('Either text or image is required');
    }

    final formData = FormData();
    if (text != null && text.isNotEmpty) {
      formData.fields.add(MapEntry('text', text));
    }
    if (note != null && note.isNotEmpty) {
      formData.fields.add(MapEntry('note', note));
    }
    if (imageBytes != null) {
      final fileName = imageFilename ??
          '${DateTime.now().millisecondsSinceEpoch}.jpg';
      formData.files.add(
        MapEntry(
          'image',
          MultipartFile.fromBytes(imageBytes, filename: fileName),
        ),
      );
    }

    try {
      final response = await _api.dio.post(
        '/submissions',
        data: formData,
        options: Options(
          contentType: 'multipart/form-data',
        ),
      );

      if (response.statusCode == 201) {
        return response.data['id'] as int;
      }
      throw Exception('Failed to submit: ${response.statusCode}');
    } on DioException catch (e) {
      // Dio's default validateStatus throws on non-2xx before we ever
      // see the response, so the duplicate check must live here. The
      // 409 body carries {"duplicate_of": <original submission id>}.
      if (e.response?.statusCode == 409) {
        final data = e.response?.data;
        final existingId =
            data is Map ? data['duplicate_of'] as int? : null;
        throw DuplicateSubmissionException(existingId);
      }
      rethrow;
    }
  }
}

class DuplicateSubmissionException implements Exception {
  final int? existingId;
  DuplicateSubmissionException(this.existingId);

  @override
  String toString() => 'Duplicate submission (original id: $existingId)';
}
