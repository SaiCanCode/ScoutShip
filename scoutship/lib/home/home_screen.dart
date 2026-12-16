import 'package:flutter/material.dart';
import 'package:scoutship/core/di/injection_container.dart';
import 'package:scoutship/core/widgets/scout_scaffold.dart';
import 'package:scoutship/alerts/view/alerts_screen.dart';
import 'package:scoutship/alerts/viewmodel/alerts_view_model.dart';
import 'package:scoutship/browse/view/browse_screen.dart';
import 'package:scoutship/browse/viewmodel/browse_view_model.dart';
import 'package:scoutship/submit/view/submit_screen.dart';
import 'package:scoutship/submit/viewmodel/submit_view_model.dart';
import 'package:scoutship/features/feedback/view/feedback_screen.dart';
import 'package:scoutship/features/feedback/viewmodel/feedback_view_model.dart';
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
  String _email = '';

  late final BrowseViewModel _browse = BrowseViewModel(widget.di.browseHandler);
  late final SubmitViewModel _submit = SubmitViewModel(widget.di.submitHandler);
  late final AlertsViewModel _alerts = AlertsViewModel(widget.di.alertsHandler);
  late final FeedbackViewModel _feedback =
      FeedbackViewModel(widget.di.feedbackHandler);
  ReviewViewModel? _review;
  UsersViewModel? _users;

  bool get _isReviewer => _role == 'reviewer' || _role == 'admin';
  bool get _isAdmin => _role == 'admin';

  String get _roleLabel => switch (_role) {
    'admin' => 'Admin',
    'reviewer' => 'Reviewer',
    _ => 'Member',
  };

  /// Base tabs are Browse/Submit/Alerts/Feedback, so Review (when present) is
  /// index 4 and Users is index 5.
  int get _reviewTabIndex => _isReviewer ? 4 : -1;

  /// Selecting a tab. The review queue loads once on first build, but a new
  /// submission can arrive while the app is open — so re-fetch whenever the
  /// reviewer opens the Review tab.
  void _selectTab(int index) {
    if (index == _reviewTabIndex) {
      _review?.load();
    }
    setState(() => _index = index);
  }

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
      setState(() {
        _role = me.role;
        _email = me.email;
      });
      if (_isReviewer) {
        _ensureReview(load: true);
      }
    } catch (_) {
      // Role fetch failing must never lock the user out of the base tabs;
      // they simply stay at 'user' until the next login.
    }
  }

  void _ensureReview({bool load = false}) {
    _review ??= ReviewViewModel(widget.di.adminHandler)
      ..addListener(_onReviewChanged);
    if (load) _review!.load();
  }

  void _onReviewChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _logout() async {
    await widget.di.authHandler.logout();
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
  }

  @override
  void dispose() {
    _browse.dispose();
    _submit.dispose();
    _alerts.dispose();
    _feedback.dispose();
    _review?.removeListener(_onReviewChanged);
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
        onIndexChanged: _selectTab,
      ),
      SubmitScreen(
        viewModel: _submit,
        currentIndex: _index,
        onIndexChanged: _selectTab,
      ),
      AlertsScreen(
        viewModel: _alerts,
        currentIndex: _index,
        onIndexChanged: _selectTab,
      ),
      FeedbackScreen(viewModel: _feedback),
    ];

    final destinations = <ScoutDestination>[
      const ScoutDestination(
        index: 0,
        label: 'Browse',
        icon: Icons.search,
      ),
      const ScoutDestination(
        index: 1,
        label: 'Submit',
        icon: Icons.add_circle_outline,
      ),
      const ScoutDestination(
        index: 2,
        label: 'Alerts',
        icon: Icons.notifications_none,
      ),
      const ScoutDestination(
        index: 3,
        label: 'Feedback',
        icon: Icons.chat_bubble_outline,
      ),
    ];

    if (_isReviewer) {
      _ensureReview();
      screens.add(ReviewScreen(viewModel: _review!));
      destinations.add(
        ScoutDestination(
          index: 4,
          label: 'Review',
          icon: Icons.fact_check_outlined,
          badgeCount: _review?.items.length ?? 0,
        ),
      );
    }
    if (_isAdmin) {
      _users ??= UsersViewModel(widget.di.adminHandler);
      screens.add(UsersScreen(viewModel: _users!));
      destinations.add(
        const ScoutDestination(
          index: 5,
          label: 'Users',
          icon: Icons.group_outlined,
        ),
      );
    }

    // Clamp rather than write back to state: if the role changes and a tab
    // disappears, the shell still renders a screen that exists.
    final index = _index < screens.length ? _index : 0;

    // Mobile keeps four tabs: Browse, Alerts, Submit and either the review
    // queue or Feedback. Everything else (Users) lives in the More sheet.
    final mobileTabs = <ScoutDestination>[
      destinations[0],
      destinations[2],
      destinations[1],
      if (_isReviewer) destinations[4] else destinations[3],
    ];

    return ScoutScaffold(
      currentIndex: index,
      onIndexChanged: _selectTab,
      destinations: destinations,
      mobileTabs: mobileTabs,
      userEmail: _email,
      roleLabel: _roleLabel,
      onLogout: _logout,
      body: IndexedStack(
        index: index,
        children: screens,
      ),
    );
  }
}
