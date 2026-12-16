import 'package:flutter/material.dart';
import 'package:scoutship/alerts/model/saved_search.dart';
import 'package:scoutship/alerts/viewmodel/alerts_view_model.dart';
import 'package:scoutship/core/breakpoints/scout_breakpoints.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/theme/opportunity_kind.dart';
import 'package:scoutship/core/widgets/widgets.dart';

/// Alerts (specification section 7.4).
///
/// The create form is an inline card above the list, shown when the "New
/// alert" button is pressed. The list is one card whose rows are divided by
/// 1 px borders. On phones the row wraps: the title block takes the first
/// line and the status, switch and delete take the second.
///
/// The copy is honest: email delivery is not wired yet, so the subtitle says
/// so and the row status reads "Alert on" rather than "Emails on".
class AlertsScreen extends StatefulWidget {
  final AlertsViewModel viewModel;
  final int currentIndex;
  final ValueChanged<int> onIndexChanged;

  const AlertsScreen({
    super.key,
    required this.viewModel,
    required this.currentIndex,
    required this.onIndexChanged,
  });

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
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

  final TextEditingController _locationController = TextEditingController();
  String? _selectedType;
  String? _selectedField;
  bool _creating = false;
  bool _duplicate = false;

  @override
  void initState() {
    super.initState();
    widget.viewModel.load();
  }

  @override
  void dispose() {
    _locationController.dispose();
    super.dispose();
  }

  bool get _hasCriterion =>
      _selectedType != null ||
      _selectedField != null ||
      _locationController.text.trim().isNotEmpty;

  /// True when an identical alert already exists.
  bool get _isDuplicate {
    if (!_hasCriterion) return false;
    final location = _locationController.text.trim();
    return widget.viewModel.savedSearches.any((search) {
      final sameType = search.opportunityType == _selectedType;
      final sameField = search.field == _selectedField;
      final sameLocation =
          (search.locationQuery ?? '') == (location.isEmpty ? '' : location);
      return sameType && sameField && sameLocation;
    });
  }

  void _toggleCreate() {
    setState(() {
      _creating = !_creating;
      if (!_creating) {
        _selectedType = null;
        _selectedField = null;
        _locationController.clear();
        _duplicate = false;
      }
    });
  }

  Future<void> _create() async {
    if (!_hasCriterion || _isDuplicate) return;

    final ok = await widget.viewModel.create(
      field: _selectedField,
      opportunityType: _selectedType,
      locationQuery: _locationController.text.trim().isEmpty
          ? null
          : _locationController.text.trim(),
    );
    if (!mounted) return;
    if (!ok) return;

    setState(() {
      _creating = false;
      _selectedType = null;
      _selectedField = null;
      _locationController.clear();
      _duplicate = false;
    });
    showScoutToast(context, null, title: 'Alert created');
  }

  Future<void> _toggleAlert(SavedSearch search) async {
    final paused = _isPaused(search);
    final ok = await widget.viewModel.setPaused(search, !paused);
    if (!mounted) return;
    if (ok) {
      showScoutToast(
        context,
        null,
        title: paused ? 'Alert resumed' : 'Alert paused',
        kind: ScoutToastKind.info,
      );
    }
  }

  Future<void> _deleteAlert(SavedSearch search) async {
    final ok = await widget.viewModel.delete(search.id);
    if (!mounted) return;
    if (!ok) return;
    showScoutToast(
      context,
      null,
      title: 'Alert deleted',
      actionLabel: 'Undo',
      onAction: () async {
        final restored = await widget.viewModel.restore(search.id);
        if (!mounted || !restored) return;
        showScoutToast(
          context,
          null,
          title: 'Alert restored',
          kind: ScoutToastKind.info,
        );
      },
    );
  }

  bool _isPaused(SavedSearch search) =>
      search.frequency.toLowerCase() == 'paused';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final vm = widget.viewModel;

    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        return ResponsivePage(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageHeader(
                title: 'Alerts',
                subtitle: 'Save a search. Email delivery is being set up.',
                action: _creating
                    ? null
                    : ScoutButton(
                        label: 'New alert',
                        icon: Icons.add,
                        onPressed: vm.loading ? null : _toggleCreate,
                      ),
              ),
              const SizedBox(height: AppSpace.s24),

              if (_creating) ...[
                _createForm(theme, vm),
                const SizedBox(height: AppSpace.s24),
              ],

              if (vm.error != null) ...[
                InlineBanner(
                  kind: InlineBannerKind.error,
                  title: 'Could not load alerts',
                  message: vm.error!,
                  action: ScoutButton(
                    label: 'Retry',
                    variant: ScoutButtonVariant.outlined,
                    small: true,
                    onPressed: vm.load,
                  ),
                ),
                const SizedBox(height: AppSpace.s24),
              ],

              if (vm.loading && vm.savedSearches.isEmpty)
                const _AlertSkeleton()
              else if (vm.savedSearches.isEmpty)
                _emptyState(theme)
              else
                _listCard(theme, vm),
              const SizedBox(height: AppSpace.s32),
            ],
          ),
        );
      },
    );
  }

  // -------------------------------------------------------------------------
  // Create form
  // -------------------------------------------------------------------------

  Widget _createForm(ThemeData theme, AlertsViewModel vm) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpace.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'New alert',
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpace.s20),

          // 1. Two-column row: Field and Type. One column on phones.
          ResponsiveFieldRow(
            first: ScoutDropdownField(
              label: 'Field',
              hint: 'Select a field',
              items: _fields,
              value: _selectedField,
              itemBuilder: fieldLabel,
              onChanged: (value) {
                setState(() {
                  _selectedField = value;
                  _duplicate = false;
                });
              },
            ),
            second: ScoutDropdownField(
              label: 'Type',
              hint: 'Select a type',
              items: _types,
              value: _selectedType,
              itemBuilder: (value) =>
                  opportunityKindFrom(value).label,
              onChanged: (value) {
                setState(() {
                  _selectedType = value;
                  _duplicate = false;
                });
              },
            ),
          ),
          const SizedBox(height: AppSpace.s16),

          // 2. Location.
          ScoutField(
            label: 'Location',
            hint: 'Lagos, Abuja, Remote. (optional)',
            controller: _locationController,
            onChanged: (_) {
              setState(() => _duplicate = false);
            },
          ),

          if (_duplicate) ...[
            const SizedBox(height: AppSpace.s12),
            const InlineBanner(
              kind: InlineBannerKind.warning,
              message: 'You already have this alert',
            ),
          ],

          const SizedBox(height: AppSpace.s20),

          // 3. Right-aligned actions.
          LayoutBuilder(
            builder: (context, constraints) {
              final cancel = ScoutButton(
                label: 'Cancel',
                variant: ScoutButtonVariant.outlined,
                onPressed: vm.loading ? null : _toggleCreate,
              );
              final create = ScoutButton(
                label: 'Create alert',
                loading: vm.loading,
                onPressed: (!_hasCriterion || _isDuplicate || vm.loading)
                    ? null
                    : _create,
              );

              if (ScoutBreakpoints.isCompact(context)) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    create,
                    const SizedBox(height: AppSpace.s10),
                    cancel,
                  ],
                );
              }
              return Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  cancel,
                  const SizedBox(width: AppSpace.s10),
                  create,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // List
  // -------------------------------------------------------------------------

  Widget _listCard(ThemeData theme, AlertsViewModel vm) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s20),
      child: Column(
        children: [
          for (int i = 0; i < vm.savedSearches.length; i++) ...[
            if (i > 0)
              const Divider(height: 1, color: AppTheme.border),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.s14),
              child: _alertRow(theme, vm, vm.savedSearches[i]),
            ),
          ],
        ],
      ),
    );
  }

  Widget _alertRow(ThemeData theme, AlertsViewModel vm, SavedSearch search) {
    final paused = _isPaused(search);
    final kind = opportunityKindFrom(search.opportunityType);
    final title = _alertTitle(search);

    final bellTile = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: AppTheme.primaryLight,
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: const Icon(
        Icons.notifications_none,
        color: AppTheme.primaryOnLight,
        size: 22,
      ),
    );

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: AppSpace.s6),
        TypeTag(kind: kind),
      ],
    );

    final statusLabel = Text(
      paused ? 'Paused' : 'Alert on',
      style: theme.textTheme.bodySmall?.copyWith(
        color: AppTheme.textSecondary,
      ),
    );

    final toggle = Semantics(
      toggled: !paused,
      enabled: !vm.loading,
      label: 'Toggle alert',
      // The switch inside carries no name of its own, and excluding its
      // semantics keeps the reader from announcing an unnamed control next
      // to the named one.
      excludeSemantics: true,
      onTap: vm.loading ? null : () => _toggleAlert(search),
      child: Transform.scale(
        scale: 0.86,
        alignment: Alignment.centerLeft,
        child: Switch(
          value: !paused,
          onChanged: vm.loading ? null : (_) => _toggleAlert(search),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
    );

    final delete = IconButton(
      icon: const Icon(
        Icons.delete_outline,
        color: AppTheme.error,
        size: 20,
      ),
      onPressed: vm.loading ? null : () => _deleteAlert(search),
      tooltip: 'Delete alert',
      constraints: const BoxConstraints(
        minWidth: AppSize.tapTarget,
        minHeight: AppSize.tapTarget,
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        // The row wraps on phones: title block first, then the controls.
        if (ScoutBreakpoints.isCompact(context)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  bellTile,
                  const SizedBox(width: AppSpace.s12),
                  Expanded(child: titleBlock),
                ],
              ),
              const SizedBox(height: AppSpace.s12),
              Row(
                children: [
                  statusLabel,
                  const SizedBox(width: AppSpace.s12),
                  toggle,
                  const Spacer(),
                  delete,
                ],
              ),
            ],
          );
        }

        return Row(
          children: [
            bellTile,
            const SizedBox(width: AppSpace.s12),
            Expanded(child: titleBlock),
            const SizedBox(width: AppSpace.s12),
            statusLabel,
            const SizedBox(width: AppSpace.s12),
            toggle,
            const SizedBox(width: AppSpace.s12),
            delete,
          ],
        );
      },
    );
  }

  /// "Software · Lagos": the field label and the location.
  ///
  /// Older alerts stored a free-text role query instead of a field, so that
  /// is shown when there is no field. The taxonomy value itself never
  /// reaches the screen — `data_ai` would read as a database column.
  String _alertTitle(SavedSearch search) {
    final field = fieldLabel(search.field);
    final role = search.roleQuery?.trim() ?? '';
    final location = search.locationQuery?.trim() ?? '';
    final primary = field.isNotEmpty ? field : role;

    final parts = <String>[
      if (primary.isNotEmpty) primary,
      if (location.isNotEmpty) location,
    ];
    return parts.isEmpty ? 'Untitled alert' : parts.join(' · ');
  }

  // -------------------------------------------------------------------------
  // Empty state
  // -------------------------------------------------------------------------
  Widget _emptyState(ThemeData theme) {
    return EmptyState(
      icon: Icons.notifications_none,
      title: 'No alerts yet',
      message:
          'Save a search and we will email you the moment a match is published.',
      primaryAction: ScoutButton(
        label: 'Create your first alert',
        onPressed: _toggleCreate,
      ),
    );
  }
}

/// A placeholder while the alert list loads.
class _AlertSkeleton extends StatelessWidget {
  const _AlertSkeleton();

  @override
  Widget build(BuildContext context) {
    return const AppCard(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpace.s20,
        vertical: AppSpace.s14,
      ),
      child: Column(
        children: [
          Row(
            children: [
              SkeletonBox(
                width: 44,
                height: 44,
                borderRadius: BorderRadius.all(
                  Radius.circular(AppRadius.control),
                ),
              ),
              SizedBox(width: AppSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 160, height: 14),
                    SizedBox(height: AppSpace.s8),
                    SkeletonBox(width: 90, height: 18),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
