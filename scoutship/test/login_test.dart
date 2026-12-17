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
  Future<bool> sendCode(String email) async {
    if (failWith != null) throw failWith!;
    return true;
  }

  @override
  Future<bool> verifyCode(String email, String code) async {
    if (failWith != null) throw failWith!;
    return true;
  }

  @override
  Future<bool> isLoggedIn() async => false;

  @override
  Future<void> logout() async {}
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
  testWidgets('successful send-code navigates to OTP screen',
      (tester) async {
    await tester.pumpWidget(_app(_FakeAuthHandler()));

    await tester.enterText(find.byType(TextField), 'someone@example.com');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your code'), findsOneWidget);
    expect(find.text('HOME_SCREEN'), findsNothing);
  });

  testWidgets('invalid email shows an error and stays on login',
      (tester) async {
    await tester.pumpWidget(_app(_FakeAuthHandler()));

    await tester.enterText(find.byType(TextField), 'not-an-email');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a valid email, like you@example.com.'),
        findsOneWidget);
    expect(find.text('HOME_SCREEN'), findsNothing);
  });

  testWidgets('connection failure shows a readable error', (tester) async {
    await tester.pumpWidget(_app(_FakeAuthHandler(
      failWith: DioException(
        requestOptions: RequestOptions(path: '/auth/send-code'),
        type: DioExceptionType.connectionError,
      ),
    )));

    await tester.enterText(find.byType(TextField), 'someone@example.com');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Cannot reach the server'),
      findsOneWidget,
    );
    expect(find.text('HOME_SCREEN'), findsNothing);
  });

  testWidgets('the screen explains that a code is sent to your inbox',
      (tester) async {
    await tester.pumpWidget(_app(_FakeAuthHandler()));

    expect(
      find.textContaining('one-time code will be sent to your inbox'),
      findsOneWidget,
    );
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Find it before the deadline.'), findsOneWidget);
  });
}
