import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/widgets/widgets.dart';
import 'package:scoutship/admin/model/admin_models.dart';
import 'package:scoutship/admin/viewmodel/users_view_model.dart';

class UsersScreen extends StatefulWidget {
  final UsersViewModel viewModel;

  const UsersScreen({super.key, required this.viewModel});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  @override
  void initState() {
    super.initState();
    widget.viewModel.load();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: ListenableBuilder(
          listenable: widget.viewModel,
          builder: (context, _) {
            final vm = widget.viewModel;
            return SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppTheme.primary,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.manage_accounts,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 16),
                      const Text(
                        'Users & roles',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Promote reviewers to vet crowd submissions, and grant '
                    'repost permissions. Role changes take effect the next '
                    'time the user logs in.',
                    style: TextStyle(
                      fontSize: 14,
                      color: AppTheme.textSecondary,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (vm.lastAction != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFBBF7D0)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle,
                              color: AppTheme.success, size: 18),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              vm.lastAction!,
                              style: const TextStyle(
                                  color: AppTheme.success, fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (vm.error != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline,
                              color: AppTheme.error, size: 18),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              vm.error!,
                              style: const TextStyle(
                                  color: AppTheme.error, fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (vm.loading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child:
                            CircularProgressIndicator(color: AppTheme.primary),
                      ),
                    )
                  else
                    ...vm.users.map((u) => _userCard(vm, u)),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _userCard(UsersViewModel vm, AdminUser user) {
    return _UserRowCard(
      user: user,
      onSave: (role, canRepost) =>
          vm.updateRole(user, role, canRepost),
      onDelete: () => _confirmDelete(vm, user),
    );
  }

  Future<void> _confirmDelete(UsersViewModel vm, AdminUser user) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Text('Delete user?'),
        content: Text(
          'Deleting "${user.email}" will remove their account and cannot be undone.',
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
      await vm.deleteUser(user);
    }
  }
}

class _UserRowCard extends StatefulWidget {
  final AdminUser user;
  final Future<void> Function(String role, bool canRepost) onSave;
  final Future<void> Function()? onDelete;

  const _UserRowCard({
    required this.user,
    required this.onSave,
    this.onDelete,
  });

  @override
  State<_UserRowCard> createState() => _UserRowCardState();
}

class _UserRowCardState extends State<_UserRowCard> {
  late String _role = widget.user.role;
  late bool _canRepost = widget.user.canRepost;
  bool _dirty = false;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: AppTheme.primaryLight,
                child: Text(
                  widget.user.email.isNotEmpty
                      ? widget.user.email[0].toUpperCase()
                      : '?',
                  style: const TextStyle(
                    color: AppTheme.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.user.email,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '#${widget.user.id}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Text(
                'Role',
                style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
              ),
              const SizedBox(width: 12),
              ...['user', 'reviewer', 'admin'].map((role) {
                final selected = _role == role;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(role),
                    selected: selected,
                    onSelected: (_) => setState(() {
                      _role = role;
                      _dirty = true;
                    }),
                    selectedColor: AppTheme.primaryLight,
                    labelStyle: TextStyle(
                      color: selected ? AppTheme.primary : AppTheme.textSecondary,
                      fontWeight:
                          selected ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                );
              }),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Switch(
                value: _canRepost,
                activeThumbColor: AppTheme.primary,
                onChanged: (v) => setState(() {
                  _canRepost = v;
                  _dirty = true;
                }),
              ),
              const Text(
                'Can repost',
                style: TextStyle(fontSize: 14, color: AppTheme.textSecondary),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(
                  Icons.delete_outline,
                  color: AppTheme.error,
                  size: 20,
                ),
                onPressed: widget.onDelete != null
                    ? () => widget.onDelete!()
                    : null,
                tooltip: 'Delete user',
              ),
              if (_dirty)
                FilledButton.icon(
                  onPressed: () async {
                    await widget.onSave(_role, _canRepost);
                    if (mounted) setState(() => _dirty = false);
                  },
                  icon: const Icon(Icons.save, size: 18),
                  label: const Text('Save'),
                )
              else
                const Text(
                  'Saved',
                  style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
