import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';

/// Pill-shaped badge used for frequency, deadlines, and selected filters.
class PillBadge extends StatelessWidget {
  final String text;
  final bool selected;
  final Color? backgroundColor;
  final Color? textColor;
  final VoidCallback? onTap;

  const PillBadge({
    super.key,
    required this.text,
    this.selected = false,
    this.backgroundColor,
    this.textColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? (backgroundColor ?? AppTheme.primaryLight)
              : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(20),
          border: selected
              ? Border.all(color: AppTheme.primary, width: 1)
              : null,
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: selected
                ? (textColor ?? AppTheme.primary)
                : AppTheme.textSecondary,
          ),
        ),
      ),
    );
  }
}
