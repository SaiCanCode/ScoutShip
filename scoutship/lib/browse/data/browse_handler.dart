import 'package:scoutship/core/api/api_client.dart';
import 'package:scoutship/browse/model/posting.dart';

class SearchResult {
  final List<Posting> items;
  final String? nextCursor;

  SearchResult({required this.items, required this.nextCursor});
}

class BrowseHandler {
  final ApiClient _api;

  BrowseHandler(this._api);

  Future<SearchResult> search({
    String? role,
    String? location,
    String? type,
    String? field,
    int? limit,
    String? cursor,
  }) async {
    final queryParams = <String, dynamic>{};
    if (role != null && role.isNotEmpty) queryParams['role'] = role;
    if (location != null && location.isNotEmpty) queryParams['location'] = location;
    if (type != null && type.isNotEmpty) queryParams['type'] = type;
    if (field != null && field.isNotEmpty) queryParams['field'] = field;
    if (limit != null) queryParams['limit'] = limit;
    if (cursor?.isNotEmpty == true) queryParams['cursor'] = cursor;

    final response = await _api.dio.get(
      '/postings',
      queryParameters: queryParams,
    );

    if (response.statusCode == 200) {
      final list = response.data as List<dynamic>;
      final items = list
          .map((e) => Posting.fromJson(e as Map<String, dynamic>))
          .toList();

      final headers = response.headers;
      String? nextCursor;
      final values = headers['x-next-cursor'];
      if (values != null && values.isNotEmpty) {
        nextCursor = values.first;
      }

      return SearchResult(items: items, nextCursor: nextCursor);
    } else {
      throw Exception('Failed to load postings');
    }
  }
}
