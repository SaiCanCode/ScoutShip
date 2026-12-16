import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/widgets/scout_focus.dart';

/// Filter chip (specification section 3.2).
///
/// 34 px tall, padding 0 13, 14 / 600, 1 px border, fully rounded, with an
/// 8 px dot in the chip colour. The pressed state uses the type tint
/// background, type-colour border and type text colour.
///
/// The visual chip is 34 px tall but the tap target is padded to 44 px so it
/// clears the accessibility minimum.
class FilterChipX extends StatefulWidget {
  final String label;
  final bool selected;
  final Color? dotColor;
  final VoidCallback? onTap;
  final bool dense;

  const FilterChipX({
    super.key,
    required this.label,
    this.selected = false,
    this.dotColor,
    this.onTap,
    this.dense = false,
  });

  @override
  State<FilterChipX> createState() => _FilterChipXState();
}

class _FilterChipXState extends State<FilterChipX> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tint = widget.dotColor ?? AppTheme.primary;
    final radius = BorderRadius.circular(AppRadius.pill);
    final selected = widget.selected;

    return Semantics(
      button: true,
      selected: selected,
      label: widget.label,
      excludeSemantics: true,
      child: Focus(
        onFocusChange: (value) {
          if (value != _focused) setState(() => _focused = value);
        },
        child: Builder(
          builder: (context) {
            return ScoutFocus.ring(
              context,
              focused: _focused,
              radius: AppRadius.pill,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: widget.onTap,
                  borderRadius: radius,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      // The label is capped at the width the chip actually
                      // has, so a long label at a large text scale
                      // ellipsizes instead of overflowing the row.
                      final dotWidth =
                          widget.dotColor == null ? 0.0 : 8.0 + AppSpace.s6;

                      return ConstrainedBox(
                        // The visual chip is 34 px tall; the tap target is
                        // padded out to 44 px. Padding (rather than a
                        // centering Align) keeps the chip's width tied to
                        // its content — an Align would expand to the full
                        // width of a Wrap and stack the chips vertically.
                        constraints: const BoxConstraints(
                          minHeight: AppSize.tapTarget,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            curve: Curves.easeOut,
                            constraints: BoxConstraints(
                              minHeight:
                                  widget.dense ? 30 : AppSize.filterChip,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpace.s13,
                              vertical: AppSpace.s6,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? tint.withValues(alpha: 0.12)
                                  : AppTheme.surfaceMuted,
                              borderRadius: radius,
                              border: Border.all(
                                color: selected
                                    ? tint.withValues(alpha: 0.45)
                                    : AppTheme.border,
                              ),
                            ),
                            child: LayoutBuilder(
                              builder: (context, inner) {
                                // The inner width already excludes the
                                // chip's border and padding.
                                final maxLabelWidth =
                                    inner.maxWidth - dotWidth;

                                return Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (widget.dotColor != null) ...[
                                      Container(
                                        width: 8,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          color: widget.dotColor,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: AppSpace.s6),
                                    ],
                                    ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxWidth: maxLabelWidth > 0
                                            ? maxLabelWidth
                                            : double.infinity,
                                      ),
                                      child: Text(
                                        widget.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: AppTheme.bodyFontFamily,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: selected
                                              ? AppTheme.textPrimary
                                              : AppTheme.textSecondary,
                                          height: 1.2,
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
