import 'package:scoutship/core/api/api_client.dart';

class FeedbackHandler {
  final ApiClient _api;

  FeedbackHandler(this._api);

  Future<int> submit(String message) async {
    final response = await _api.dio.post(
      '/feedback',
      data: {'message': message},
    );
    if (response.statusCode == 201) {
      return response.data['id'] as int;
    } else {
      throw Exception('Failed to send feedback');
    }
  }
}
