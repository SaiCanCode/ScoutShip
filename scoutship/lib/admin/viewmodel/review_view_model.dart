import 'package:flutter/material.dart';
import 'package:scoutship/admin/data/admin_handler.dart';
import 'package:scoutship/admin/model/admin_models.dart';

class ReviewViewModel extends ChangeNotifier {
  final AdminHandler _admin;
  List<AdminSubmission> _items = [];
  bool _loading = false;
  String? _error;
  String? _lastAction;

  ReviewViewModel(this._admin);

  List<AdminSubmission> get items => _items;
  bool get loading => _loading;
  String? get error => _error;
  String? get lastAction => _lastAction;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      _items = await _admin.listPendingSubmissions();
    } catch (e) {
      _error = e.toString();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> approve(int id) async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      await _admin.approveSubmission(id);
      _lastAction = 'Submission #$id approved and published.';
      await load();
    } catch (e) {
      _error = e.toString();
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> reject(int id) async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      await _admin.rejectSubmission(id);
      _lastAction = 'Submission #$id rejected.';
      await load();
    } catch (e) {
      _error = e.toString();
      _loading = false;
      notifyListeners();
    }
  }
}
