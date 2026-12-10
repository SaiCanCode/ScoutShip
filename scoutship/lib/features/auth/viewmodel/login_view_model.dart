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
  bool get loading => _loading;
  String? get error => _error;

  void setEmail(String value) {
    _email = value.trim();
    _error = null;
    notifyListeners();
  }

  /// Returns true when the backend issued a token, false on any failure.
  /// Errors are written to [error] so the screen can display them.
  Future<bool> login() async {
    if (!_isValidEmail(_email)) {
      _error = 'Please enter a valid email address (e.g., you@example.com).';
      notifyListeners();
      return false;
    }

    _loading = true;
    _error = null;
    notifyListeners();

    try {
      await _auth.login(_email);
      return true;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status != null) {
        _error = 'Login failed (server returned $status).';
      } else if (e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout) {
        _error = 'Cannot reach the server: network error.';
      } else {
        _error = 'Network error: ${e.type.name}.';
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
