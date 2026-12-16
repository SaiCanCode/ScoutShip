import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutship/core/di/injection_container.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/widgets/scout_scaffold.dart';
import 'package:scoutship/features/auth/view/login_screen.dart';
import 'package:scoutship/features/auth/viewmodel/login_view_model.dart';
import 'package:scoutship/home/home_screen.dart';

class _FakeHttpAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path;
    if (path == '/me') {
      return _json({
        'id': 1,
        'email': 'you@example.com',
        'role': 'user',
        'can_repost': false,
        'interested_types': <String>[],
        'interested_fields': <String>[],
      });
    }
    if (path == '/postings' || path == '/saved-searches') {
      return _json(<dynamic>[]);
    }
    return _json(<String, dynamic>{});
  }

  @override
  void close({bool force = false}) {}

  ResponseBody _json(Object body) {
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

const _destinations = [
  ScoutDestination(index: 0, label: 'Browse', icon: Icons.search),
  ScoutDestination(index: 1, label: 'Submit', icon: Icons.add_circle_outline),
  ScoutDestination(index: 2, label: 'Alerts', icon: Icons.notifications_none),
  ScoutDestination(index: 3, label: 'Feedback', icon: Icons.chat_bubble_outline),
  ScoutDestination(index: 4, label: 'Review', icon: Icons.fact_check_outlined),
  ScoutDestination(index: 5, label: 'Users', icon: Icons.group_outlined),
];

void _desktop(WidgetTester tester) {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void _mobile(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('desktop sidebar shows the account and calls onLogout', (
    tester,
  ) async {
    _desktop(tester);
    var loggedOut = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ScoutScaffold(
          currentIndex: 0,
          onIndexChanged: (_) {},
          destinations: _destinations,
          mobileTabs: [
            _destinations[0],
            _destinations[2],
            _destinations[1],
            _destinations[3],
          ],
          userEmail: 'you@example.com',
          roleLabel: 'Admin',
          onLogout: () async {
            loggedOut = true;
          },
          body: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('you@example.com'), findsOneWidget);
    expect(find.text('Admin'), findsOneWidget);
    expect(find.text('Log out'), findsOneWidget);

    await tester.tap(find.byKey(const Key('logout_button')));
    await tester.pump();

    expect(loggedOut, isTrue);
  });

  testWidgets('mobile More sheet holds destinations, account and Log out', (
    tester,
  ) async {
    _mobile(tester);
    var loggedOut = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ScoutScaffold(
          currentIndex: 0,
          onIndexChanged: (_) {},
          destinations: _destinations,
          mobileTabs: [
            _destinations[0],
            _destinations[2],
            _destinations[1],
            _destinations[3],
          ],
          userEmail: 'you@example.com',
          roleLabel: 'Admin',
          onLogout: () async {
            loggedOut = true;
          },
          body: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();

    expect(find.text('you@example.com'), findsOneWidget);
    expect(find.text('Review'), findsOneWidget);
    expect(find.text('Users'), findsOneWidget);

    await tester.tap(find.byKey(const Key('logout_button')));
    await tester.pumpAndSettle();

    expect(loggedOut, isTrue);
  });

  testWidgets('logging out of home returns to the login screen', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    _desktop(tester);

    final di = InjectionContainer();
    di.apiClient.dio.httpClientAdapter = _FakeHttpAdapter();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: HomeScreen(di: di),
        routes: {
          '/login': (_) =>
              LoginScreen(viewModel: LoginViewModel(di.authHandler)),
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Browse'), findsNWidgets(2));
    expect(find.text('you@example.com'), findsOneWidget);

    await tester.tap(find.byKey(const Key('logout_button')));
    await tester.pumpAndSettle();

    expect(find.text('Find it before the deadline.'), findsOneWidget);
    expect(find.text('Browse'), findsNothing);
  });
}
