import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/theme/opportunity_kind.dart';

/// Type tag (specification section 3.2).
///
/// 12 / 700, padding 2 by 10, fully rounded, type tint background and type
/// text colour.
class TypeTag extends StatelessWidget {
  final OpportunityKind kind;

  const TypeTag({super.key, required this.kind});

  @override
  Widget build(BuildContext context) {
    final style = kind.style;
    return Semantics(
      label: '${kind.label} opportunity',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.s10,
          vertical: AppSpace.s2,
        ),
        decoration: BoxDecoration(
          color: style.surface,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: style.dot.withValues(alpha: 0.22)),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // The label is capped at the width the tag actually has, so a
            // long type name at a large text scale ellipsizes instead of
            // overflowing the row it sits in.
            final maxLabelWidth = constraints.maxWidth - 7 - AppSpace.s6;

            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: style.dot,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: AppSpace.s6),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth:
                        maxLabelWidth > 0 ? maxLabelWidth : double.infinity,
                  ),
                  child: Text(
                    kind.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppTheme.bodyFontFamily,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                      height: 1.2,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Skill chip (specification section 3.2).
///
/// 12 / 600, padding 2 by 9, radius 8, surfaceMuted background, secondary
/// text.
class SkillChip extends StatelessWidget {
  final String label;

  const SkillChip({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.s9,
        vertical: AppSpace.s2,
      ),
      decoration: BoxDecoration(
        color: AppTheme.surfaceMuted,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: AppTheme.border),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontFamily: AppTheme.bodyFontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppTheme.textSecondary,
          height: 1.2,
        ),
      ),
    );
  }
}
