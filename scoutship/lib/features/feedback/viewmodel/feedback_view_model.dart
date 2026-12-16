import 'package:flutter/material.dart';
import 'package:scoutship/features/feedback/data/feedback_handler.dart';

class FeedbackViewModel extends ChangeNotifier {
  final FeedbackHandler _feedback;
  String _message = '';
  bool _loading = false;
  String? _error;
  int? _feedbackId;

  FeedbackViewModel(this._feedback);

  String get message => _message;
  bool get loading => _loading;
  String? get error => _error;
  int? get feedbackId => _feedbackId;

  void setMessage(String value) {
    _message = value;
    _error = null;
    notifyListeners();
  }

  Future<bool> submit() async {
    if (_message.trim().isEmpty) {
      _error = 'Please enter a message';
      notifyListeners();
      return false;
    }

    _loading = true;
    _error = null;
    notifyListeners();

    try {
      _feedbackId = await _feedback.submit(_message.trim());
      return true;
    } catch (e) {
      // Raw exception text never reaches the screen.
      _error = 'We could not send that. Check your connection and try again.';
      return false;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Clears the sent state so the person can send another note.
  void reset() {
    _message = '';
    _feedbackId = null;
    _error = null;
    notifyListeners();
  }
}
