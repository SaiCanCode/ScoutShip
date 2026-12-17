import 'package:flutter/material.dart';
import 'package:scoutship/core/breakpoints/scout_breakpoints.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/theme/opportunity_kind.dart';
import 'package:scoutship/core/widgets/brand_mark.dart';
import 'package:scoutship/core/widgets/scout_button.dart';
import 'package:scoutship/core/widgets/scout_field.dart';
import 'package:scoutship/core/widgets/scout_tags.dart';
import 'package:scoutship/features/auth/view/otp_screen.dart';
import 'package:scoutship/features/auth/viewmodel/login_view_model.dart';
import 'package:scoutship/features/auth/viewmodel/otp_view_model.dart';

/// Login step 1: email entry (specification section 7.1).
///
/// A 420 px column centred on the screen: the logo mark and name, the
/// headline, a wrapping row of the four type tags, one line explaining the
/// code flow, the email field, and a full-width "Send code" button.
///
/// Enter submits. Invalid input shows the error under the field and keeps
/// focus there. While sending the button reads "Sending…" and is disabled.
/// On success the screen navigates to the OTP entry screen.
class LoginScreen extends StatefulWidget {
  final LoginViewModel viewModel;

  const LoginScreen({super.key, required this.viewModel});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _emailController = TextEditingController();
  final FocusNode _emailFocus = FocusNode();

  @override
  void dispose() {
    _emailController.dispose();
    _emailFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final ok = await widget.viewModel.sendCode();
    if (!mounted) return;
    if (!ok) {
      _emailFocus.requestFocus();
      return;
    }
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OtpScreen(
          viewModel: OtpViewModel(widget.viewModel.authHandler),
          email: widget.viewModel.email,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontal = ScoutBreakpoints.isCompact(context)
                ? AppSpace.s16
                : AppSpace.s24;

            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: horizontal,
                vertical: AppSpace.s24,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: ListenableBuilder(
                    listenable: widget.viewModel,
                    builder: (context, _) {
                      final error = widget.viewModel.error;

                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 1. Logo mark and name.
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const BrandMark(size: 30),
                              const SizedBox(width: AppSpace.s10),
                              Text(
                                'Scoutship',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontSize: 19,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpace.s28),

                          // 2. Headline.
                          Text(
                            'Find it before the deadline.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.displayLarge?.copyWith(
                              fontSize: AppTheme.displaySizeForWidth(width),
                            ),
                          ),
                          const SizedBox(height: AppSpace.s20),

                          // 3. The four type tags.
                          Wrap(
                            spacing: AppSpace.s8,
                            runSpacing: AppSpace.s8,
                            alignment: WrapAlignment.center,
                            children: [
                              for (final kind in OpportunityKind.values)
                                if (kind != OpportunityKind.unknown)
                                  TypeTag(kind: kind),
                            ],
                          ),
                          const SizedBox(height: AppSpace.s28),

                          // 4. One line in secondary text explaining the code flow.
                          Text(
                            'A one-time code will be sent to your inbox. '
                            'No password needed.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          const SizedBox(height: AppSpace.s24),

                          // 5. Email field. The error sits directly under
                          // the field, so it is shown once, not repeated in
                          // a banner below.
                          ScoutField(
                            label: 'Email',
                            hint: 'you@example.com',
                            controller: _emailController,
                            focusNode: _emailFocus,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.done,
                            autofillHints: const [AutofillHints.email],
                            error: error,
                            enabled: !widget.viewModel.loading,
                            onChanged: widget.viewModel.setEmail,
                            onSubmitted: (_) => _submit(),
                          ),

                          const SizedBox(height: AppSpace.s24),

                          // 6. Primary full-width button.
                          ScoutButton(
                            label: widget.viewModel.loading
                                ? 'Sending…'
                                : 'Send code',
                            expand: true,
                            loading: widget.viewModel.loading,
                            onPressed:
                                widget.viewModel.loading ? null : _submit,
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
