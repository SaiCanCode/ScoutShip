import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:scoutship/features/auth/data/auth_handler.dart';

class LoginViewModel extends ChangeNotifier {
  final AuthHandler _auth;
  String _email = '';
  bool _loading = false;
  String? _error;

  LoginViewModel(this._auth);

  String get email => _email;
  AuthHandler get authHandler => _auth;
  bool get loading => _loading;
  String? get error => _error;

  void setEmail(String value) {
    _email = value.trim();
    _error = null;
    notifyListeners();
  }

  /// Sends a one-time code to the email. Returns true when the API accepted
  /// the request (202). Never reveals whether the email exists.
  Future<bool> sendCode() async {
    if (!_isValidEmail(_email)) {
      _error = 'Enter a valid email, like you@example.com.';
      notifyListeners();
      return false;
    }

    _loading = true;
    _error = null;
    notifyListeners();

    try {
      return await _auth.sendCode(_email);
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status != null) {
        _error = 'We could not send a code. Try again in a moment.';
      } else if (e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout) {
        _error = 'Cannot reach the server. Check your connection and try again.';
      } else {
        _error = 'Something went wrong. Please try again.';
      }
    } catch (_) {
      _error = 'Something went wrong. Please try again.';
    } finally {
      _loading = false;
      notifyListeners();
    }

    return false;
  }

  bool _isValidEmail(String email) {
    if (email.isEmpty || !email.contains('@')) return false;
    final parts = email.split('@');
    if (parts.length != 2) return false;
    if (parts[0].isEmpty || parts[1].isEmpty) return false;
    if (!parts[1].contains('.')) return false;
    final domainParts = parts[1].split('.');
    if (domainParts.any((part) => part.isEmpty)) return false;
    return true;
  }
}
