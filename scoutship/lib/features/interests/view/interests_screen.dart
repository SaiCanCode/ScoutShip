import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/widgets/scout_scaffold.dart';
import 'package:scoutship/core/widgets/widgets.dart';
import 'package:scoutship/core/di/injection_container.dart';
import 'package:scoutship/features/interests/viewmodel/interests_view_model.dart';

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
    return ScoutScaffold(
      currentIndex: 2,
      onIndexChanged: (_) {},
      sidebarItems: const [],
      bottomItems: const [],
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: ListenableBuilder(
            listenable: _vm,
            builder: (context, _) {
              return SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'What are you interested in?',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Pick as many as you like — we\'ll use these to shape what you see first. You can change this anytime.',
                      style: TextStyle(
                        fontSize: 16,
                        color: AppTheme.textSecondary,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 32),
                    const Text(
                      'TYPE',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textMuted,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildPillRow(
                      _vm.allTypes,
                      _vm.selectedTypes,
                      _vm.isTypeSelected,
                      _vm.toggleType,
                    ),
                    const SizedBox(height: 32),
                    const Text(
                      'FIELD',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textMuted,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildPillRow(
                      _vm.allFields,
                      _vm.selectedFields,
                      _vm.isFieldSelected,
                      _vm.toggleField,
                    ),
                    const SizedBox(height: 40),
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: ElevatedButton(
                        onPressed: _vm.loading ? null : _saveAndContinue,
                        child: _vm.loading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('See my opportunities'),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: _vm.loading ? null : () => _navigateToBrowse(),
                      child: const Text(
                        'Skip for now',
                        style: TextStyle(
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildPillRow(
    List<String> items,
    List<String> selected,
    bool Function(String) isSelected,
    void Function(String) onToggle,
  ) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: items.map((item) {
        final chosen = selected.contains(item);
        return PillBadge(
          text: item,
          selected: chosen,
          onTap: () => onToggle(item),
        );
      }).toList(),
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
