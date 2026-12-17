import 'package:flutter/material.dart';
import 'package:scoutship/core/di/injection_container.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/features/auth/view/login_screen.dart';
import 'package:scoutship/features/auth/view/otp_screen.dart';
import 'package:scoutship/features/auth/viewmodel/login_view_model.dart';
import 'package:scoutship/features/auth/viewmodel/otp_view_model.dart';
import 'package:scoutship/features/feedback/view/feedback_screen.dart';
import 'package:scoutship/features/feedback/viewmodel/feedback_view_model.dart';
import 'package:scoutship/features/interests/view/interests_screen.dart';
import 'package:scoutship/home/home_screen.dart';

void main() {
  final di = InjectionContainer();
  runApp(MyApp(di: di));
}

class MyApp extends StatelessWidget {
  final InjectionContainer di;
  const MyApp({super.key, required this.di});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Scoutship',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: FutureBuilder<bool>(
        future: di.sessionStore.isLoggedIn,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              body: Center(
                child: CircularProgressIndicator(
                  color: AppTheme.primary,
                ),
              ),
            );
          }
          if (snapshot.data == true) {
            return HomeScreen(di: di);
          }
          return LoginScreen(viewModel: LoginViewModel(di.authHandler));
        },
      ),
      routes: {
        '/home': (context) => HomeScreen(di: di),
        '/login': (context) =>
            LoginScreen(viewModel: LoginViewModel(di.authHandler)),
        '/otp': (context) => OtpScreen(
              viewModel: OtpViewModel(di.authHandler),
              email: ModalRoute.of(context)?.settings.arguments as String,
            ),
        '/interests': (context) => InterestsScreen(di: di),
        '/feedback': (context) =>
            FeedbackScreen(viewModel: FeedbackViewModel(di.feedbackHandler)),
      },
    );
  }
}
