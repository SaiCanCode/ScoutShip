import 'package:scoutship/core/api/api_client.dart';

abstract class AuthHandler {
  /// Sends a one-time code to the given email. Returns true when the API
  /// accepted the request (202). Never reveals whether the email exists.
  Future<bool> sendCode(String email);

  /// Verifies the one-time code for the given email. On success saves the
  /// returned JWT to the session store. Returns true on success.
  Future<bool> verifyCode(String email, String code);

  Future<bool> isLoggedIn();
  Future<void> logout();
}

class AuthHandlerImpl implements AuthHandler {
  final ApiClient _api;

  AuthHandlerImpl(this._api);

  @override
  Future<bool> sendCode(String email) async {
    final response = await _api.dio.post(
      '/auth/send-code',
      data: {'email': email},
    );
    return response.statusCode == 202;
  }

  @override
  Future<bool> verifyCode(String email, String code) async {
    final response = await _api.dio.post(
      '/auth/verify-code',
      data: {'email': email, 'code': code},
    );
    if (response.statusCode == 200) {
      final token = response.data['token'] as String;
      await _api.session.saveToken(token);
      return true;
    }
    return false;
  }

  @override
  Future<bool> isLoggedIn() => _api.session.isLoggedIn;

  @override
  Future<void> logout() => _api.session.clear();
}

class MockAuthHandler implements AuthHandler {
  @override
  Future<bool> sendCode(String email) async {
    await Future.delayed(const Duration(seconds: 1));
    return true;
  }

  @override
  Future<bool> verifyCode(String email, String code) async {
    await Future.delayed(const Duration(seconds: 1));
    return true;
  }

  @override
  Future<bool> isLoggedIn() async => false;

  @override
  Future<void> logout() async {}
}
