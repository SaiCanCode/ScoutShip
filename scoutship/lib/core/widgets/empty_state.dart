import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/widgets/dashed_border.dart';

/// Shared empty state (specification section 3.6).
///
/// A dashed 1 px border box, radius 18, centred, 56 px padding. A 56 px
/// primaryLight icon tile, a 20 px heading, one sentence and up to two
/// buttons.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? primaryAction;
  final Widget? secondaryAction;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.primaryAction,
    this.secondaryAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: DashedBorderBox(
          color: AppTheme.border,
          radius: AppRadius.card,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpace.s56),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(AppRadius.card),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: AppTheme.primaryLight,
                    borderRadius: BorderRadius.circular(AppRadius.card),
                  ),
                  child: Icon(icon, size: 26, color: AppTheme.primaryOnLight),
                ),
                const SizedBox(height: AppSpace.s20),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpace.s8),
                ConstrainedBox(
                  // The specification asks for short lines in an empty
                  // state, so the sentence is held to about 34 characters
                  // per line instead of spanning the whole box.
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: Text(
                    message,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
                if (primaryAction != null || secondaryAction != null) ...[
                  const SizedBox(height: AppSpace.s24),
                  Wrap(
                    spacing: AppSpace.s10,
                    runSpacing: AppSpace.s10,
                    alignment: WrapAlignment.center,
                    children: [
                      if (primaryAction != null) primaryAction!,
                      if (secondaryAction != null) secondaryAction!,
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
