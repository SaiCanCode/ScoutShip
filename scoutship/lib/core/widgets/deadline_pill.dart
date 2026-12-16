import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';

/// Deadline pill used on opportunity cards (specification section 3.2).
///
/// 12 / 700, fully rounded. Neutral normally, error tint with error text
/// when seven days or fewer remain. Renders nothing when there is no valid
/// date, which is the graceful fallback for postings whose source record has
/// no deadline.
class DeadlinePill extends StatelessWidget {
  final DateTime? date;

  /// Injectable clock so tests do not depend on the wall clock.
  final DateTime? now;

  const DeadlinePill({super.key, required this.date, this.now});

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static DateTime? parse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw.trim());
  }

  @override
  Widget build(BuildContext context) {
    final value = date;
    if (value == null) return const SizedBox.shrink();

    final today = _dateOnly(now ?? DateTime.now());
    final deadline = _dateOnly(value);
    final days = deadline.difference(today).inDays;

    final (label, background, foreground) = switch (days) {
      < 0 => ('Closed', AppTheme.surfaceMuted, AppTheme.textMuted),
      0 => ('Closes today', AppTheme.errorSurface, AppTheme.error),
      1 => ('Closes tomorrow', AppTheme.errorSurface, AppTheme.error),
      <= 7 => (
          'Closes in $days days',
          AppTheme.errorSurface,
          AppTheme.error,
        ),
      _ => (
          'Closes ${deadline.day} ${_months[deadline.month - 1]}',
          AppTheme.surfaceMuted,
          AppTheme.textSecondary,
        ),
    };

    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.s8,
          vertical: AppSpace.s2,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: foreground.withValues(alpha: 0.18)),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // The label is capped at the width the pill actually has, so a
            // long date at a large text scale ellipsizes instead of
            // overflowing the card it sits in.
            return ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: constraints.maxWidth - AppSpace.s8 * 2,
              ),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTheme.bodyFontFamily,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: foreground,
                  fontFeatures: AppTheme.tabularFigures,
                  height: 1.2,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);
}
