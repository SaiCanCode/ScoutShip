import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/widgets/scout_focus.dart';

/// Scoutship's button set (specification section 3.1).
///
/// | Variant                | Look                                          |
/// | ---------------------- | --------------------------------------------- |
/// | Primary                | fill primary, white 600 text, radius 12       |
/// | Secondary              | fill primaryLight, text primaryOnLight        |
/// | Outlined               | transparent, 1 px border, ink text             |
/// | Destructive            | fill error, white text                        |
/// | Destructive outlined   | transparent, error border and text            |
/// | Small                  | 36 px tall, 14 px text, padding 0 14          |
///
/// Buttons are 44 px tall (36 px for the small variant) so every tap target
/// clears the 44 x 44 px minimum. Pressed scales to 0.98 and disabled drops
/// to 45% opacity.
enum ScoutButtonVariant { primary, secondary, outlined, destructive, destructiveOutlined }

/// A Scoutship button.
class ScoutButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final ScoutButtonVariant variant;
  final bool small;
  final bool loading;
  final bool expand;
  final String? semanticLabel;

  const ScoutButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.variant = ScoutButtonVariant.primary,
    this.small = false,
    this.loading = false,
    this.expand = false,
    this.semanticLabel,
  });

  @override
  State<ScoutButton> createState() => _ScoutButtonState();
}

class _ScoutButtonState extends State<ScoutButton> {
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = widget.onPressed != null && !widget.loading;

    final (Color background, Color foreground, Color? border) =
        switch (widget.variant) {
      ScoutButtonVariant.primary => (
          theme.colorScheme.primary,
          theme.colorScheme.onPrimary,
          null,
        ),
      ScoutButtonVariant.secondary => (
          AppTheme.primaryLight,
          AppTheme.primaryOnLight,
          null,
        ),
      ScoutButtonVariant.outlined => (
          Colors.transparent,
          AppTheme.textPrimary,
          AppTheme.border,
        ),
      ScoutButtonVariant.destructive => (
          AppTheme.error,
          AppTheme.surface,
          null,
        ),
      ScoutButtonVariant.destructiveOutlined => (
          Colors.transparent,
          AppTheme.error,
          AppTheme.error,
        ),
    };

    final disabled = !enabled;
    final effectiveBackground = disabled
        ? background.withValues(alpha: 0.45)
        : background;
    final effectiveForeground = disabled
        ? foreground.withValues(alpha: 0.45)
        : foreground;

    final height = widget.small ? AppSize.buttonSmall : AppSize.button;

    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.loading) ...[
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: effectiveForeground,
            ),
          ),
          const SizedBox(width: AppSpace.s8),
        ] else if (widget.icon != null) ...[
          Icon(widget.icon, size: 18, color: effectiveForeground),
          const SizedBox(width: AppSpace.s8),
        ],
        Flexible(
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTheme.bodyFontFamily,
              fontSize: widget.small ? 14 : 15,
              fontWeight: FontWeight.w600,
              color: effectiveForeground,
              height: 1.2,
            ),
          ),
        ),
      ],
    );

    final button = Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel ?? widget.label,
      excludeSemantics: true,
      child: AnimatedScale(
        scale: _pressed && enabled ? 0.98 : 1,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOut,
        child: Focus(
          // Only keyboard focus counts: a mouse press should not leave a
          // ring behind.
          canRequestFocus: enabled,
          onFocusChange: (value) {
            if (value != _focused) setState(() => _focused = value);
          },
          child: Builder(
            builder: (context) {
              return ScoutFocus.ring(
                context,
                focused: _focused,
                child: Material(
                  color: effectiveBackground,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  child: InkWell(
                    onTap: enabled ? widget.onPressed : null,
                    onHighlightChanged: (value) {
                      if (_pressed != value) setState(() => _pressed = value);
                    },
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    child: Container(
                      height: height,
                      constraints:
                          const BoxConstraints(minHeight: AppSize.tapTarget),
                      padding: EdgeInsets.symmetric(
                        horizontal:
                            widget.small ? AppSpace.s14 : AppSpace.s20,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        border: border == null
                            ? null
                            : Border.all(
                                color: disabled
                                    ? border.withValues(alpha: 0.45)
                                    : border,
                              ),
                      ),
                      // A Stack rather than Container's own alignment: an
                      // alignment would make the button expand to the full
                      // width of its parent instead of hugging its label.
                      child: Stack(
                        alignment: Alignment.center,
                        children: [content],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    if (!widget.expand) return button;
    return SizedBox(width: double.infinity, child: button);
  }
}
