import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';

@immutable
class RoleOption {
  final String value;
  final String label;

  const RoleOption({required this.value, required this.label});
}

/// Single-choice role control with radio semantics (specification 3.4).
///
/// A surfaceMuted track with 3 px padding and a 12 px radius. Segments are
/// 34 px tall with 13 / 600 text. The selected segment is a white surface
/// with primaryOnLight text and a hairline shadow.
class RoleSelector extends StatelessWidget {
  final List<RoleOption> options;
  final String value;
  final ValueChanged<String>? onChanged;
  final bool enabled;

  const RoleSelector({
    super.key,
    required this.options,
    required this.value,
    this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      inMutuallyExclusiveGroup: true,
      label: 'Role',
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: AppTheme.surfaceMuted,
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            emptySelectionAllowed: false,
            selected: {value},
            segments: [
              for (final option in options)
                ButtonSegment<String>(
                  value: option.value,
                  label: Text(option.label),
                ),
            ],
            onSelectionChanged: enabled && onChanged != null
                ? (selection) {
                    if (selection.isNotEmpty) onChanged!(selection.first);
                  }
                : null,
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              minimumSize: const WidgetStatePropertyAll(Size(0, 34)),
              backgroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? AppTheme.surface
                    : Colors.transparent,
              ),
              foregroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? AppTheme.primaryOnLight
                    : AppTheme.textSecondary,
              ),
              elevation: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? 1
                    : 0,
              ),
              shadowColor: WidgetStatePropertyAll(
                Colors.black.withValues(alpha: 0.08),
              ),
              textStyle: const WidgetStatePropertyAll(
                TextStyle(
                  fontFamily: AppTheme.bodyFontFamily,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
              side: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? BorderSide.none
                    : const BorderSide(color: AppTheme.border),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
