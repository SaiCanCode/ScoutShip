import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';

/// Visible focus rings for keyboard users (specification sections 2.3 and 8).
///
/// Buttons, chips and nav items get a 3 px primary outline at 55% opacity
/// with a 2 px offset. Inputs get a primary border plus a 4 px ring at 18%.
///
/// Material's own focus highlight is subtle and all but invisible on web,
/// so the shared controls draw the specification's ring themselves.
class ScoutFocus {
  ScoutFocus._();

  /// Outline colour for buttons, chips and navigation.
  static Color ringColor(BuildContext context) =>
      Theme.of(context).colorScheme.primary.withValues(alpha: 0.55);

  /// The soft ring drawn behind inputs.
  static Color inputRingColor(BuildContext context) =>
      Theme.of(context).colorScheme.primary.withValues(alpha: 0.18);

  /// Draws the specification's focus ring around [child] when the node
  /// holds focus.
  ///
  /// The ring is 3 px wide and sits 2 px outside the control, so it never
  /// covers the label or the icon.
  static Widget ring(
    BuildContext context, {
    required bool focused,
    required Widget child,
    double radius = AppRadius.control,
  }) {
    if (!focused) return child;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius + 2),
        border: Border.all(
          color: ringColor(context),
          width: 3,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: child,
      ),
    );
  }
}
