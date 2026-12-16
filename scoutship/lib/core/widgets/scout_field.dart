import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';

/// A labelled form field (specification section 3.3).
///
/// A visible 14 / 600 label sits above every field; placeholders are
/// examples, never labels. The field is 46 px tall with a 12 px radius and a
/// 1 px border. Focus paints a primary border plus a 4 px ring at 18%.
/// Errors appear as a 13 px message directly below the field.
class ScoutField extends StatelessWidget {
  final String label;
  final String? hint;
  final String? helper;
  final String? error;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final int maxLines;
  final int? minLines;
  final bool enabled;
  final bool autofocus;
  final bool obscureText;
  final Widget? suffix;
  final List<String>? autofillHints;
  final bool expand;

  /// Hard cap on the number of characters.
  ///
  /// The counter is drawn by the screen, not by the field, so Material's own
  /// counter is suppressed.
  final int? maxLength;

  const ScoutField({
    super.key,
    required this.label,
    this.hint,
    this.helper,
    this.error,
    this.controller,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.maxLines = 1,
    this.minLines,
    this.enabled = true,
    this.autofocus = false,
    this.obscureText = false,
    this.suffix,
    this.autofillHints,
    this.expand = false,
    this.maxLength,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasError = error != null && error!.trim().isNotEmpty;

    final field = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(
            color: AppTheme.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        TextField(
          controller: controller,
          focusNode: focusNode,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          maxLines: obscureText ? 1 : maxLines,
          minLines: minLines,
          enabled: enabled,
          autofocus: autofocus,
          obscureText: obscureText,
          autofillHints: autofillHints,
          maxLength: maxLength,
          style: theme.textTheme.bodyLarge,
          decoration: InputDecoration(
            hintText: hint,
            errorText: null,
            suffixIcon: suffix,
            counterText: '',
            contentPadding: EdgeInsets.symmetric(
              horizontal: AppSpace.s14,
              vertical: maxLines > 1 ? AppSpace.s14 : AppSpace.s10,
            ),
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: AppSpace.s6),
          Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 14,
                  color: AppTheme.error,
                ),
                const SizedBox(width: AppSpace.s6),
                Expanded(
                  child: Text(
                    error!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppTheme.error,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ] else if (helper != null && helper!.trim().isNotEmpty) ...[
          const SizedBox(height: AppSpace.s6),
          Text(
            helper!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppTheme.textMuted,
            ),
          ),
        ],
      ],
    );

    if (!expand) return field;
    return Expanded(child: field);
  }
}

/// A labelled dropdown with the same label-and-field rhythm as [ScoutField].
class ScoutDropdownField extends StatelessWidget {
  final String label;
  final String? value;
  final String? hint;
  final List<String> items;
  final ValueChanged<String?> onChanged;
  final String Function(String item)? itemBuilder;
  final bool enabled;

  const ScoutDropdownField({
    super.key,
    required this.label,
    required this.items,
    required this.onChanged,
    this.value,
    this.hint,
    this.itemBuilder,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(
            color: AppTheme.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        Container(
          height: AppSize.input,
          constraints: const BoxConstraints(minHeight: AppSize.input),
          decoration: BoxDecoration(
            color: enabled ? AppTheme.surface : AppTheme.surfaceMuted,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(color: AppTheme.border),
          ),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s14),
          alignment: Alignment.centerLeft,
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              isDense: true,
              hint: hint == null
                  ? null
                  : Text(
                      hint!,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: AppTheme.textMuted,
                      ),
                    ),
              items: [
                for (final item in items)
                  DropdownMenuItem<String>(
                    value: item,
                    child: Text(
                      itemBuilder?.call(item) ?? item,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge,
                    ),
                  ),
              ],
              onChanged: enabled ? onChanged : null,
              icon: const Icon(Icons.expand_more, size: 20),
              borderRadius: BorderRadius.circular(AppRadius.control),
            ),
          ),
        ),
      ],
    );
  }
}
