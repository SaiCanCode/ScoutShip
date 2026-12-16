import 'package:flutter/material.dart';
import 'package:scoutship/core/breakpoints/scout_breakpoints.dart';
import 'package:scoutship/core/theme/app_theme.dart';

/// Standard page header (specification section 7).
///
/// A title in the display style, one line of secondary text beneath and an
/// optional action on the right. The title scales from 26 px on compact to
/// 34 px on expanded. On compact the action moves below the text instead of
/// squeezing the title.
class PageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? action;

  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final compact = ScoutBreakpoints.isCompact(context);

    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: theme.textTheme.displayLarge?.copyWith(
            fontSize: AppTheme.displaySizeForWidth(width),
          ),
        ),
        if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
          const SizedBox(height: AppSpace.s4),
          Text(
            subtitle!,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      ],
    );

    if (action == null) return heading;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (compact || constraints.maxWidth < 520) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading,
              const SizedBox(height: AppSpace.s12),
              action!,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: heading),
            const SizedBox(width: AppSpace.s16),
            action!,
          ],
        );
      },
    );
  }
}
