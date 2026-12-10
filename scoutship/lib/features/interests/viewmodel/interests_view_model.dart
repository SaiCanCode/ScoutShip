import 'package:flutter/material.dart';
import 'package:scoutship/features/interests/data/interests_handler.dart';

class InterestsViewModel extends ChangeNotifier {
  final InterestsHandler _interests;
  UserInterests? _profile;
  bool _loading = false;
  String? _error;

  final List<String> _selectedTypes = [];
  final List<String> _selectedFields = [];

  InterestsViewModel(this._interests);

  UserInterests? get profile => _profile;
  bool get loading => _loading;
  String? get error => _error;
  List<String> get selectedTypes => List.unmodifiable(_selectedTypes);
  List<String> get selectedFields => List.unmodifiable(_selectedFields);

  static const List<String> _allTypes = [
    'internship',
    'graduate_trainee',
    'full_time',
    'scholarship',
  ];

  static const List<String> _allFields = [
    'software_engineering',
    'mobile_development',
    'data_ai',
    'agriculture',
    'oil_gas',
    'finance',
    'marketing',
    'other',
  ];

  List<String> get allTypes => _allTypes;
  List<String> get allFields => _allFields;

  bool isTypeSelected(String type) => _selectedTypes.contains(type);
  bool isFieldSelected(String field) => _selectedFields.contains(field);

  Future<void> loadProfile() async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      _profile = await _interests.getMe();
      _selectedTypes
        ..clear()
        ..addAll(_profile!.interestedTypes);
      _selectedFields
        ..clear()
        ..addAll(_profile!.interestedFields);
    } catch (e) {
      _error = e.toString();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  void toggleType(String type) {
    if (_selectedTypes.contains(type)) {
      _selectedTypes.remove(type);
    } else {
      _selectedTypes.add(type);
    }
    _error = null;
    notifyListeners();
  }

  void toggleField(String field) {
    if (_selectedFields.contains(field)) {
      _selectedFields.remove(field);
    } else {
      _selectedFields.add(field);
    }
    _error = null;
    notifyListeners();
  }

  Future<bool> saveInterests() async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      final updated = await _interests.updateInterests(
        types: _selectedTypes,
        fields: _selectedFields,
      );
      _profile = updated;
      return true;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }
}
