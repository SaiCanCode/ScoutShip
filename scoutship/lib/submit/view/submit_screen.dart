import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:scoutship/core/breakpoints/scout_breakpoints.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/widgets/widgets.dart';
import 'package:scoutship/submit/viewmodel/submit_view_model.dart';

/// Submit (specification section 7.3).
///
/// Two columns on wide screens: the form (1.2 parts) and the "What happens
/// next" panel (1 part), with a 20 px gap. On phones the form comes first
/// and the panel follows underneath.
class SubmitScreen extends StatefulWidget {
  final SubmitViewModel viewModel;
  final int currentIndex;
  final ValueChanged<int> onIndexChanged;

  const SubmitScreen({
    super.key,
    required this.viewModel,
    required this.currentIndex,
    required this.onIndexChanged,
  });

  @override
  State<SubmitScreen> createState() => _SubmitScreenState();
}

class _SubmitScreenState extends State<SubmitScreen> {
  final TextEditingController _textController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  @override
  void dispose() {
    _textController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  bool get _hasContent =>
      _textController.text.trim().isNotEmpty || widget.viewModel.image != null;

  Future<void> _submit() async {
    await widget.viewModel.submit();
    if (!mounted) return;
    if (widget.viewModel.submitted) {
      final id = widget.viewModel.submissionId;
      showScoutToast(
        context,
        'Reference #$id is with a reviewer.',
        title: 'Submission received',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final vm = widget.viewModel;

    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        if (vm.submitted) {
          return ResponsivePage(
            maxWidth: 520,
            child: _successView(theme, vm),
          );
        }

        return ResponsivePage(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageHeader(
                title: 'Submit',
                subtitle:
                    'Saw something worth sharing? Add a description, a screenshot, or both.',
              ),
              const SizedBox(height: AppSpace.s24),
              LayoutBuilder(
                builder: (context, constraints) {
                  // The two-column split needs room for both panels. Below
                  // 760 px of content width the form stacks above the
                  // "What happens next" panel.
                  final twoColumns = constraints.maxWidth >= 760;
                  final form = _formCard(theme, vm);
                  final panel = _nextStepsCard(theme);

                  if (!twoColumns) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        form,
                        const SizedBox(height: AppSpace.s20),
                        panel,
                      ],
                    );
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 6, child: form),
                      const SizedBox(width: AppSpace.s20),
                      Expanded(flex: 5, child: panel),
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpace.s32),
            ],
          ),
        );
      },
    );
  }

  // ---------- Form card ----------

  Widget _formCard(ThemeData theme, SubmitViewModel vm) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpace.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. Description.
          ScoutField(
            label: 'What did you see?',
            hint: 'Role, company, deadline, where to apply…',
            controller: _textController,
            onChanged: vm.setText,
            maxLines: 6,
            minLines: 4,
            textInputAction: TextInputAction.newline,
            helper:
                'Text alone is fine, and often faster than a blurry screenshot.',
          ),
          const SizedBox(height: AppSpace.s20),

          // 2. Screenshot.
          Row(
            children: [
              Text(
                'Screenshot',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(width: AppSpace.s6),
              Text(
                '(optional)',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s8),
          _screenshotArea(theme, vm),
          const SizedBox(height: AppSpace.s20),

          // 3. Note for the reviewer.
          ScoutField(
            label: 'Note for the reviewer',
            hint: 'Optional',
            controller: _noteController,
            onChanged: vm.setNote,
          ),

          if (vm.error != null) ...[
            const SizedBox(height: AppSpace.s16),
            InlineBanner(
              kind: InlineBannerKind.error,
              title: 'Could not submit',
              message: vm.error!,
            ),
          ],

          const SizedBox(height: AppSpace.s20),

          // 4. Primary full-width button.
          ScoutButton(
            label: vm.loading ? 'Submitting…' : 'Submit for review',
            expand: true,
            loading: vm.loading,
            onPressed: _hasContent && !vm.loading ? _submit : null,
          ),
        ],
      ),
    );
  }

  /// The upload row is one control, not a frame wrapped around a button:
  /// tapping anywhere chooses (or replaces) the image. A 1.5 px dashed
  /// border, radius 12 and 14 px padding when empty; solid green once a
  /// file is chosen. No inner button, because two tap targets for one
  /// action is the thing the specification forbids everywhere else.
  Widget _screenshotArea(ThemeData theme, SubmitViewModel vm) {
    final chosen = vm.image != null;
    final fileName = vm.image?.name ?? '';
    final VoidCallback? onTap = vm.loading ? null : vm.pickImage;

    final content = ConstrainedBox(
      // 60 px total: 14 px padding either side plus a 32 px content band.
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s14),
        child: Row(
          children: [
            Icon(
              chosen ? Icons.check_circle : Icons.cloud_upload_outlined,
              color: chosen ? AppTheme.success : AppTheme.textMuted,
              size: 20,
            ),
            const SizedBox(width: AppSpace.s10),
            Expanded(
              child: Text(
                chosen ? fileName : 'Choose an image, PNG or JPG up to 5 MB',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: chosen ? AppTheme.success : AppTheme.textSecondary,
                  fontWeight: chosen ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
            // The empty state keeps its full sentence; only a chosen file
            // needs the "Replace" hint, because the filename alone does not
            // say the row can be tapped again.
            if (chosen) ...[
              const SizedBox(width: AppSpace.s8),
              Text(
                'Replace',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.success,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );

    final tappable = Material(
      color: chosen ? AppTheme.successSurface : AppTheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.control),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        hoverColor: AppTheme.primaryLight,
        focusColor: AppTheme.primaryLight,
        child: content,
      ),
    );

    final bordered = chosen
        ? DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: AppTheme.success, width: 1.5),
            ),
            child: tappable,
          )
        : DashedBorderBox(
            color: AppTheme.border,
            radius: AppRadius.control,
            strokeWidth: 1.5,
            child: tappable,
          );

    // One announcement for one control. Without excludeSemantics the icon,
    // the label and the hint are read as three separate nodes, and the
    // onTap here also lets a screen reader activate the row.
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: chosen
          ? '$fileName selected. Activate to replace the image.'
          : 'Choose an image, PNG or JPG up to 5 MB',
      onTap: onTap,
      child: bordered,
    );
  }

  // ---------- "What happens next" card ----------

  Widget _nextStepsCard(ThemeData theme) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpace.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'What happens next',
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpace.s16),
          _step(theme, 1, 'Reviewer checks it', 'A person verifies the details.'),
          const SizedBox(height: AppSpace.s16),
          _step(theme, 2, 'It goes live', 'Approved posts appear in Browse.'),
          const SizedBox(height: AppSpace.s16),
          _step(
            theme,
            3,
            'Alerts fire',
            'Matching saved searches get an email.',
          ),
        ],
      ),
    );
  }

  Widget _step(ThemeData theme, int number, String title, String desc) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: const BoxDecoration(
            color: AppTheme.primaryLight,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            '$number',
            style: theme.textTheme.labelLarge?.copyWith(
              fontFamily: AppTheme.headingFontFamily,
              color: AppTheme.primaryOnLight,
              fontWeight: FontWeight.w700,
              height: 1,
            ),
          ),
        ),
        const SizedBox(width: AppSpace.s12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpace.s4),
              Text(
                desc,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------- Success state ----------

  Widget _successView(ThemeData theme, SubmitViewModel vm) {
    final reference = vm.submissionId?.toString() ?? '—';

    return AppCard(
      padding: const EdgeInsets.all(AppSpace.s36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SuccessCheck(),
          const SizedBox(height: AppSpace.s18),
          Text(
            'Submission received',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpace.s12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Reference #$reference',
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontFamily: 'monospace',
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(width: AppSpace.s4),
              IconButton(
                onPressed: vm.submissionId != null
                    ? () => _copyReference(context, reference)
                    : null,
                icon: const Icon(Icons.copy, size: 18),
                tooltip: 'Copy reference',
                constraints: const BoxConstraints(
                  minWidth: AppSize.tapTarget,
                  minHeight: AppSize.tapTarget,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s20),
          const InlineBanner(
            kind: InlineBannerKind.info,
            title: 'A reviewer will check it',
            message:
                'A reviewer will check it, usually within a day. Once approved it appears in Browse and matching alerts.',
          ),
          const SizedBox(height: AppSpace.s24),
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = ScoutBreakpoints.isCompact(context);
              final submitAnother = ScoutButton(
                label: 'Submit another',
                variant: ScoutButtonVariant.outlined,
                expand: true,
                onPressed: () {
                  _textController.clear();
                  _noteController.clear();
                  vm.startAnother();
                },
              );
              final browse = ScoutButton(
                label: 'Browse opportunities',
                expand: true,
                onPressed: () => widget.onIndexChanged(0),
              );

              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    submitAnother,
                    const SizedBox(height: AppSpace.s10),
                    browse,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: submitAnother),
                  const SizedBox(width: AppSpace.s12),
                  Expanded(child: browse),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  void _copyReference(BuildContext context, String ref) {
    // Copy to clipboard is web-safe via Clipboard.
    Clipboard.setData(ClipboardData(text: ref));
    showScoutToast(
      context,
      null,
      title: 'Reference copied',
      kind: ScoutToastKind.info,
    );
  }
}
