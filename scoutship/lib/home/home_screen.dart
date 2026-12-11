import 'package:flutter/material.dart';
import 'package:scoutship/core/di/injection_container.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/widgets/scout_scaffold.dart';
import 'package:scoutship/alerts/view/alerts_screen.dart';
import 'package:scoutship/alerts/viewmodel/alerts_view_model.dart';
import 'package:scoutship/browse/view/browse_screen.dart';
import 'package:scoutship/browse/viewmodel/browse_view_model.dart';
import 'package:scoutship/submit/view/submit_screen.dart';
import 'package:scoutship/submit/viewmodel/submit_view_model.dart';
import 'package:scoutship/features/feedback/view/feedback_screen.dart';
import 'package:scoutship/admin/view/review_screen.dart';
import 'package:scoutship/admin/view/users_screen.dart';
import 'package:scoutship/admin/viewmodel/review_view_model.dart';
import 'package:scoutship/admin/viewmodel/users_view_model.dart';

class HomeScreen extends StatefulWidget {
  final InjectionContainer di;

  const HomeScreen({super.key, required this.di});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;
  String _role = 'user';

  late final BrowseViewModel _browse = BrowseViewModel(widget.di.browseHandler);
  late final SubmitViewModel _submit = SubmitViewModel(widget.di.submitHandler);
  late final AlertsViewModel _alerts = AlertsViewModel(widget.di.alertsHandler);
  ReviewViewModel? _review;
  UsersViewModel? _users;

  bool get _isReviewer => _role == 'reviewer' || _role == 'admin';
  bool get _isAdmin => _role == 'admin';

  @override
  void initState() {
    super.initState();
    _loadRole();
  }

  /// The signed-in user's role drives which tabs exist. Reviewers get the
  /// submission queue; admins additionally get the users-and-roles screen.
  Future<void> _loadRole() async {
    try {
      final me = await widget.di.interestsHandler.getMe();
      if (!mounted) return;
      setState(() => _role = me.role);
    } catch (_) {
      // Role fetch failing must never lock the user out of the base tabs;
      // they simply stay at 'user' until the next login.
    }
  }

  @override
  void dispose() {
    _browse.dispose();
    _submit.dispose();
    _alerts.dispose();
    _review?.dispose();
    _users?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screens = <Widget>[
      BrowseScreen(
        viewModel: _browse,
        currentIndex: _index,
        onIndexChanged: (i) => setState(() => _index = i),
      ),
      SubmitScreen(
        viewModel: _submit,
        currentIndex: _index,
        onIndexChanged: (i) => setState(() => _index = i),
      ),
      AlertsScreen(
        viewModel: _alerts,
        currentIndex: _index,
        onIndexChanged: (i) => setState(() => _index = i),
      ),
      FeedbackScreen(di: widget.di),
    ];
    final icons = <IconData>[
      Icons.search,
      Icons.add_circle_outline,
      Icons.notifications,
      Icons.feedback,
    ];
    final labels = <String>['Browse', 'Submit', 'Alerts', 'Feedback'];

    if (_isReviewer) {
      _review ??= ReviewViewModel(widget.di.adminHandler);
      screens.add(ReviewScreen(viewModel: _review!));
      icons.add(Icons.fact_check);
      labels.add('Review');
    }
    if (_isAdmin) {
      _users ??= UsersViewModel(widget.di.adminHandler);
      screens.add(UsersScreen(viewModel: _users!));
      icons.add(Icons.manage_accounts);
      labels.add('Users');
    }

    if (_index >= screens.length) _index = 0;

    return ScoutScaffold(
      currentIndex: _index,
      onIndexChanged: (i) => setState(() => _index = i),
      sidebarItems: [
        for (var i = 0; i < labels.length; i++)
          _sidebarItem(icons[i], labels[i], i),
      ],
      bottomItems: [
        for (var i = 0; i < labels.length; i++)
          BottomNavigationBarItem(
            icon: Icon(icons[i]),
            label: labels[i],
          ),
      ],
      body: IndexedStack(
        index: _index,
        children: screens,
      ),
    );
  }

  Widget _sidebarItem(IconData icon, String label, int index) {
    final isSelected = _index == index;
    return ListTile(
      leading: Icon(
        icon,
        color: isSelected ? AppTheme.primary : AppTheme.textMuted,
      ),
      title: Text(
        label,
        style: TextStyle(
          color: isSelected ? AppTheme.primary : AppTheme.textPrimary,
          fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
        ),
      ),
      onTap: () => setState(() => _index = index),
    );
  }
}
