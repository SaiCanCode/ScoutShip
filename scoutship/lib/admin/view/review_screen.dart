import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:scoutship/admin/model/admin_models.dart';
import 'package:scoutship/admin/viewmodel/review_view_model.dart';
import 'package:scoutship/core/breakpoints/scout_breakpoints.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/theme/opportunity_kind.dart';
import 'package:scoutship/core/widgets/widgets.dart';

/// The opportunity types a reviewer can assign.
const List<String> kReviewTypes = [
  'internship',
  'graduate_trainee',
  'full_time',
  'scholarship',
];

/// The fields a reviewer can assign.
const List<String> kReviewFields = [
  'software_engineering',
  'mobile_development',
  'data_ai',
  'agriculture',
  'oil_gas',
  'finance',
  'marketing',
  'other',
];

/// Review queue (specification section 7.6).
///
/// One card per submission in a grid that goes to two columns once the
/// content reaches 300 px per card. Each card shows the screenshot on a
/// 168 px canvas, the extracted details, the submitter and how long ago it
/// arrived.
///
/// The primary action is "Approve" — the longer "Review & approve" label
/// wraps on a 390 px phone. Pressing it opens the adaptive approve dialog
/// where the reviewer can correct the title, company and location before
/// publishing.
class ReviewScreen extends StatelessWidget {
  final ReviewViewModel viewModel;

  const ReviewScreen({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final pending = viewModel.items.length;

        return ResponsivePage(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageHeader(
                title: 'Review queue',
                subtitle: pending == 0
                    ? 'Everything is reviewed.'
                    : '$pending pending, oldest first.',
                action: ScoutButton(
                  label: 'Refresh',
                  icon: Icons.schedule,
                  variant: ScoutButtonVariant.outlined,
                  small: true,
                  onPressed: viewModel.loading ? null : () => _refresh(context),
                ),
              ),
              const SizedBox(height: AppSpace.s24),
              if (viewModel.error != null) ...[
                InlineBanner(
                  kind: InlineBannerKind.error,
                  title: 'Something went wrong',
                  message: viewModel.error!,
                  action: ScoutButton(
                    label: 'Retry',
                    variant: ScoutButtonVariant.outlined,
                    small: true,
                    onPressed: viewModel.load,
                  ),
                ),
                const SizedBox(height: AppSpace.s24),
              ],
              if (viewModel.loading && viewModel.items.isEmpty)
                const _ReviewSkeleton()
              else if (viewModel.items.isEmpty)
                const EmptyState(
                  icon: Icons.check_circle_outline,
                  title: 'Queue is clear',
                  message:
                      'New submissions appear here as soon as someone sends them.',
                )
              else
                _grid(context),
              const SizedBox(height: AppSpace.s32),
            ],
          ),
        );
      },
    );
  }

  /// Reloads the queue and confirms what is left, so the reviewer is not
  /// left wondering whether the tap did anything.
  Future<void> _refresh(BuildContext context) async {
    await viewModel.load();
    if (!context.mounted) return;
    final pending = viewModel.items.length;
    showScoutToast(
      context,
      '${pending == 1 ? '1 submission' : '$pending submissions'}.',
      title: 'Queue refreshed',
    );
  }

  Widget _grid(BuildContext context) {
    return ResponsiveGrid(
      minColumnWidth: ScoutBreakpoints.reviewCardMinWidth,
      gap: AppSpace.s16,
      children: [
        for (final submission in viewModel.items)
          _SubmissionCard(
            submission: submission,
            viewModel: viewModel,
          ),
      ],
    );
  }
}

/// One submission in the queue.
class _SubmissionCard extends StatefulWidget {
  final AdminSubmission submission;
  final ReviewViewModel viewModel;

  const _SubmissionCard({
    required this.submission,
    required this.viewModel,
  });

  @override
  State<_SubmissionCard> createState() => _SubmissionCardState();
}

class _SubmissionCardState extends State<_SubmissionCard> {
  late final Future<Uint8List?> _image;

  @override
  void initState() {
    super.initState();
    _image = widget.viewModel.image(widget.submission.id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final submission = widget.submission;

    return AppCard(
      padding: EdgeInsets.zero,
      clip: true,
      hoverLift: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. Screenshot on a 168 px canvas.
          _ScreenshotCanvas(future: _image),

          // 2. The details.
          Padding(
            padding: const EdgeInsets.all(AppSpace.s16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_hasDetails(submission)) ...[
                  Text(
                    submission.company!.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  if (submission.location?.trim().isNotEmpty == true) ...[
                    const SizedBox(height: AppSpace.s2),
                    Row(
                      children: [
                        const Icon(
                          Icons.place_outlined,
                          size: 14,
                          color: AppTheme.textSecondary,
                        ),
                        const SizedBox(width: AppSpace.s4),
                        Expanded(
                          child: Text(
                            submission.location!.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: AppSpace.s8),
                  Text(
                    submission.title!.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpace.s8),
                  Wrap(
                    spacing: AppSpace.s8,
                    runSpacing: AppSpace.s6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      TypeTag(
                        kind: opportunityKindFrom(submission.opportunityType),
                      ),
                      if (fieldLabel(submission.field).isNotEmpty)
                        SkillChip(label: fieldLabel(submission.field)),
                    ],
                  ),
                ] else
                  const _NoDetails(),
                if (submission.note?.trim().isNotEmpty == true) ...[
                  const SizedBox(height: AppSpace.s8),
                  Text(
                    '“${submission.note!.trim()}”',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textSecondary,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpace.s8),
                _Meta(submission: submission),
              ],
            ),
          ),

          // 3. Actions, flush with the card edges.
          Container(
            padding: const EdgeInsets.all(AppSpace.s16),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppTheme.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: ScoutButton(
                    label: 'Reject',
                    variant: ScoutButtonVariant.destructiveOutlined,
                    onPressed: widget.viewModel.loading
                        ? null
                        : () => _openRejectDialog(context),
                  ),
                ),
                const SizedBox(width: AppSpace.s10),
                Expanded(
                  child: ScoutButton(
                    label: 'Approve',
                    onPressed: widget.viewModel.loading
                        ? null
                        : () => _openApproveDialog(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// True when the extractor found a company and a title.
  ///
  /// The raw text is never promoted to a title — if the pipeline could not
  /// find one, the card says so and the reviewer types it while approving.
  static bool _hasDetails(AdminSubmission submission) =>
      submission.company?.trim().isNotEmpty == true &&
      submission.title?.trim().isNotEmpty == true;

  Future<void> _openApproveDialog(BuildContext context) async {
    final submission = widget.submission;

    final result = await showScoutAdaptiveDialog<_ApproveResult>(
      context,
      title: 'Approve and publish',
      subtitle: 'This goes live for everyone. Check the details first.',
      builder: (dialogContext) {
        return _ApproveForm(
          submission: submission,
          types: kReviewTypes,
          fields: kReviewFields,
        );
      },
    );

    if (result == null || !context.mounted) return;

    final ok = await widget.viewModel.approve(
      submission.id,
      title: result.title,
      company: result.company,
      location: result.location,
      field: result.field,
      opportunityType: result.opportunityType,
    );
    if (!ok || !context.mounted) return;

    showScoutToast(
      context,
      '“${result.title}” is now live in Browse.',
      title: 'Published',
    );
  }

  Future<void> _openRejectDialog(BuildContext context) async {
    final submission = widget.submission;
    final what = _hasDetails(submission)
        ? '${submission.title!.trim()} from '
            '${submission.submittedByEmail ?? 'an anonymous submitter'}'
        : 'Submission #${submission.id}';

    final confirmed = await showConfirmDialog(
      context,
      title: 'Reject submission #${submission.id}?',
      message: '$what will be marked rejected.',
      confirmLabel: 'Reject',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;

    final ok = await widget.viewModel.reject(submission.id);
    if (!ok || !context.mounted) return;

    showScoutToast(
      context,
      null,
      title: 'Submission #${submission.id} rejected',
      kind: ScoutToastKind.error,
    );
  }
}

/// The line under the details: who sent it, when, and its reference.
class _Meta extends StatelessWidget {
  final AdminSubmission submission;

  const _Meta({required this.submission});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final relative = submission.relativeTime;
    final base = theme.textTheme.bodySmall?.copyWith(
      color: AppTheme.textSecondary,
    );

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          submission.submittedByEmail ?? 'Anonymous',
          style: base,
        ),
        if (relative.isNotEmpty) ...[
          Text(' · ', style: base),
          Text(relative, style: base),
        ],
        Text(' · ', style: base),
        Text(
          '#${submission.id}',
          style: AppTheme.referenceId.copyWith(color: AppTheme.textSecondary),
        ),
      ],
    );
  }
}

/// Shown in place of the company, title and tags when the extractor found
/// nothing usable.
class _NoDetails extends StatelessWidget {
  const _NoDetails();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'No details extracted',
          style: theme.textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpace.s6),
        Container(
          padding: const EdgeInsets.all(AppSpace.s10),
          decoration: BoxDecoration(
            color: AppTheme.warningSurface,
            borderRadius: BorderRadius.circular(AppRadius.chip),
          ),
          child: Text(
            'Read the screenshot and type the title when you approve.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppTheme.warning,
            ),
          ),
        ),
      ],
    );
  }
}

/// The 168 px screenshot canvas (specification 7.6).
///
/// A surfaceMuted block with 14 px padding and a 6 px radius. The image is
/// centred and contained so a tall screenshot is not cropped. Tapping opens
/// it full screen with pinch zoom. A submission without an image, or one
/// whose image fails to load, says so instead of showing an empty hole.
class _ScreenshotCanvas extends StatelessWidget {
  final Future<Uint8List?> future;

  const _ScreenshotCanvas({required this.future});

  static const double height = 168;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      color: AppTheme.surfaceMuted,
      padding: const EdgeInsets.all(AppSpace.s14),
      child: FutureBuilder<Uint8List?>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const SkeletonBox(width: double.infinity, height: height);
          }

          final bytes = snapshot.data;
          if (bytes == null) {
            return const _ScreenshotUnavailable();
          }

          return Semantics(
            button: true,
            label: 'Open screenshot',
            excludeSemantics: true,
            child: InkWell(
              onTap: () => _openViewer(context, bytes),
              borderRadius: BorderRadius.circular(AppRadius.chip),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.chip),
                child: Image.memory(
                  bytes,
                  fit: BoxFit.contain,
                  width: double.infinity,
                  errorBuilder: (context, error, stack) =>
                      const _ScreenshotUnavailable(),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Shows the screenshot full screen so the reviewer can pinch to read it.
  Future<void> _openViewer(BuildContext context, Uint8List bytes) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.88),
      builder: (dialogContext) {
        return Dialog.fullscreen(
          backgroundColor: Colors.transparent,
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => Navigator.of(dialogContext).pop(),
                  child: InteractiveViewer(
                    maxScale: 6,
                    child: Center(
                      child: Image.memory(bytes, fit: BoxFit.contain),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: AppSpace.s12,
                right: AppSpace.s12,
                child: SafeArea(
                  child: IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black.withValues(alpha: 0.55),
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.close),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// What the canvas shows when there is no image to read.
class _ScreenshotUnavailable extends StatelessWidget {
  const _ScreenshotUnavailable();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(
          Icons.broken_image_outlined,
          size: 28,
          color: AppTheme.textMuted,
        ),
        const SizedBox(height: AppSpace.s8),
        Text(
          'Screenshot unavailable',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppTheme.textMuted,
              ),
        ),
      ],
    );
  }
}

/// The values the reviewer chose in the approve dialog.
class _ApproveResult {
  final String? title;
  final String? company;
  final String? location;
  final String? field;
  final String? opportunityType;

  const _ApproveResult({
    this.title,
    this.company,
    this.location,
    this.field,
    this.opportunityType,
  });
}

/// The approve form. Title is required — without one the posting cannot be
/// built. Company and location are optional corrections.
class _ApproveForm extends StatefulWidget {
  final AdminSubmission submission;
  final List<String> types;
  final List<String> fields;

  const _ApproveForm({
    required this.submission,
    required this.types,
    required this.fields,
  });

  @override
  State<_ApproveForm> createState() => _ApproveFormState();
}

class _ApproveFormState extends State<_ApproveForm> {
  late final TextEditingController _titleController = TextEditingController(
    text: widget.submission.title ?? '',
  );
  late final TextEditingController _companyController = TextEditingController(
    text: widget.submission.company ?? '',
  );
  late final TextEditingController _locationController = TextEditingController(
    text: widget.submission.location ?? '',
  );

  String? _type;
  String? _field;
  String? _titleError;

  @override
  void initState() {
    super.initState();
    _type = widget.submission.opportunityType;
    _field = widget.submission.field;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _companyController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(
        () => _titleError = 'A title is required before publishing.',
      );
      return;
    }
    Navigator.of(context).pop(
      _ApproveResult(
        title: title,
        company: _companyController.text.trim().isEmpty
            ? null
            : _companyController.text.trim(),
        location: _locationController.text.trim().isEmpty
            ? null
            : _locationController.text.trim(),
        field: _field,
        opportunityType: _type,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ScoutField(
          label: 'Title',
          hint: 'Type the title from the screenshot',
          controller: _titleController,
          error: _titleError,
          autofocus: true,
          textInputAction: TextInputAction.next,
          onChanged: (_) {
            if (_titleError != null) setState(() => _titleError = null);
          },
        ),
        const SizedBox(height: AppSpace.s16),
        ResponsiveFieldRow(
          first: ScoutField(
            label: 'Company',
            hint: 'Optional',
            controller: _companyController,
            textInputAction: TextInputAction.next,
          ),
          second: ScoutField(
            label: 'Location',
            hint: 'Optional',
            controller: _locationController,
            textInputAction: TextInputAction.next,
          ),
        ),
        const SizedBox(height: AppSpace.s16),
        ResponsiveFieldRow(
          first: ScoutDropdownField(
            label: 'Type',
            hint: 'Select a type',
            items: widget.types,
            value: _type,
            itemBuilder: (value) => opportunityKindFrom(value).label,
            onChanged: (value) => setState(() => _type = value),
          ),
          second: ScoutDropdownField(
            label: 'Field',
            hint: 'Select a field',
            items: widget.fields,
            value: _field,
            itemBuilder: fieldLabel,
            onChanged: (value) => setState(() => _field = value),
          ),
        ),
        const SizedBox(height: AppSpace.s20),
        AdaptiveDialogActions(
          cancel: ScoutButton(
            label: 'Cancel',
            variant: ScoutButtonVariant.outlined,
            onPressed: () => Navigator.of(context).pop(),
          ),
          confirm: ScoutButton(
            label: 'Publish',
            onPressed: _submit,
          ),
        ),
      ],
    );
  }
}

/// A placeholder while the queue loads.
class _ReviewSkeleton extends StatelessWidget {
  const _ReviewSkeleton();

  @override
  Widget build(BuildContext context) {
    return ResponsiveGrid(
      minColumnWidth: ScoutBreakpoints.reviewCardMinWidth,
      gap: AppSpace.s16,
      children: const [
        _ReviewCardSkeleton(),
        _ReviewCardSkeleton(),
      ],
    );
  }
}

class _ReviewCardSkeleton extends StatelessWidget {
  const _ReviewCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return const AppCard(
      padding: EdgeInsets.all(AppSpace.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(width: double.infinity, height: 168),
          SizedBox(height: AppSpace.s14),
          SkeletonBox(width: 180, height: 18),
          SizedBox(height: AppSpace.s8),
          SkeletonBox(width: 120, height: 12),
          SizedBox(height: AppSpace.s14),
          SkeletonBox(width: double.infinity, height: 44),
        ],
      ),
    );
  }
}
