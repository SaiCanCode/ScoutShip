import 'dart:io';

import 'package:dio/dio.dart';
import 'package:scoutship/core/api/api_client.dart';

class SubmitHandler {
  final ApiClient _api;

  SubmitHandler(this._api);

  Future<int> submit({
    required String? text,
    File? image,
    String? note,
  }) async {
    if ((text == null || text.isEmpty) && image == null) {
      throw Exception('Either text or image is required');
    }

    final formData = FormData();
    if (text != null && text.isNotEmpty) {
      formData.fields.add(MapEntry('text', text));
    }
    if (note != null && note.isNotEmpty) {
      formData.fields.add(MapEntry('note', note));
    }
    if (image != null) {
      final fileName = '${DateTime.now().millisecondsSinceEpoch}.jpg';
      formData.files.add(MapEntry('image', await MultipartFile.fromFile(image.path, filename: fileName)));
    }

    final response = await _api.dio.post(
      '/submissions',
      data: formData,
      options: Options(
        contentType: 'multipart/form-data',
      ),
    );

    if (response.statusCode == 201) {
      return response.data['id'] as int;
    } else if (response.statusCode == 409) {
      throw DuplicateSubmissionException(
        response.data['duplicate_of'] as int,
      );
    } else {
      throw Exception('Failed to submit: ${response.statusCode}');
    }
  }
}

class DuplicateSubmissionException implements Exception {
  final int existingId;
  DuplicateSubmissionException(this.existingId);

  @override
  String toString() => 'Duplicate submission (original id: $existingId)';
}
