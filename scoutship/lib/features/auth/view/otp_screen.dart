import 'package:flutter/material.dart';
import 'package:scoutship/core/breakpoints/scout_breakpoints.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/widgets/brand_mark.dart';
import 'package:scoutship/core/widgets/scout_button.dart';
import 'package:scoutship/core/widgets/scout_field.dart';
import 'package:scoutship/core/widgets/scout_toast.dart';
import 'package:scoutship/features/auth/viewmodel/otp_view_model.dart';

/// OTP entry: 6-character code verification (specification section 7.2).
///
/// A 420 px column centred on the screen: the logo mark and name, the
/// headline, a line showing the email the code was sent to, the 6-character
/// code field, and a full-width "Continue" button. A "Resend code" text
/// link sits below the button.
///
/// Enter submits. Invalid input shows the error under the field and keeps
/// focus there. While verifying the button reads "Signing in…" and is
/// disabled. On success the screen navigates to the home shell.
class OtpScreen extends StatefulWidget {
  final OtpViewModel viewModel;
  final String email;

  const OtpScreen({super.key, required this.viewModel, required this.email});

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final TextEditingController _codeController = TextEditingController();
  final FocusNode _codeFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.viewModel.setEmail(widget.email);
  }

  @override
  void dispose() {
    _codeController.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final ok = await widget.viewModel.verify();
    if (!mounted) return;
    if (!ok) {
      _codeFocus.requestFocus();
      return;
    }
    showScoutToast(
      context,
      'Signed in as ${widget.email}',
      title: 'Welcome back',
    );
    Navigator.of(context).pushReplacementNamed('/home');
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
                            'Enter your code',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.displayLarge?.copyWith(
                              fontSize: AppTheme.displaySizeForWidth(width),
                            ),
                          ),
                          const SizedBox(height: AppSpace.s20),

                          // 3. One line showing where the code was sent.
                          Text(
                            'A code was sent to ${widget.email}. '
                            'It expires in 15 minutes.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          const SizedBox(height: AppSpace.s28),

                          // 4. Code field — 6 characters max, auto-uppercase.
                          ScoutField(
                            label: 'Code',
                            hint: '9K4JV2',
                            controller: _codeController,
                            focusNode: _codeFocus,
                            keyboardType: TextInputType.text,
                            textInputAction: TextInputAction.done,
                            autofillHints: const [AutofillHints.oneTimeCode],
                            error: error,
                            enabled: !widget.viewModel.loading,
                            maxLength: 6,
                            onChanged: widget.viewModel.setCode,
                            onSubmitted: (_) => _submit(),
                          ),

                          const SizedBox(height: AppSpace.s24),

                          // 5. Primary full-width button.
                          ScoutButton(
                            label: widget.viewModel.loading
                                ? 'Signing in…'
                                : 'Continue',
                            expand: true,
                            loading: widget.viewModel.loading,
                            onPressed:
                                widget.viewModel.loading ? null : _submit,
                          ),

                          const SizedBox(height: AppSpace.s16),

                          // 6. Resend link.
                          TextButton(
                            onPressed: widget.viewModel.loading
                                ? null
                                : () {
                                    Navigator.of(context).pop();
                                  },
                            child: const Text("Didn't receive a code?"),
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
