import 'package:flutter/material.dart';
import 'package:scoutship/core/breakpoints/scout_breakpoints.dart';
import 'package:scoutship/core/di/injection_container.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/theme/opportunity_kind.dart';
import 'package:scoutship/core/widgets/widgets.dart';
import 'package:scoutship/features/interests/viewmodel/interests_view_model.dart';

/// Interests (specification section 7.8).
///
/// A 560 px column: the brand mark, a headline, one line of explanation,
/// then the Type and Field chip groups and a full-width primary button.
///
/// The chips follow the same 34 px visual and 44 px hit target as every
/// other filter in the app, so this screen is built entirely from the
/// shared widget set rather than a local variant.
class InterestsScreen extends StatefulWidget {
  final InjectionContainer di;

  const InterestsScreen({super.key, required this.di});

  @override
  State<InterestsScreen> createState() => _InterestsScreenState();
}

class _InterestsScreenState extends State<InterestsScreen> {
  late final InterestsViewModel _vm;

  @override
  void initState() {
    super.initState();
    _vm = InterestsViewModel(widget.di.interestsHandler);
    _vm.loadProfile();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _vm,
          builder: (context, _) {
            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: ScoutBreakpoints.paddingOf(context),
                vertical: AppSpace.s24,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const BrandMark(size: 40),
                      const SizedBox(height: AppSpace.s24),
                      Text(
                        'What are you interested in?',
                        style: theme.textTheme.displayLarge?.copyWith(
                          fontSize: AppTheme.displaySizeForWidth(width),
                        ),
                      ),
                      const SizedBox(height: AppSpace.s8),
                      Text(
                        'Pick as many as you like. We will use these to shape '
                        'what you see first. You can change this anytime.',
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpace.s32),
                      _chipGroup(
                        theme,
                        label: 'Type',
                        children: [
                          for (final type in _vm.allTypes)
                            FilterChipX(
                              label: opportunityKindFrom(type).label,
                              dotColor: opportunityKindFrom(type).style.dot,
                              selected: _vm.isTypeSelected(type),
                              onTap: () => _vm.toggleType(type),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.s24),
                      _chipGroup(
                        theme,
                        label: 'Field',
                        children: [
                          for (final field in _vm.allFields)
                            FilterChipX(
                              label: fieldLabel(field),
                              dotColor: fieldDotColor(field),
                              selected: _vm.isFieldSelected(field),
                              onTap: () => _vm.toggleField(field),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.s32),
                      ScoutButton(
                        label: _vm.loading
                            ? 'Saving…'
                            : 'See my opportunities',
                        expand: true,
                        loading: _vm.loading,
                        onPressed: _vm.loading ? null : _saveAndContinue,
                      ),
                      const SizedBox(height: AppSpace.s10),
                      Center(
                        child: TextButton(
                          onPressed:
                              _vm.loading ? null : () => _navigateToBrowse(),
                          child: const Text('Skip for now'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// A labelled group of filter chips.
  Widget _chipGroup(
    ThemeData theme, {
    required String label,
    required List<Widget> children,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(
            color: AppTheme.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        Wrap(
          spacing: AppSpace.s8,
          runSpacing: AppSpace.s8,
          children: children,
        ),
      ],
    );
  }

  Future<void> _saveAndContinue() async {
    final ok = await _vm.saveInterests();
    if (!mounted) return;
    if (ok) {
      _navigateToBrowse();
    }
  }

  void _navigateToBrowse() {
    Navigator.of(context).pushReplacementNamed('/home');
  }
}
