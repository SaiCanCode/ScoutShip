import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/widgets/widgets.dart';
import 'package:scoutship/browse/viewmodel/browse_view_model.dart';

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
  final TextEditingController _searchController = TextEditingController();
  final List<String> _selectedTypes = [];
  final List<String> _selectedFields = [];

  static const List<String> _allTypes = [
    'internship',
    'graduate_trainee',
    'full_time',
    'scholarship',
  ];

  static const List<String> _allFields = [
    'software_engineering',
    'mobile_development',
    'data_ai',
    'agriculture',
    'oil_gas',
    'finance',
    'marketing',
    'other',
  ];

  @override
  void initState() {
    super.initState();
    _selectedTypes.addAll(widget.initialTypes);
    _selectedFields.addAll(widget.initialFields);
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    await widget.viewModel.load(
      role: _searchController.text.isNotEmpty ? _searchController.text : null,
      location: null,
      type: _selectedTypes.isNotEmpty ? _selectedTypes.first : null,
      field: _selectedFields.isNotEmpty ? _selectedFields.first : null,
      limit: 20,
    );
  }

  Future<void> _loadMore() async {
    await widget.viewModel.load(
      role: _searchController.text.isNotEmpty ? _searchController.text : null,
      location: null,
      type: _selectedTypes.isNotEmpty ? _selectedTypes.first : null,
      field: _selectedFields.isNotEmpty ? _selectedFields.first : null,
      limit: 20,
      cursor: widget.viewModel.nextCursor,
      loadMore: true,
    );
  }

  void _toggleType(String type) {
    setState(() {
      if (_selectedTypes.contains(type)) {
        _selectedTypes.remove(type);
      } else {
        _selectedTypes
          ..clear()
          ..add(type);
      }
    });
    _load();
  }

  void _toggleField(String field) {
    setState(() {
      if (_selectedFields.contains(field)) {
        _selectedFields.remove(field);
      } else {
        _selectedFields
          ..clear()
          ..add(field);
      }
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1200),
        child: ListenableBuilder(
          listenable: widget.viewModel,
          builder: (context, _) {
            final vm = widget.viewModel;
            return SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Browse opportunities',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Container(
                    decoration: BoxDecoration(
                      color: AppTheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            decoration: const InputDecoration(
                              hintText:
                                  'e.g. graduate training programs currently open in Lagos',
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 16,
                              ),
                            ),
                            onSubmitted: (_) => _load(),
                          ),
                        ),
                        Container(
                          decoration: BoxDecoration(
                            color: AppTheme.primary,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: IconButton(
                            onPressed: _load,
                            icon: const Icon(
                              Icons.arrow_forward,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      ..._allTypes.map((type) {
                        final chosen = _selectedTypes.contains(type);
                        return PillBadge(
                          text: type.replaceAll('_', ' ').toUpperCase(),
                          selected: chosen,
                          onTap: () => _toggleType(type),
                        );
                      }),
                      ..._allFields.map((field) {
                        final chosen = _selectedFields.contains(field);
                        return PillBadge(
                          text: field.replaceAll('_', ' '),
                          selected: chosen,
                          onTap: () => _toggleField(field),
                        );
                      }),
                    ],
                  ),
                  const SizedBox(height: 24),
                  if (vm.error != null)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline,
                            color: AppTheme.error,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              vm.error!,
                              style: const TextStyle(
                                color: AppTheme.error,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (vm.loading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: CircularProgressIndicator(
                          color: AppTheme.primary,
                        ),
                      ),
                    )
                  else if (vm.items.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(48),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.search_off,
                            size: 64,
                            color: AppTheme.textMuted,
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'No opportunities yet.',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Check back soon — new opportunities arrive regularly.',
                            style: TextStyle(
                              fontSize: 14,
                              color: AppTheme.textSecondary,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    )
                  else
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        crossAxisSpacing: 16,
                        mainAxisSpacing: 16,
                        childAspectRatio: 1.15,
                      ),
                      itemCount: vm.items.length +
                          (vm.nextCursor != null ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == vm.items.length) {
                          return AppCard(
                            padding: const EdgeInsets.all(20),
                            onTap:
                                vm.nextCursor != null ? _loadMore : null,
                            child: Center(
                              child: Text(
                                'Load more',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.primary,
                                ),
                              ),
                            ),
                          );
                        }
                        final p = vm.items[index];
                        return AppCard(
                          onTap: () {
                            // TODO: navigate to posting detail
                          },
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      p.title,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.textPrimary,
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (p.deadline != null)
                                    PillBadge(
                                      text: '${p.deadline} left',
                                      backgroundColor:
                                          const Color(0xFFFEF3C7),
                                      textColor: const Color(0xFF92400E),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${p.companyName ?? ''} · ${p.location ?? ''}',
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: AppTheme.textSecondary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const Spacer(),
                              if (p.field != null)
                                PillBadge(
                                  text: p.field!,
                                  backgroundColor: AppTheme.primaryLight,
                                  textColor: AppTheme.primary,
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
