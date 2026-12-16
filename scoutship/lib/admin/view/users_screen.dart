import 'package:flutter/material.dart';
import 'package:scoutship/admin/model/admin_models.dart';
import 'package:scoutship/admin/viewmodel/users_view_model.dart';
import 'package:scoutship/core/breakpoints/scout_breakpoints.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/widgets/widgets.dart';

/// Users and roles (specification section 7.7).
///
/// A 48 px search field over the list, then one row per user: the avatar,
/// the email, a role selector, a "Can repost" switch, a 36 px Save button
/// and a delete control.
///
/// Deleting asks the admin to type the email first, so a mis-click cannot
/// remove an account.
class UsersScreen extends StatefulWidget {
  final UsersViewModel viewModel;

  const UsersScreen({super.key, required this.viewModel});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  static const List<RoleOption> _roles = [
    RoleOption(value: 'user', label: 'User'),
    RoleOption(value: 'reviewer', label: 'Reviewer'),
    RoleOption(value: 'admin', label: 'Admin'),
  ];

  @override
  void initState() {
    super.initState();
    widget.viewModel.load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<AdminUser> get _visibleUsers {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return widget.viewModel.users;
    return widget.viewModel.users
        .where((user) => user.email.toLowerCase().contains(query))
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final users = _visibleUsers;

        return ResponsivePage(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const PageHeader(
                title: 'Users & roles',
                subtitle: 'Role changes apply the next time a person logs in.',
              ),
              const SizedBox(height: AppSpace.s24),
              ScoutSearchField(
                controller: _searchController,
                hint: 'Search by email',
                onChanged: (value) => setState(() => _query = value),
                onClear: () {
                  _searchController.clear();
                  setState(() => _query = '');
                },
              ),
              const SizedBox(height: AppSpace.s16),
              if (widget.viewModel.error != null) ...[
                InlineBanner(
                  kind: InlineBannerKind.error,
                  title: 'Something went wrong',
                  message: widget.viewModel.error!,
                  action: ScoutButton(
                    label: 'Retry',
                    variant: ScoutButtonVariant.outlined,
                    small: true,
                    onPressed: widget.viewModel.load,
                  ),
                ),
                const SizedBox(height: AppSpace.s16),
              ],
              if (widget.viewModel.loading && widget.viewModel.users.isEmpty)
                const _UsersSkeleton()
              else if (widget.viewModel.users.isEmpty)
                const EmptyState(
                  icon: Icons.group_outlined,
                  title: 'No users yet',
                  message: 'People who sign in will appear here.',
                )
              else if (users.isEmpty)
                EmptyState(
                  icon: Icons.search_off,
                  title: 'No matching users',
                  message: 'Try a different email address.',
                  primaryAction: ScoutButton(
                    label: 'Clear search',
                    variant: ScoutButtonVariant.outlined,
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _query = '');
                    },
                  ),
                )
              else
                _userList(users),
              const SizedBox(height: AppSpace.s32),
            ],
          ),
        );
      },
    );
  }

  Widget _userList(List<AdminUser> users) {
    // Two accounts whose emails differ only by case are a common sign-up
    // mistake, so the row points it out rather than leaving it to the admin
    // to spot.
    final counts = <String, int>{};
    for (final user in users) {
      final key = user.email.trim().toLowerCase();
      counts[key] = (counts[key] ?? 0) + 1;
    }

    // The last admin cannot be demoted or deleted, because that would lock
    // everybody out of the admin screens.
    final adminCount = users.where((user) => user.role == 'admin').length;

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s20),
      child: Column(
        children: [
          for (int i = 0; i < users.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppTheme.border),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.s14),
              child: _UserRow(
                user: users[i],
                roles: _roles,
                viewModel: widget.viewModel,
                isDuplicate:
                    (counts[users[i].email.trim().toLowerCase()] ?? 0) > 1,
                isLastAdmin: users[i].role == 'admin' && adminCount == 1,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One user row: avatar, email, role, repost permission, save and delete.
class _UserRow extends StatefulWidget {
  final AdminUser user;
  final List<RoleOption> roles;
  final UsersViewModel viewModel;

  /// True when another account on the list has the same email ignoring case.
  final bool isDuplicate;

  /// True when this is the only admin, so the role and delete controls are
  /// disabled.
  final bool isLastAdmin;

  const _UserRow({
    required this.user,
    required this.roles,
    required this.viewModel,
    this.isDuplicate = false,
    this.isLastAdmin = false,
  });

  @override
  State<_UserRow> createState() => _UserRowState();
}

class _UserRowState extends State<_UserRow> {
  late String _role = widget.user.role;
  late bool _canRepost = widget.user.canRepost;
  bool _dirty = false;

  /// Both the last admin and an in-flight request lock the controls.
  bool get _locked => widget.isLastAdmin || widget.viewModel.loading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        // The row stacks on phones so the role selector is not squeezed
        // into an unreadable width.
        if (ScoutBreakpoints.isCompact(context)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _identity(theme),
              const SizedBox(height: AppSpace.s12),
              RoleSelector(
                options: widget.roles,
                value: _role,
                enabled: !_locked,
                onChanged: (value) => setState(() {
                  _role = value;
                  _dirty = true;
                }),
              ),
              const SizedBox(height: AppSpace.s12),
              _repostRow(theme),
              const SizedBox(height: AppSpace.s12),
              _actions(theme),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(flex: 4, child: _identity(theme)),
            const SizedBox(width: AppSpace.s12),
            Expanded(
              flex: 3,
              child: RoleSelector(
                options: widget.roles,
                value: _role,
                enabled: !_locked,
                onChanged: (value) => setState(() {
                  _role = value;
                  _dirty = true;
                }),
              ),
            ),
            const SizedBox(width: AppSpace.s12),
            Expanded(flex: 2, child: _repostRow(theme)),
            const SizedBox(width: AppSpace.s12),
            _actions(theme),
          ],
        );
      },
    );
  }

  /// The avatar, the email with its id, and any note about the account.
  Widget _identity(ThemeData theme) {
    final note = widget.isLastAdmin
        ? 'Last admin. Cannot be demoted or deleted.'
        : widget.isDuplicate
            ? 'Possible duplicate of another email in different case'
            : null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InitialAvatar(email: widget.user.email, size: 34),
        const SizedBox(width: AppSpace.s12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      widget.user.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.s6),
                  Text(
                    '#${widget.user.id}',
                    style: AppTheme.referenceId.copyWith(
                      color: AppTheme.textMuted,
                    ),
                  ),
                ],
              ),
              if (note != null) ...[
                const SizedBox(height: 2),
                Text(
                  note,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: widget.isLastAdmin
                        ? AppTheme.textSecondary
                        : AppTheme.warning,
                    height: 1.35,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _repostRow(ThemeData theme) {
    return ScoutSwitch(
      label: 'Repost',
      semanticLabel: 'Can repost',
      labelStyle: theme.textTheme.bodySmall?.copyWith(
        color: AppTheme.textSecondary,
      ),
      value: _canRepost,
      onChanged: widget.viewModel.loading
          ? null
          : (value) => setState(() {
                _canRepost = value;
                _dirty = true;
              }),
    );
  }

  Widget _actions(ThemeData theme) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The Save button only exists while the row has unsaved changes, so
        // the list is not a wall of disabled buttons.
        if (_dirty) ...[
          ScoutButton(
            label: 'Save',
            small: true,
            onPressed: widget.viewModel.loading ? null : _save,
          ),
          const SizedBox(width: AppSpace.s8),
        ],
        IconButton(
          onPressed: _locked ? null : _confirmDelete,
          tooltip: 'Delete ${widget.user.email}',
          constraints: const BoxConstraints(
            minWidth: AppSize.iconButton,
            minHeight: AppSize.iconButton,
          ),
          icon: Icon(
            Icons.delete_outline,
            size: 20,
            color: _locked
                ? AppTheme.error.withValues(alpha: 0.45)
                : AppTheme.error,
          ),
        ),
      ],
    );
  }

  Future<void> _save() async {
    final ok = await widget.viewModel.updateRole(
      widget.user,
      _role,
      _canRepost,
    );
    if (!ok || !mounted) return;
    setState(() => _dirty = false);
    showScoutToast(
      context,
      '${widget.user.email} is now ${_roleLabel(_role)}. '
      'Takes effect at next login.',
      title: 'Saved',
    );
  }

  Future<void> _confirmDelete() async {
    final confirmed = await _showDeleteDialog(context, widget.user.email);
    if (!confirmed || !mounted) return;

    final ok = await widget.viewModel.deleteUser(widget.user);
    if (!ok || !mounted) return;

    showScoutToast(
      context,
      null,
      title: 'User deleted',
      kind: ScoutToastKind.error,
    );
  }

  static String _roleLabel(String role) => switch (role) {
        'admin' => 'admin',
        'reviewer' => 'reviewer',
        _ => 'user',
      };
}

/// The delete confirmation: the admin types the email to confirm.
Future<bool> _showDeleteDialog(
  BuildContext context,
  String email,
) async {
  final controller = TextEditingController();
  final result = await showScoutAdaptiveDialog<bool>(
    context,
    title: 'Delete this user?',
    subtitle:
        'Type $email to confirm. Their alerts and feedback are removed. '
        'This cannot be undone. Their current session stays valid until it '
        'expires, up to 24 hours.',
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setState) {
          final matches = controller.text.trim() == email;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ScoutField(
                label: 'Email',
                hint: email,
                controller: controller,
                autofocus: true,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppSpace.s20),
              AdaptiveDialogActions(
                cancel: ScoutButton(
                  label: 'Cancel',
                  variant: ScoutButtonVariant.outlined,
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                ),
                confirm: ScoutButton(
                  label: 'Delete user',
                  variant: ScoutButtonVariant.destructive,
                  onPressed: matches
                      ? () => Navigator.of(dialogContext).pop(true)
                      : null,
                ),
              ),
            ],
          );
        },
      );
    },
  );
  controller.dispose();
  return result ?? false;
}

/// A placeholder while the user list loads.
class _UsersSkeleton extends StatelessWidget {
  const _UsersSkeleton();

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
                width: 34,
                height: 34,
                borderRadius: BorderRadius.all(Radius.circular(17)),
              ),
              SizedBox(width: AppSpace.s12),
              Expanded(
                child: SkeletonBox(width: 180, height: 14),
              ),
            ],
          ),
          SizedBox(height: AppSpace.s20),
          Row(
            children: [
              SkeletonBox(
                width: 34,
                height: 34,
                borderRadius: BorderRadius.all(Radius.circular(17)),
              ),
              SizedBox(width: AppSpace.s12),
              Expanded(
                child: SkeletonBox(width: 150, height: 14),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
