import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutship/admin/data/admin_handler.dart';
import 'package:scoutship/admin/model/admin_models.dart';
import 'package:scoutship/admin/view/review_screen.dart';
import 'package:scoutship/admin/view/users_screen.dart';
import 'package:scoutship/admin/viewmodel/review_view_model.dart';
import 'package:scoutship/admin/viewmodel/users_view_model.dart';
import 'package:scoutship/alerts/data/alerts_handler.dart';
import 'package:scoutship/alerts/view/alerts_screen.dart';
import 'package:scoutship/alerts/viewmodel/alerts_view_model.dart';
import 'package:scoutship/browse/data/browse_handler.dart';
import 'package:scoutship/browse/view/browse_screen.dart';
import 'package:scoutship/browse/viewmodel/browse_view_model.dart';
import 'package:scoutship/core/api/api_client.dart';

import 'package:scoutship/core/widgets/scout_scaffold.dart';
import 'package:scoutship/features/auth/data/auth_handler.dart';
import 'package:scoutship/features/auth/view/login_screen.dart';
import 'package:scoutship/features/auth/viewmodel/login_view_model.dart';
import 'package:scoutship/features/feedback/data/feedback_handler.dart';
import 'package:scoutship/features/feedback/view/feedback_screen.dart';
import 'package:scoutship/features/feedback/viewmodel/feedback_view_model.dart';
import 'package:scoutship/submit/data/submit_handler.dart';
import 'package:scoutship/submit/view/submit_screen.dart';
import 'package:scoutship/submit/viewmodel/submit_view_model.dart';

import 'golden_harness.dart';

/// The golden matrix (specification section 10).
///
/// Every screen is rendered at five viewport widths and two text scales, so
/// a layout regression at any tier — or any text size — fails the build
/// rather than reaching a person on a phone. Screens with an empty state get
/// a second case with no data, so the dashed empty state is covered too.
///
/// The reference images live in `goldens/` and are regenerated with:
///   flutter test test/golden --update-goldens
///
/// They are produced on one pinned platform so the pixel output does not
/// drift between machines.
void main() {
  // The relative time on a review card would otherwise change every hour.
  setUpAll(() {
    AdminSubmission.clock = () => GoldenAdapter.now;
  });
  tearDownAll(() {
    AdminSubmission.clock = DateTime.now;
  });

  group('golden matrix', () {
    for (final screen in _screens) {
      for (final size in GoldenSize.all) {
        for (final scale in kGoldenTextScales) {
          testWidgets(
            '${screen.name} ${size.name} @ ${scale}x',
            (tester) async {
              applyGoldenViewport(
                tester,
                size: size.size,
                textScale: scale,
              );

              final api = goldenApiClient(empty: screen.empty);
              final child = await screen.build(tester, api);

              await tester.pumpWidget(goldenHost(child, scale));
              await settleGolden(tester);

              await expectLater(
                find.byType(MaterialApp),
                matchesGoldenFile(
                  'goldens/${screen.name}_${size.name}_${scale}x.png',
                ),
              );
            },
          );
        }
      }
    }
  });
}

/// One screen in the matrix.
class _ScreenCase {
  /// File-name stem, so images stay stable and readable.
  final String name;

  /// Whether the fake API returns no data, which renders the empty state.
  final bool empty;

  /// Builds the widget. May await: a screen whose data is loaded up front
  /// has to be filled before it is pumped.
  final Future<Widget> Function(WidgetTester tester, ApiClient api) build;

  const _ScreenCase({
    required this.name,
    required this.build,
    this.empty = false,
  });
}

final List<_ScreenCase> _screens = [
  _ScreenCase(
    name: 'login',
    build: (tester, api) async => LoginScreen(
      viewModel: LoginViewModel(_FakeAuthHandler()),
    ),
  ),
  _ScreenCase(
    name: 'browse',
    build: (tester, api) async {
      final viewModel = BrowseViewModel(BrowseHandler(api));
      addTearDown(viewModel.dispose);
      return Scaffold(
        body: BrowseScreen(
          viewModel: viewModel,
          currentIndex: 0,
          onIndexChanged: (_) {},
        ),
      );
    },
  ),
  _ScreenCase(
    name: 'browse_empty',
    empty: true,
    build: (tester, api) async {
      final viewModel = BrowseViewModel(BrowseHandler(api));
      addTearDown(viewModel.dispose);
      return Scaffold(
        body: BrowseScreen(
          viewModel: viewModel,
          currentIndex: 0,
          onIndexChanged: (_) {},
        ),
      );
    },
  ),
  _ScreenCase(
    name: 'submit',
    build: (tester, api) async {
      final viewModel = SubmitViewModel(SubmitHandler(api));
      addTearDown(viewModel.dispose);
      return Scaffold(
        body: SubmitScreen(
          viewModel: viewModel,
          currentIndex: 1,
          onIndexChanged: (_) {},
        ),
      );
    },
  ),
  _ScreenCase(
    name: 'alerts',
    build: (tester, api) async {
      final viewModel = AlertsViewModel(AlertsHandler(api));
      addTearDown(viewModel.dispose);
      return Scaffold(
        body: AlertsScreen(
          viewModel: viewModel,
          currentIndex: 2,
          onIndexChanged: (_) {},
        ),
      );
    },
  ),
  _ScreenCase(
    name: 'alerts_empty',
    empty: true,
    build: (tester, api) async {
      final viewModel = AlertsViewModel(AlertsHandler(api));
      addTearDown(viewModel.dispose);
      return Scaffold(
        body: AlertsScreen(
          viewModel: viewModel,
          currentIndex: 2,
          onIndexChanged: (_) {},
        ),
      );
    },
  ),
  _ScreenCase(
    name: 'feedback',
    build: (tester, api) async {
      final viewModel = FeedbackViewModel(FeedbackHandler(api));
      addTearDown(viewModel.dispose);
      return Scaffold(body: FeedbackScreen(viewModel: viewModel));
    },
  ),
  _ScreenCase(
    name: 'review',
    build: (tester, api) async {
      final viewModel = ReviewViewModel(AdminHandler(api));
      addTearDown(viewModel.dispose);
      // Loaded through runAsync: the request resolves on the real event
      // loop. Awaiting it directly under testWidgets' fake clock stalls
      // forever, because the timers inside dio never fire until a frame
      // advances time.
      //
      // The screenshots are fetched and decoded here too. Each card asks for
      // its image in initState, and that request would otherwise stall the
      // same way, leaving a skeleton in the golden.
      await tester.runAsync(() async {
        await viewModel.load();
        for (final submission in viewModel.items) {
          final bytes = await viewModel.image(submission.id);
          if (bytes != null) await decodeIntoImageCache(bytes);
        }
      });
      return Scaffold(body: ReviewScreen(viewModel: viewModel));
    },
  ),
  _ScreenCase(
    name: 'review_empty',
    empty: true,
    build: (tester, api) async {
      final viewModel = ReviewViewModel(AdminHandler(api));
      addTearDown(viewModel.dispose);
      await tester.runAsync(viewModel.load);
      return Scaffold(body: ReviewScreen(viewModel: viewModel));
    },
  ),
  _ScreenCase(
    name: 'users',
    build: (tester, api) async {
      final viewModel = UsersViewModel(AdminHandler(api));
      addTearDown(viewModel.dispose);
      return Scaffold(body: UsersScreen(viewModel: viewModel));
    },
  ),
  _ScreenCase(
    name: 'shell',
    build: (tester, api) async => ScoutScaffold(
      currentIndex: 0,
      onIndexChanged: (_) {},
      destinations: const [
        ScoutDestination(index: 0, label: 'Browse', icon: Icons.search),
        ScoutDestination(
          index: 1,
          label: 'Submit',
          icon: Icons.add_circle_outline,
        ),
        ScoutDestination(
          index: 2,
          label: 'Alerts',
          icon: Icons.notifications_none,
        ),
        ScoutDestination(
          index: 3,
          label: 'Feedback',
          icon: Icons.chat_bubble_outline,
        ),
        ScoutDestination(
          index: 4,
          label: 'Review',
          icon: Icons.fact_check_outlined,
        ),
      ],
      mobileTabs: const [
        ScoutDestination(index: 0, label: 'Browse', icon: Icons.search),
        ScoutDestination(
          index: 2,
          label: 'Alerts',
          icon: Icons.notifications_none,
        ),
        ScoutDestination(
          index: 1,
          label: 'Submit',
          icon: Icons.add_circle_outline,
        ),
        ScoutDestination(
          index: 4,
          label: 'Review',
          icon: Icons.fact_check_outlined,
        ),
      ],
      userEmail: 'saim@example.com',
      roleLabel: 'Admin',
      onLogout: () async {},
      body: const _ShellBody(),
    ),
  ),
];

/// The placeholder content the shell golden shows behind the navigation.
class _ShellBody extends StatelessWidget {
  const _ShellBody();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(24),
      child: Text('Page content'),
    );
  }
}

/// An auth handler that succeeds, so the login golden shows the form and
/// not an error.
class _FakeAuthHandler implements AuthHandler {
  @override
  Future<bool> sendCode(String email) async => true;

  @override
  Future<bool> verifyCode(String email, String code) async => true;

  @override
  Future<bool> isLoggedIn() async => false;

  @override
  Future<void> logout() async {}
}
