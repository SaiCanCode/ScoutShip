import 'package:flutter/material.dart';
import 'package:scoutship/browse/data/browse_handler.dart';
import 'package:scoutship/browse/model/posting.dart';

class BrowseViewModel extends ChangeNotifier {
  final BrowseHandler _browse;
  List<Posting> _items = [];
  bool _loading = false;
  String? _error;
  String? _nextCursor;

  BrowseViewModel(this._browse);

  List<Posting> get items => _items;
  bool get loading => _loading;
  String? get error => _error;
  String? get nextCursor => _nextCursor;

  Future<void> load({
    String? role,
    String? location,
    String? type,
    String? field,
    int? limit,
    String? cursor,
    bool loadMore = false,
  }) async {
    if (loadMore) {
      if (_nextCursor == null) return;
      cursor = _nextCursor;
    } else {
      _items = [];
      _nextCursor = null;
    }

    _loading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _browse.search(
        role: role,
        location: location,
        type: type,
        field: field,
        limit: limit,
        cursor: cursor,
      );
      if (loadMore) {
        _items.addAll(result.items);
      } else {
        _items = result.items;
      }
      _nextCursor = result.nextCursor;
    } catch (e) {
      _error = e.toString();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }
}
