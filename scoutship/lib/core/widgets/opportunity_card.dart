import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/theme/opportunity_kind.dart';
import 'package:scoutship/core/widgets/app_card.dart';
import 'package:scoutship/core/widgets/deadline_pill.dart';
import 'package:scoutship/core/widgets/scout_tags.dart';

/// Company-first opportunity card (specification section 7.2).
///
/// Top to bottom, with 20 px padding and 14 px between blocks:
///  1. a 44 px monogram tile, the company name (16 / 700) over the
///     location (13 secondary), and the deadline pill at the right edge;
///  2. the position title (19 / 700) over up to two lines;
///  3. the type tag, then a skill chip for the field, then one skill chip
///     per skill.
class OpportunityCard extends StatelessWidget {
  final String? companyName;
  final String? location;
  final String title;
  final String? opportunityType;
  final String? field;
  final List<String> skillTags;
  final DateTime? deadline;
  final VoidCallback? onTap;

  const OpportunityCard({
    super.key,
    required this.title,
    this.companyName,
    this.location,
    this.opportunityType,
    this.field,
    this.skillTags = const [],
    this.deadline,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kind = opportunityKindFrom(opportunityType);
    final company = (companyName == null || companyName!.trim().isEmpty)
        ? 'Unnamed company'
        : companyName!.trim();
    final initial = company.substring(0, 1).toUpperCase();

    final tags = <Widget>[
      TypeTag(kind: kind),
      if (field != null && field!.trim().isNotEmpty)
        SkillChip(label: fieldLabel(field)),
      for (final skill in skillTags.take(4))
        if (skill.trim().isNotEmpty) SkillChip(label: skill.trim()),
    ];

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpace.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CompanyTile(initial: initial, style: kind.style),
              const SizedBox(width: AppSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      company,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        height: 1.25,
                      ),
                    ),
                    if (location != null && location!.trim().isNotEmpty) ...[
                      const SizedBox(height: AppSpace.s4),
                      Row(
                        children: [
                          const Icon(
                            Icons.place_outlined,
                            size: 14,
                            color: AppTheme.textMuted,
                          ),
                          const SizedBox(width: AppSpace.s4),
                          Flexible(
                            child: Text(
                              location!.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppTheme.textSecondary,
                                height: 1.25,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (deadline != null) ...[
                const SizedBox(width: AppSpace.s8),
                // Flexible so the pill can shrink on a narrow phone
                // instead of pushing the company name off the card.
                Flexible(
                  child: DeadlinePill(date: deadline),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpace.s14),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge,
          ),
          if (tags.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s14),
            Wrap(
              spacing: AppSpace.s8,
              runSpacing: AppSpace.s8,
              children: tags,
            ),
          ],
        ],
      ),
    );
  }
}

class _CompanyTile extends StatelessWidget {
  final String initial;
  final TypeStyle style;

  const _CompanyTile({required this.initial, required this.style});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: style.surface,
        borderRadius: BorderRadius.circular(AppRadius.monogram),
        border: Border.all(color: style.dot.withValues(alpha: 0.20)),
      ),
      child: Text(
        initial,
        style: TextStyle(
          fontFamily: AppTheme.headingFontFamily,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: style.text,
          height: 1,
        ),
      ),
    );
  }
}
