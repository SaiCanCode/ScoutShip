import 'package:flutter/material.dart';
import 'package:scoutship/alerts/data/alerts_handler.dart';
import 'package:scoutship/alerts/model/saved_search.dart';

class AlertsViewModel extends ChangeNotifier {
  final AlertsHandler _alerts;
  bool _loading = false;
  String? _error;
  List<SavedSearch> _savedSearches = [];
  int? _savedSearchId;

  AlertsViewModel(this._alerts);

  bool get loading => _loading;
  String? get error => _error;
  List<SavedSearch> get savedSearches => _savedSearches;
  int? get savedSearchId => _savedSearchId;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      _savedSearches = await _alerts.list();
    } catch (e) {
      _error = 'We could not load your alerts. Check your connection and try again.';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Creates a saved alert from a field, type and location.
  ///
  /// Returns true when the alert was created; false leaves [error] set so
  /// the screen can show it inline.
  Future<bool> create({
    String? field,
    String? opportunityType,
    String? locationQuery,
  }) async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      _savedSearchId = await _alerts.create(
        field: field,
        opportunityType: opportunityType,
        locationQuery: locationQuery,
      );
      await load();
      return _error == null;
    } catch (_) {
      _error = 'We could not save that alert. Try again in a moment.';
      return false;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Pauses or resumes an alert by toggling its active flag.
  Future<bool> setPaused(SavedSearch search, bool paused) async {
    try {
      await _alerts.patch(
        id: search.id,
        frequency: paused ? 'paused' : 'daily',
      );
      await load();
      return true;
    } catch (_) {
      _error = 'We could not update that alert. Try again in a moment.';
      notifyListeners();
      return false;
    }
  }

  Future<bool> delete(int id) async {
    try {
      await _alerts.delete(id);
      await load();
      return true;
    } catch (_) {
      _error = 'We could not delete that alert. Try again in a moment.';
      notifyListeners();
      return false;
    }
  }

  /// Brings a deleted alert back. Used by the Undo action in the delete
  /// toast.
  Future<bool> restore(int id) async {
    try {
      await _alerts.restore(id);
      await load();
      return true;
    } catch (_) {
      _error = 'We could not restore that alert. Try again in a moment.';
      notifyListeners();
      return false;
    }
  }
}
