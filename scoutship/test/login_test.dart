import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutship/features/auth/data/auth_handler.dart';
import 'package:scoutship/features/auth/view/login_screen.dart';
import 'package:scoutship/features/auth/viewmodel/login_view_model.dart';

class _FakeAuthHandler implements AuthHandler {
  _FakeAuthHandler({this.failWith});

  final Object? failWith;

  @override
  Future<void> login(String email) async {
    if (failWith != null) throw failWith!;
  }

  @override
  Future<bool> isLoggedIn() async => false;
}

Widget _app(AuthHandler handler) {
  return MaterialApp(
    home: LoginScreen(viewModel: LoginViewModel(handler)),
    routes: {
      '/home': (_) => const Scaffold(body: Text('HOME_SCREEN')),
    },
  );
}

void main() {
  testWidgets('successful login navigates to home', (tester) async {
    await tester.pumpWidget(_app(_FakeAuthHandler()));

    await tester.enterText(find.byType(TextField), 'someone@example.com');
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();

    expect(find.text('HOME_SCREEN'), findsOneWidget);
  });

  testWidgets('invalid email shows an error and stays on login',
      (tester) async {
    await tester.pumpWidget(_app(_FakeAuthHandler()));

    await tester.enterText(find.byType(TextField), 'not-an-email');
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();

    expect(find.text('Please enter a valid email address (e.g., you@example.com).'), findsOneWidget);
    expect(find.text('HOME_SCREEN'), findsNothing);
  });

  testWidgets('connection failure shows a readable error', (tester) async {
    await tester.pumpWidget(_app(_FakeAuthHandler(
      failWith: DioException(
        requestOptions: RequestOptions(path: '/auth/login'),
        type: DioExceptionType.connectionError,
      ),
    )));

    await tester.enterText(find.byType(TextField), 'someone@example.com');
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Cannot reach the server'),
      findsOneWidget,
    );
    expect(find.text('HOME_SCREEN'), findsNothing);
  });
}
