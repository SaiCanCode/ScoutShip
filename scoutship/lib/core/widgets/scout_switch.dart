import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';

/// Labelled switch (specification section 3.4).
///
/// A 42 by 24 pill with a primary track when on, a border-coloured track
/// when off and an 18 px white thumb. The switch always carries a text label
/// and exposes its toggled state.
class ScoutSwitch extends StatelessWidget {
  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  /// Optional style override for the visible label.
  final TextStyle? labelStyle;

  /// The name a screen reader announces, when it differs from the visible
  /// label. The Users row shows "Repost" but announces "Can repost".
  final String? semanticLabel;

  const ScoutSwitch({
    super.key,
    required this.label,
    required this.value,
    this.subtitle,
    this.onChanged,
    this.labelStyle,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = onChanged != null;

    return Semantics(
      toggled: value,
      enabled: enabled,
      label: semanticLabel ?? label,
      excludeSemantics: true,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: (labelStyle ??
                          theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: enabled
                                ? AppTheme.textPrimary
                                : AppTheme.textMuted,
                          ))
                      ?.copyWith(height: 1.3),
                ),
                if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textMuted,
                      height: 1.3,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpace.s12),
          Transform.scale(
            scale: 0.86,
            alignment: Alignment.centerRight,
            child: Switch(
              value: value,
              onChanged: onChanged,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ],
      ),
    );
  }
}
