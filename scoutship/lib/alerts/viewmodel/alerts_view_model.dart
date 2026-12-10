import 'package:flutter/material.dart';
import 'package:scoutship/alerts/data/alerts_handler.dart';
import 'package:scoutship/alerts/model/saved_search.dart';

class AlertsViewModel extends ChangeNotifier {
  final AlertsHandler _alerts;
  bool _loading = false;
  String? _error;
  List<SavedSearch> _savedSearches = [];
  int? _savedSearchId;
  bool _editMode = false;
  int? _editingId;
  String _editRoleQuery = '';
  String _editLocationQuery = '';

  AlertsViewModel(this._alerts);

  bool get loading => _loading;
  String? get error => _error;
  List<SavedSearch> get savedSearches => _savedSearches;
  int? get savedSearchId => _savedSearchId;
  bool get editMode => _editMode;
  int? get editingId => _editingId;
  String get editRoleQuery => _editRoleQuery;
  String get editLocationQuery => _editLocationQuery;

  void setRoleQuery(String v) => _editRoleQuery = v;
  void setLocationQuery(String v) => _editLocationQuery = v;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      _savedSearches = await _alerts.list();
    } catch (e) {
      _error = e.toString();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> create({
    required String roleQuery,
    required String locationQuery,
  }) async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      _savedSearchId = await _alerts.create(
        roleQuery: roleQuery.isEmpty ? null : roleQuery,
        locationQuery: locationQuery.isEmpty ? null : locationQuery,
      );
      await load();
    } catch (e) {
      _error = e.toString();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  void startEdit(SavedSearch search) {
    _editingId = search.id;
    _editRoleQuery = search.roleQuery ?? '';
    _editLocationQuery = search.locationQuery ?? '';
    _editMode = true;
    _error = null;
    notifyListeners();
  }

  void cancelEdit() {
    _editingId = null;
    _editRoleQuery = '';
    _editLocationQuery = '';
    _editMode = false;
    notifyListeners();
  }

  Future<void> saveEdit() async {
    if (_editingId == null) return;

    _loading = true;
    _error = null;
    notifyListeners();

    try {
      await _alerts.patch(
        id: _editingId!,
        roleQuery: _editRoleQuery.isEmpty ? null : _editRoleQuery,
        locationQuery: _editLocationQuery.isEmpty ? null : _editLocationQuery,
      );
      cancelEdit();
      await load();
    } catch (e) {
      _error = e.toString();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> delete(int id) async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      await _alerts.delete(id);
      await load();
    } catch (e) {
      _error = e.toString();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }
}
