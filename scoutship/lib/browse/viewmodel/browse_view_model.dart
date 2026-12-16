import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:scoutship/browse/data/browse_handler.dart';
import 'package:scoutship/browse/model/posting.dart';

/// Owns the Browse query and filter state.
///
/// Filters live here (rather than in the screen) so the empty state, the
/// "Clear all" action and the result count all read the same source, and so
/// the debounce survives rebuilds.
class BrowseViewModel extends ChangeNotifier {
  BrowseViewModel(this._browse);

  final BrowseHandler _browse;

  List<Posting> _items = [];
  bool _loading = false;
  String? _error;
  String? _nextCursor;

  String _query = '';
  String? _type;
  String? _field;

  Timer? _debounce;
  int _requestId = 0;

  List<Posting> get items => _items;
  bool get isLoading => _loading;
  bool get loading => _loading;
  String? get error => _error;
  String? get nextCursor => _nextCursor;
  String get query => _query;
  String? get type => _type;
  String? get field => _field;

  /// A query or either filter counts as one active filter.
  int get activeFilterCount =>
      (_query.trim().isNotEmpty ? 1 : 0) +
      (_type != null ? 1 : 0) +
      (_field != null ? 1 : 0);

  bool get hasFilters => activeFilterCount > 0;

  /// Seeds filters handed over by another screen (e.g. an Alerts deep link).
  void seedFilters({List<String> types = const [], List<String> fields = const []}) {
    if (types.isNotEmpty) _type = types.first;
    if (fields.isNotEmpty) _field = fields.first;
  }

  /// Debounces typing by 300 ms so every keystroke does not hit the API.
  /// [immediate] is used for Enter and the search arrow.
  void setQuery(String value, {bool immediate = false}) {
    final changed = value != _query;
    _query = value;
    _debounce?.cancel();
    if (immediate) {
      load();
    } else if (changed) {
      _debounce = Timer(const Duration(milliseconds: 300), load);
      notifyListeners();
    }
  }

  void setType(String? value) {
    if (_type == value) return;
    _type = value;
    load();
  }

  void setField(String? value) {
    if (_field == value) return;
    _field = value;
    load();
  }

  void clearFilters() {
    _debounce?.cancel();
    _query = '';
    _type = null;
    _field = null;
    load();
  }

  Future<void> refresh() => load();

  Future<void> loadMore() => load(loadMore: true);

  Future<void> load({bool loadMore = false}) async {
    if (loadMore) {
      if (_nextCursor == null || _loading) return;
    } else {
      _items = [];
      _nextCursor = null;
    }

    final requestId = ++_requestId;
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _browse.search(
        role: _query.trim().isEmpty ? null : _query.trim(),
        type: _type,
        field: _field,
        limit: 20,
        cursor: loadMore ? _nextCursor : null,
      );
      if (requestId != _requestId) return;
      if (loadMore) {
        _items = [..._items, ...result.items];
      } else {
        _items = result.items;
      }
      _nextCursor = result.nextCursor;
    } catch (e) {
      if (requestId != _requestId) return;
      _error = e.toString();
    } finally {
      if (requestId == _requestId) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }
}
