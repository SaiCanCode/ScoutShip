import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';

/// The shared search field (specification section 3.3).
///
/// 48 px tall with a 20 px search icon 14 px from the left edge, a 12 px
/// radius and a 1 px border. The field grows to its content height when
/// the text wraps, so it never clips a long query.
///
/// Browse and Users both use this, so the two screens cannot drift apart.
class ScoutSearchField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final String hint;
  final VoidCallback? onClear;

  const ScoutSearchField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.onSubmitted,
    this.hint = 'Search',
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      constraints: const BoxConstraints(minHeight: AppSize.search),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        children: [
          const SizedBox(width: AppSpace.s14),
          const Icon(
            Icons.search,
            size: 20,
            color: AppTheme.textMuted,
          ),
          const SizedBox(width: AppSpace.s10),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              textInputAction: TextInputAction.search,
              style: theme.textTheme.bodyLarge,
              decoration: InputDecoration(
                filled: false,
                isDense: true,
                hintText: hint,
                hintStyle: const TextStyle(
                  fontFamily: AppTheme.bodyFontFamily,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.textMuted,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 0,
                  vertical: 14,
                ),
              ),
            ),
          ),
          if (onClear != null)
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) {
                if (value.text.isEmpty) return const SizedBox.shrink();
                return IconButton(
                  tooltip: 'Clear search',
                  onPressed: onClear,
                  constraints: const BoxConstraints(
                    minWidth: AppSize.tapTarget,
                    minHeight: AppSize.tapTarget,
                  ),
                  icon: const Icon(
                    Icons.close,
                    size: 18,
                    color: AppTheme.textMuted,
                  ),
                );
              },
            ),
          const SizedBox(width: AppSpace.s4),
        ],
      ),
    );
  }
}
