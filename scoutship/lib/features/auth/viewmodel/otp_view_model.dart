import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:scoutship/features/auth/data/auth_handler.dart';

/// View model for the OTP entry screen (specification section 7.2).
///
/// The person has already entered their email on the login screen and had a
/// code sent to it. This view model validates the 6-character code format
/// locally, calls verify-code on the API, and on success saves the JWT and
/// returns true so the screen can navigate to the home shell.
class OtpViewModel extends ChangeNotifier {
  final AuthHandler _auth;
  String _email = '';
  String _code = '';
  bool _loading = false;
  String? _error;

  OtpViewModel(this._auth);

  String get email => _email;
  String get code => _code;
  bool get loading => _loading;
  String? get error => _error;

  void setEmail(String value) {
    _email = value.trim();
    _error = null;
    notifyListeners();
  }

  void setCode(String value) {
    _code = value.trim().toUpperCase();
    _error = null;
    notifyListeners();
  }

  /// Returns true when the backend accepted the code and issued a token.
  /// Errors are written to [error] so the screen can display them.
  Future<bool> verify() async {
    if (!_isValidCode(_code)) {
      _error = 'Enter a valid 6-character code, like 9K4JV2.';
      notifyListeners();
      return false;
    }

    _loading = true;
    _error = null;
    notifyListeners();

    try {
      final ok = await _auth.verifyCode(_email, _code);
      if (ok) return true;
      _error = 'Invalid or expired code. Please try again.';
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status != null && (status == 400 || status == 401)) {
        _error = 'Invalid or expired code. Please try again.';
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

  bool _isValidCode(String code) {
    if (code.length != 6) {
      return false;
    }
    int digits = 0, letters = 0;
    for (int i = 0; i < code.length; i++) {
      final r = code.codeUnitAt(i);
      if (r >= 0x30 && r <= 0x39) {
        digits++;
      } else if (r >= 0x41 && r <= 0x5A) {
        letters++;
      } else {
        return false;
      }
    }
    return digits >= 4 && letters >= 2;
  }
}
