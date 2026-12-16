import 'package:flutter/material.dart';
import 'package:scoutship/core/breakpoints/scout_breakpoints.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/widgets/widgets.dart';
import 'package:scoutship/features/feedback/viewmodel/feedback_view_model.dart';

/// Feedback (specification section 7.5).
///
/// One card, 560 px maximum, left-aligned on desktop. A labelled field
/// limited to 500 characters with a live counter, then a full-width Send
/// button that is disabled until the text is not empty.
class FeedbackScreen extends StatefulWidget {
  final FeedbackViewModel viewModel;

  const FeedbackScreen({super.key, required this.viewModel});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  static const int maxLength = 500;

  final TextEditingController _messageController = TextEditingController();

  FeedbackViewModel get _vm => widget.viewModel;

  @override
  void initState() {
    super.initState();
    _messageController.addListener(_onMessageChanged);
  }

  @override
  void dispose() {
    _messageController
      ..removeListener(_onMessageChanged)
      ..dispose();
    super.dispose();
  }

  /// Keeps the counter in step with the field and keeps the view model's
  /// copy of the message current.
  void _onMessageChanged() {
    _vm.setMessage(_messageController.text);
    setState(() {});
  }

  void _submit() {
    _vm.submit().then((ok) {
      if (!mounted) return;
      if (ok) {
        showScoutToast(context, 'Thank you.', title: 'Feedback sent');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        if (_vm.feedbackId != null) {
          return ResponsivePage(
            maxWidth: 480,
            child: _successView(context),
          );
        }

        return ResponsivePage(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const PageHeader(
                title: 'Feedback',
                subtitle: 'Tell us what is confusing, broken or missing.',
              ),
              const SizedBox(height: AppSpace.s24),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: AppCard(
                  padding: const EdgeInsets.all(AppSpace.s20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ScoutField(
                        label: 'Your feedback',
                        hint: 'What happened, and what did you expect?',
                        controller: _messageController,
                        onChanged: _vm.setMessage,
                        maxLines: 6,
                        minLines: 4,
                        maxLength: maxLength,
                        textInputAction: TextInputAction.newline,
                      ),
                      const SizedBox(height: AppSpace.s8),
                      Text(
                        '${_messageController.text.length} / $maxLength',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppTheme.textSecondary,
                            ),
                      ),
                      if (_vm.error != null) ...[
                        const SizedBox(height: AppSpace.s16),
                        InlineBanner(
                          kind: InlineBannerKind.error,
                          title: 'Could not send feedback',
                          message:
                              'We could not send that. Check your connection and try again.',
                          action: ScoutButton(
                            label: 'Retry',
                            variant: ScoutButtonVariant.outlined,
                            small: true,
                            onPressed: _submit,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpace.s20),
                      ScoutButton(
                        label: 'Send feedback',
                        expand: true,
                        loading: _vm.loading,
                        onPressed: (_vm.message.trim().isEmpty || _vm.loading)
                            ? null
                            : _submit,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.s32),
            ],
          ),
        );
      },
    );
  }

  Widget _successView(BuildContext context) {
    final theme = Theme.of(context);

    return AppCard(
      padding: const EdgeInsets.all(AppSpace.s36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SuccessCheck(),
          const SizedBox(height: AppSpace.s18),
          Text(
            'Thanks, we read every note.',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpace.s8),
          Text(
            'Your feedback goes straight to the team.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpace.s24),
          ScoutButton(
            label: 'Send another',
            variant: ScoutButtonVariant.outlined,
            expand: true,
            onPressed: () {
              _messageController.clear();
              _vm.reset();
            },
          ),
        ],
      ),
    );
  }
}
