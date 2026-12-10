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

class HomeScreen extends StatefulWidget {
  final InjectionContainer di;

  const HomeScreen({super.key, required this.di});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  late final BrowseViewModel _browse = BrowseViewModel(widget.di.browseHandler);
  late final SubmitViewModel _submit = SubmitViewModel(widget.di.submitHandler);
  late final AlertsViewModel _alerts = AlertsViewModel(widget.di.alertsHandler);

  @override
  void dispose() {
    _browse.dispose();
    _submit.dispose();
    _alerts.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScoutScaffold(
      currentIndex: _index,
      onIndexChanged: (i) => setState(() => _index = i),
      sidebarItems: [
        _sidebarItem(Icons.search, 'Browse', 0),
        _sidebarItem(Icons.add_circle, 'Submit', 1),
        _sidebarItem(Icons.notifications, 'Alerts', 2),
        _sidebarItem(Icons.feedback, 'Feedback', 3),
      ],
      bottomItems: [
        BottomNavigationBarItem(
          icon: Icon(
            _index == 0 ? Icons.search : Icons.search_outlined,
          ),
          label: 'Browse',
        ),
        BottomNavigationBarItem(
          icon: Icon(
            _index == 1 ? Icons.add_circle : Icons.add_circle_outline,
          ),
          label: 'Submit',
        ),
        BottomNavigationBarItem(
          icon: Icon(
            _index == 2 ? Icons.notifications : Icons.notifications_outlined,
          ),
          label: 'Alerts',
        ),
        BottomNavigationBarItem(
          icon: Icon(
            _index == 3 ? Icons.feedback : Icons.feedback_outlined,
          ),
          label: 'Feedback',
        ),
      ],
      body: IndexedStack(
        index: _index,
        children: [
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
        ],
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
