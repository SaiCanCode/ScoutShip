import 'package:scoutship/core/api/api_client.dart';

abstract class AuthHandler {
  Future<void> login(String email);
  Future<bool> isLoggedIn();
  Future<void> logout();
}

class AuthHandlerImpl implements AuthHandler {
  final ApiClient _api;

  AuthHandlerImpl(this._api);

  @override
  Future<void> login(String email) async {
    final response = await _api.dio.post(
      '/auth/login',
      data: {'email': email},
    );
    if (response.statusCode == 200) {
      final token = response.data['token'] as String;
      await _api.session.saveToken(token);
    } else {
      throw Exception('Login failed');
    }
  }

  @override
  Future<bool> isLoggedIn() => _api.session.isLoggedIn;

  @override
  Future<void> logout() => _api.session.clear();
}

class MockAuthHandler implements AuthHandler {
  @override
  Future<void> login(String email) async {
    await Future.delayed(const Duration(seconds: 1));
  }

  @override
  Future<bool> isLoggedIn() async => false;

  @override
  Future<void> logout() async {}
}
