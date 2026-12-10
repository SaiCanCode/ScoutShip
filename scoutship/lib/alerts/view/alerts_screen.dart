import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/widgets/widgets.dart';
import 'package:scoutship/alerts/model/saved_search.dart';
import 'package:scoutship/alerts/viewmodel/alerts_view_model.dart';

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
  final TextEditingController _roleController = TextEditingController();
  final TextEditingController _locationController = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.viewModel.load();
  }

  @override
  void dispose() {
    _roleController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  void _create(AlertsViewModel vm) {
    vm.create(
      roleQuery: _roleController.text,
      locationQuery: _locationController.text,
    );
    _roleController.clear();
    _locationController.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: ListenableBuilder(
          listenable: widget.viewModel,
          builder: (context, _) {
            final vm = widget.viewModel;

            if (vm.editMode && vm.editingId != null) {
              return _buildEditForm(vm);
            }

            return LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 720;
                if (isWide) {
                  return Padding(
                    padding: const EdgeInsets.all(32),
                    child: _buildWide(vm),
                  );
                }
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: _buildNarrow(vm),
                );
              },
            );
          },
        ),
      ),
    );
  }

  // ---------- Shared pieces ----------

  Widget _header(AlertsViewModel vm) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Text(
          'Your alerts',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: AppTheme.textPrimary,
          ),
        ),
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppTheme.primary,
            borderRadius: BorderRadius.circular(10),
          ),
          child: IconButton(
            onPressed: vm.loading ? null : () => _create(vm),
            icon: const Icon(
              Icons.add,
              color: Colors.white,
              size: 20,
            ),
          ),
        ),
      ],
    );
  }

  Widget _createForm(AlertsViewModel vm) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _sectionLabel('Role'),
        const SizedBox(height: 8),
        TextField(
          controller: _roleController,
          decoration: InputDecoration(
            hintText: 'e.g. engineer',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(height: 16),
        _sectionLabel('Location'),
        const SizedBox(height: 8),
        TextField(
          controller: _locationController,
          decoration: InputDecoration(
            hintText: 'e.g. Lagos',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: vm.loading ? null : () => _create(vm),
            child: vm.loading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('New alert'),
          ),
        ),
        if (vm.error != null) ...[
          const SizedBox(height: 16),
          Text(
            vm.error!,
            style: const TextStyle(
              color: AppTheme.error,
              fontSize: 14,
            ),
          ),
        ],
      ],
    );
  }

  Widget _sectionLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: AppTheme.textPrimary,
      ),
    );
  }

  Widget _searchCard(AlertsViewModel vm, SavedSearch search) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      onTap: () => vm.startEdit(search),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  search.roleQuery ?? '',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              PillBadge(
                text: search.frequency,
                backgroundColor: AppTheme.primaryLight,
                textColor: AppTheme.primary,
              ),
            ],
          ),
          if (search.locationQuery != null &&
              search.locationQuery!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              search.locationQuery!,
              style: const TextStyle(
                fontSize: 14,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              IconButton(
                icon: const Icon(
                  Icons.edit,
                  color: AppTheme.primary,
                  size: 20,
                ),
                onPressed: () => vm.startEdit(search),
                tooltip: 'Edit',
              ),
              IconButton(
                icon: const Icon(
                  Icons.delete_outline,
                  color: AppTheme.error,
                  size: 20,
                ),
                onPressed: () => _confirmDelete(vm, search),
                tooltip: 'Delete',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _emptyState() {
    return Container(
      padding: const EdgeInsets.all(32),
      child: Column(
        children: [
          const Icon(
            Icons.notifications_none,
            size: 56,
            color: AppTheme.textMuted,
          ),
          const SizedBox(height: 16),
          const Text(
            'New opportunities matching your alerts arrive here and by email.',
            style: TextStyle(
              fontSize: 15,
              color: AppTheme.textSecondary,
              height: 1.5,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(AlertsViewModel vm, SavedSearch search) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Text('Delete alert?'),
        content: const Text(
          'You will no longer be notified about matching opportunities.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await vm.delete(search.id);
    }
  }

  // ---------- Desktop layout: two columns, fits on screen ----------

  Widget _buildWide(AlertsViewModel vm) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(vm),
        const SizedBox(height: 24),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 320,
              child: _createForm(vm),
            ),
            const SizedBox(width: 32),
            Expanded(
              child: vm.savedSearches.isEmpty
                  ? _emptyState()
                  : Column(
                      children: vm.savedSearches
                          .map((search) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _searchCard(vm, search),
                              ))
                          .toList(),
                    ),
            ),
          ],
        ),
      ],
    );
  }

  // ---------- Mobile layout: single column, scrolls ----------

  Widget _buildNarrow(AlertsViewModel vm) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(vm),
        const SizedBox(height: 24),
        _createForm(vm),
        const SizedBox(height: 32),
        if (vm.savedSearches.isEmpty)
          _emptyState()
        else
          ...vm.savedSearches.map((search) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _searchCard(vm, search),
              )),
      ],
    );
  }

  // ---------- Edit form (both layouts) ----------

  Widget _buildEditForm(AlertsViewModel vm) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Edit alert',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 24),
            _sectionLabel('Role'),
            const SizedBox(height: 8),
            TextField(
              controller: TextEditingController(text: vm.editRoleQuery),
              onChanged: vm.setRoleQuery,
              decoration: InputDecoration(
                hintText: 'e.g. engineer',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 16),
            _sectionLabel('Location'),
            const SizedBox(height: 8),
            TextField(
              controller: TextEditingController(text: vm.editLocationQuery),
              onChanged: vm.setLocationQuery,
              decoration: InputDecoration(
                hintText: 'e.g. Lagos',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: vm.loading ? null : vm.cancelEdit,
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: vm.loading ? null : vm.saveEdit,
                    child: vm.loading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Save'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
