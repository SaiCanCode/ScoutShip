import 'package:flutter/material.dart';
import 'package:scoutship/browse/model/posting.dart';
import 'package:scoutship/browse/viewmodel/browse_view_model.dart';
import 'package:scoutship/core/breakpoints/scout_breakpoints.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/theme/opportunity_kind.dart';
import 'package:scoutship/core/widgets/widgets.dart';

/// Browse (specification section 7.2).
///
/// Top to bottom: the header, the summary strip, the search field, the Type
/// and Field filter groups, the result row with Clear all, and the card grid.
///
/// The grid uses two columns when the content width reaches 640 px and one
/// column on compact. On phones the Type and Field labels sit on their own
/// line above their chips.
class BrowseScreen extends StatefulWidget {
  final BrowseViewModel viewModel;
  final List<String> initialTypes;
  final List<String> initialFields;
  final int currentIndex;
  final ValueChanged<int> onIndexChanged;

  const BrowseScreen({
    super.key,
    required this.viewModel,
    this.initialTypes = const [],
    this.initialFields = const [],
    required this.currentIndex,
    required this.onIndexChanged,
  });

  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<BrowseScreen> {
  static const List<String> _types = [
    'internship',
    'graduate_trainee',
    'full_time',
    'scholarship',
  ];

  static const List<String> _fields = [
    'software_engineering',
    'mobile_development',
    'data_ai',
    'agriculture',
    'oil_gas',
    'finance',
    'marketing',
    'other',
  ];

  final TextEditingController _searchController = TextEditingController();

  BrowseViewModel get _vm => widget.viewModel;

  @override
  void initState() {
    super.initState();
    _vm.seedFilters(
      types: widget.initialTypes,
      fields: widget.initialFields,
    );
    _vm.load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearFilters() {
    _searchController.clear();
    _vm.clearFilters();
    showScoutToast(
      context,
      null,
      title: 'Filters cleared',
      kind: ScoutToastKind.info,
    );
  }

  void _goToSubmit() => widget.onIndexChanged(1);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        return ResponsivePage(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageHeader(
                title: 'Browse',
                subtitle:
                    'Verified opportunities for students and early-career talent in Nigeria.',
              ),
              const SizedBox(height: AppSpace.s18),
              _SummaryStrip(items: _vm.items),
              const SizedBox(height: AppSpace.s18),
              ScoutSearchField(
                controller: _searchController,
                hint: 'Search role, company or skill',
                onChanged: _vm.setQuery,
                onSubmitted: (value) => _vm.setQuery(value, immediate: true),
                onClear: () {
                  _searchController.clear();
                  _vm.setQuery('', immediate: true);
                },
              ),              const SizedBox(height: AppSpace.s24),
              _FilterGroup(
                label: 'Type',
                children: [
                  for (final type in _types)
                    Builder(
                      builder: (context) {
                        final kind = opportunityKindFrom(type);
                        final selected = _vm.type == type;
                        return FilterChipX(
                          label: kind.label,
                          dotColor: kind.style.dot,
                          selected: selected,
                          onTap: () => _vm.setType(selected ? null : type),
                        );
                      },
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.s16),
              _FilterGroup(
                label: 'Field',
                children: [
                  for (final field in _fields)
                    FilterChipX(
                      label: fieldLabel(field),
                      dotColor: fieldDotColor(field),
                      selected: _vm.field == field,
                      onTap: () => _vm.setField(_vm.field == field ? null : field),
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.s24),
              _ResultRow(
                count: _vm.items.length,
                activeFilterCount: _vm.activeFilterCount,
                loading: _vm.isLoading,
                onClear: _clearFilters,
              ),
              const SizedBox(height: AppSpace.s16),
              if (_vm.error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.s16),
                  child: InlineBanner(
                    kind: InlineBannerKind.error,
                    title: 'Could not load opportunities',
                    message:
                        'Check your connection and try again. Nothing you did was lost.',
                    action: ScoutButton(
                      label: 'Retry',
                      variant: ScoutButtonVariant.outlined,
                      small: true,
                      onPressed: _vm.refresh,
                    ),
                  ),
                ),
              _content(),
              const SizedBox(height: AppSpace.s32),
            ],
          ),
        );
      },
    );
  }

  Widget _content() {
    if (_vm.isLoading && _vm.items.isEmpty) {
      return const _SkeletonGrid();
    }

    if (_vm.items.isEmpty) {
      if (_vm.error != null) {
        return const SizedBox(height: AppSpace.s48);
      }
      return _vm.hasFilters
          ? EmptyState(
              icon: Icons.search_off,
              title: 'No matches for these filters',
              message:
                  'Try fewer filters, or tell us about an opportunity we have missed.',
              primaryAction: ScoutButton(
                label: 'Clear all filters',
                onPressed: _clearFilters,
              ),
              secondaryAction: ScoutButton(
                label: 'Submit an opportunity',
                variant: ScoutButtonVariant.outlined,
                onPressed: _goToSubmit,
              ),
            )
          : EmptyState(
              icon: Icons.work_outline,
              title: 'Nothing published yet',
              message:
                  'New opportunities arrive regularly. Check back soon, or share one you have seen.',
              primaryAction: ScoutButton(
                label: 'Submit an opportunity',
                onPressed: _goToSubmit,
              ),
            );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResponsiveGrid(
          minColumnWidth: ScoutBreakpoints.opportunityCardMinWidth,
          gap: ScoutBreakpoints.opportunityGap,
          children: [
            for (final posting in _vm.items)
              OpportunityCard(
                companyName: posting.companyName,
                location: posting.location,
                title: posting.title,
                opportunityType: posting.opportunityType,
                field: posting.field,
                skillTags: posting.skillTags,
                deadline: DeadlinePill.parse(posting.deadline),
              ),
          ],
        ),
        if (_vm.nextCursor != null) ...[
          const SizedBox(height: AppSpace.s24),
          Center(
            child: ScoutButton(
              label: 'Load more',
              variant: ScoutButtonVariant.outlined,
              loading: _vm.isLoading,
              onPressed: _vm.isLoading ? null : _vm.loadMore,
            ),
          ),
        ],
      ],
    );
  }
}

/// The summary strip: primaryLight background, primaryOnLight text, radius
/// 18 and 16 by 20 padding.
class _SummaryStrip extends StatelessWidget {
  final List<Posting> items;

  const _SummaryStrip({required this.items});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final closingSoon = items.where(_closesWithinAWeek).length;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.s20,
        vertical: AppSpace.s16,
      ),
      decoration: BoxDecoration(
        color: AppTheme.primaryLight,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.schedule_outlined,
            size: 24,
            color: AppTheme.primaryOnLight,
          ),
          const SizedBox(width: AppSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${items.length} open ${items.length == 1 ? 'opportunity' : 'opportunities'}',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryOnLight,
                  ),
                ),
                Text(
                  closingSoon == 0
                      ? 'None close within a week yet.'
                      : '$closingSoon close within a week, so check those first.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppTheme.primaryOnLight,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static bool _closesWithinAWeek(Posting posting) {
    final deadline = DeadlinePill.parse(posting.deadline);
    if (deadline == null) return false;
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    final end = DateTime(deadline.year, deadline.month, deadline.day);
    final days = end.difference(start).inDays;
    return days >= 0 && days <= 7;
  }
}

/// A labelled filter group. On compact the label sits on its own line above
/// the chips; on wider screens it sits beside them.
class _FilterGroup extends StatelessWidget {
  final String label;
  final List<Widget> children;

  const _FilterGroup({required this.label, required this.children});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final labelWidget = Text(
      label,
      style: theme.textTheme.bodySmall?.copyWith(
        fontWeight: FontWeight.w600,
        color: AppTheme.textSecondary,
      ),
    );

    final chips = Wrap(
      spacing: AppSpace.s8,
      runSpacing: AppSpace.s8,
      children: children,
    );

    if (ScoutBreakpoints.isCompact(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          labelWidget,
          const SizedBox(height: AppSpace.s8),
          chips,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 48, child: labelWidget),
        const SizedBox(width: AppSpace.s12),
        Expanded(child: chips),
      ],
    );
  }
}

/// The result row: the count on the left, Clear all on the right.
class _ResultRow extends StatelessWidget {
  final int count;
  final int activeFilterCount;
  final bool loading;
  final VoidCallback onClear;

  const _ResultRow({
    required this.count,
    required this.activeFilterCount,
    required this.loading,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      children: [
        Expanded(
          child: Text(
            loading
                ? 'Loading…'
                : '$count ${count == 1 ? 'opportunity' : 'opportunities'}',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
        ),
        if (activeFilterCount > 0)
          TextButton(
            onPressed: onClear,
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.primaryOnLight,
              minimumSize: const Size(0, AppSize.tapTarget),
              textStyle: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Text('Clear all ($activeFilterCount)'),
          ),
      ],
    );
  }
}

/// Four skeleton cards while the first page loads.
class _SkeletonGrid extends StatelessWidget {
  const _SkeletonGrid();

  @override
  Widget build(BuildContext context) {
    return ResponsiveGrid(
      minColumnWidth: ScoutBreakpoints.twoColumnContentWidth,
      gap: AppSpace.s14,
      children: const [
        _PostingCardSkeleton(),
        _PostingCardSkeleton(),
        _PostingCardSkeleton(),
        _PostingCardSkeleton(),
      ],
    );
  }
}

class _PostingCardSkeleton extends StatelessWidget {
  const _PostingCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return const AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SkeletonBox(width: 44, height: 44),
              SizedBox(width: AppSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 140, height: 14),
                    SizedBox(height: AppSpace.s8),
                    SkeletonBox(width: 90, height: 11),
                  ],
                ),
              ),
              SkeletonBox(width: 84, height: 22),
            ],
          ),
          SizedBox(height: AppSpace.s14),
          SkeletonBox(height: 18),
          SizedBox(height: AppSpace.s8),
          SkeletonBox(width: 210, height: 18),
          SizedBox(height: AppSpace.s14),
          SkeletonBox(width: 170, height: 24),
        ],
      ),
    );
  }
}
