import 'package:dio/dio.dart';
import 'package:scoutship/core/session/session_store.dart';

class ApiClient {
  static const String baseUrl = 'http://localhost:8080';

  final Dio _dio;
  final SessionStore _session;

  ApiClient({required SessionStore session})
      : _session = session,
        _dio = Dio(BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 30),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
        )) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _session.readToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
        onError: (DioException e, handler) async {
          if (e.response?.statusCode == 401) {
            await _session.clear();
          }
          return handler.next(e);
        },
      ),
    );
  }

  Dio get dio => _dio;
  SessionStore get session => _session;
}
