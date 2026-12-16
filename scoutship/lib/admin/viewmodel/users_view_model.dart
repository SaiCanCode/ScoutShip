import 'package:flutter/material.dart';
import 'package:scoutship/admin/data/admin_handler.dart';
import 'package:scoutship/admin/model/admin_models.dart';

class UsersViewModel extends ChangeNotifier {
  final AdminHandler _admin;
  List<AdminUser> _users = [];
  bool _loading = false;
  String? _error;
  String? _lastAction;

  UsersViewModel(this._admin);

  List<AdminUser> get users => _users;
  bool get loading => _loading;
  String? get error => _error;
  String? get lastAction => _lastAction;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      _users = await _admin.listUsers();
    } catch (_) {
      // Raw exception text never reaches the screen.
      _error = 'We could not load the user list. Check your connection and try again.';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<bool> updateRole(
    AdminUser user,
    String role,
    bool canRepost,
  ) async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      await _admin.updateUserRole(
        id: user.id,
        role: role,
        canRepost: canRepost,
      );
      _lastAction = '${user.email} is now $role.';
      await load();
      return true;
    } catch (_) {
      _error = 'We could not update that role. Try again in a moment.';
      _loading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteUser(AdminUser user) async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      await _admin.deleteUser(user.id);
      _lastAction = '${user.email} was deleted.';
      await load();
      return true;
    } catch (_) {
      _error = 'We could not delete that account. Try again in a moment.';
      _loading = false;
      notifyListeners();
      return false;
    }
  }
}
