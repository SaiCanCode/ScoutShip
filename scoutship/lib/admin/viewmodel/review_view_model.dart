import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:scoutship/admin/data/admin_handler.dart';
import 'package:scoutship/admin/model/admin_models.dart';

class ReviewViewModel extends ChangeNotifier {
  final AdminHandler _admin;
  List<AdminSubmission> _items = [];
  bool _loading = false;
  String? _error;
  String? _lastAction;
  final Map<int, Uint8List?> _imageCache = {};

  ReviewViewModel(this._admin);

  List<AdminSubmission> get items => _items;
  bool get loading => _loading;
  String? get error => _error;
  String? get lastAction => _lastAction;

  Future<void> load() async {
    _loading = true;
    _error = null;
    _lastAction = null;
    notifyListeners();

    try {
      _items = await _admin.listPendingSubmissions();
      // Drop cached thumbnails for submissions that left the queue.
      final liveIds = _items.map((e) => e.id).toSet();
      _imageCache.removeWhere((id, _) => !liveIds.contains(id));
    } catch (_) {
      // Raw exception text never reaches the screen.
      _error = 'We could not load the review queue. Check your connection and try again.';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Lazily fetches and caches a screenshot so scrolling/rebuilding cards
  /// doesn't re-download the same image.
  Future<Uint8List?> image(int id) async {
    if (_imageCache.containsKey(id)) return _imageCache[id];
    try {
      final bytes = await _admin.fetchSubmissionImage(id);
      _imageCache[id] = bytes;
      return bytes;
    } catch (_) {
      _imageCache[id] = null;
      return null;
    }
  }

  /// Approves a submission, optionally overriding what the extractor read.
  ///
  /// The overrides let a reviewer fix an image-only submission that the
  /// extractor could not read, so it can still be published.
  Future<bool> approve(
    int id, {
    String? field,
    String? opportunityType,
    String? title,
    String? company,
    String? location,
  }) async {
    _loading = true;
    _error = null;
    _lastAction = null;
    notifyListeners();

    try {
      await _admin.approveSubmission(
        id,
        field: field,
        opportunityType: opportunityType,
        title: title,
        company: company,
        location: location,
      );
      _lastAction = 'Submission #$id approved and published.';
      await load();
      return true;
    } catch (_) {
      // Raw exception text never reaches the screen.
      _error = 'We could not publish that submission. Try again in a moment.';
      _loading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> reject(int id) async {
    _loading = true;
    _error = null;
    _lastAction = null;
    notifyListeners();

    try {
      await _admin.rejectSubmission(id);
      _lastAction = 'Submission #$id rejected.';
      await load();
      return true;
    } catch (_) {
      _error = 'We could not reject that submission. Try again in a moment.';
      _loading = false;
      notifyListeners();
      return false;
    }
  }
}
