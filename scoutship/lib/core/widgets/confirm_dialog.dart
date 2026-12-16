import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/widgets/adaptive_dialog.dart';
import 'package:scoutship/core/widgets/scout_button.dart';

/// Confirmation prompt (specification section 3.7).
///
/// Uses the one adaptive dialog component: a centred dialog on tablet and
/// desktop, a bottom sheet on phones. Returns true only when the confirm
/// action is chosen.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  bool destructive = false,
}) async {
  final result = await showScoutAdaptiveDialog<bool>(
    context,
    title: title,
    subtitle: message,
    builder: (dialogContext) {
      return AdaptiveDialogActions(
        cancel: ScoutButton(
          label: cancelLabel,
          variant: ScoutButtonVariant.outlined,
          onPressed: () => Navigator.of(dialogContext).pop(false),
        ),
        confirm: ScoutButton(
          label: confirmLabel,
          variant: destructive
              ? ScoutButtonVariant.destructive
              : ScoutButtonVariant.primary,
          onPressed: () => Navigator.of(dialogContext).pop(true),
        ),
      );
    },
  );
  return result ?? false;
}

@immutable
class ActionSheetItem<T> {
  final T value;
  final String label;
  final IconData? icon;
  final bool destructive;

  const ActionSheetItem({
    required this.value,
    required this.label,
    this.icon,
    this.destructive = false,
  });
}

/// Choice sheet built on the adaptive dialog component.
Future<T?> showActionSheet<T>(
  BuildContext context, {
  required String title,
  required List<ActionSheetItem<T>> actions,
}) {
  return showScoutAdaptiveDialog<T>(
    context,
    title: title,
    builder: (dialogContext) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final action in actions)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: action.icon == null
                  ? null
                  : Icon(
                      action.icon,
                      color: action.destructive
                          ? AppTheme.error
                          : AppTheme.textSecondary,
                    ),
              title: Text(
                action.label,
                style: TextStyle(
                  fontFamily: AppTheme.bodyFontFamily,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: action.destructive
                      ? AppTheme.error
                      : AppTheme.textPrimary,
                ),
              ),
              onTap: () => Navigator.of(dialogContext).pop(action.value),
            ),
        ],
      );
    },
  );
}
