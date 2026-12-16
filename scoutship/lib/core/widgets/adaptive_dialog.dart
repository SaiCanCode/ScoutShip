import 'package:flutter/material.dart';
import 'package:scoutship/core/breakpoints/scout_breakpoints.dart';
import 'package:scoutship/core/theme/app_theme.dart';

/// One adaptive dialog component (specification section 3.7).
///
/// On tablet and desktop it is a centred dialog, 480 px wide (92% of the
/// screen at most), radius 20, padding 24, on a 42% ink backdrop. On phones
/// the same content is a bottom sheet, full width, radius 22 on the top
/// corners, padded by the bottom safe area and the keyboard inset.
///
/// Both forms close with Escape, a tap on the backdrop, or the Cancel button.
class AdaptiveDialog extends StatelessWidget {
  final String? title;
  final String? subtitle;
  final Widget? child;
  final Widget? actions;
  final bool showCloseButton;
  final VoidCallback? onClose;

  const AdaptiveDialog({
    super.key,
    this.title,
    this.subtitle,
    this.child,
    this.actions,
    this.showCloseButton = true,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tier = ScoutBreakpoints.tierOf(context);

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null || showCloseButton)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title != null)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title!,
                        style: theme.textTheme.headlineSmall,
                      ),
                      if (subtitle != null &&
                          subtitle!.trim().isNotEmpty) ...[
                        const SizedBox(height: AppSpace.s8),
                        Text(
                          subtitle!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                )
              else
                const Spacer(),
              if (showCloseButton)
                IconButton(
                  onPressed: onClose ?? () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, size: 20),
                  tooltip: 'Close',
                  constraints: const BoxConstraints(
                    minWidth: AppSize.tapTarget,
                    minHeight: AppSize.tapTarget,
                  ),
                ),
            ],
          ),
        if (child != null) ...[
          if (title != null) const SizedBox(height: AppSpace.s20),
          child!,
        ],
        if (actions != null) ...[
          const SizedBox(height: AppSpace.s20),
          actions!,
        ],
      ],
    );

    if (tier == ScoutTier.compact) {
      return _BottomSheetForm(content: content);
    }

    return Dialog(
      backgroundColor: theme.colorScheme.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(
        horizontal: MediaQuery.sizeOf(context).width * 0.04,
        vertical: AppSpace.s24,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.dialog),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.s24),
          child: content,
        ),
      ),
    );
  }
}

/// The phone form of [AdaptiveDialog]: a bottom sheet with 22 px top
/// corners, padded by the bottom safe area and the keyboard inset.
class _BottomSheetForm extends StatelessWidget {
  final Widget content;

  const _BottomSheetForm({required this.content});

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.s24,
            AppSpace.s20,
            AppSpace.s24,
            AppSpace.s24,
          ),
          child: content,
        ),
      ),
    );
  }
}

/// Shows an [AdaptiveDialog] and returns the result.
///
/// On phones the content is presented as a modal bottom sheet; on tablet and
/// desktop as a centred dialog. Escape and a backdrop tap both close it.
///
/// Named with a `Scout` prefix so it never collides with Flutter's own
/// `showAdaptiveDialog` helper, which Material added for its new dialog
/// layout.
Future<T?> showScoutAdaptiveDialog<T>(
  BuildContext context, {
  String? title,
  String? subtitle,
  required WidgetBuilder builder,
}) {
  final tier = ScoutBreakpoints.tierOf(context);

  if (tier == ScoutTier.compact) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: false,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      barrierColor: AppTheme.textPrimary.withValues(alpha: AppTheme.scrimOpacity),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
      builder: (sheetContext) {
        return AdaptiveDialog(
          title: title,
          subtitle: subtitle,
          onClose: () => Navigator.of(sheetContext).pop(),
          child: Builder(builder: builder),
        );
      },
    );
  }

  return showDialog<T>(
    context: context,
    barrierColor: AppTheme.textPrimary.withValues(alpha: AppTheme.scrimOpacity),
    builder: (dialogContext) {
      return AdaptiveDialog(
        title: title,
        subtitle: subtitle,
        onClose: () => Navigator.of(dialogContext).pop(),
        child: Builder(builder: builder),
      );
    },
  );
}

/// The action row used inside dialogs: right aligned, Cancel outlined first,
/// then the confirming button, with a 10 px gap.
class AdaptiveDialogActions extends StatelessWidget {
  final Widget? cancel;
  final Widget? confirm;

  const AdaptiveDialogActions({
    super.key,
    this.cancel,
    this.confirm,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < ScoutBreakpoints.compactMax;
        final buttons = [
          if (cancel != null) cancel!,
          if (confirm != null) confirm!,
        ];

        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int i = 0; i < buttons.length; i++) ...[
                if (i > 0) const SizedBox(height: AppSpace.s10),
                buttons[i],
              ],
            ],
          );
        }

        return Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            for (int i = 0; i < buttons.length; i++) ...[
              if (i > 0) const SizedBox(width: AppSpace.s10),
              buttons[i],
            ],
          ],
        );
      },
    );
  }
}
