import 'package:flutter/material.dart';

/// The three responsive tiers used across Scoutship.
///
/// The design specification defines one layout at three widths: only the shell
/// and the column count change.
///
/// | Tier     | Width          | Shell                  |
/// | -------- | -------------- | ---------------------- |
/// | Compact  | under 600 px   | top bar + tab bar      |
/// | Medium   | 600 – 1023 px  | 72 px icon rail        |
/// | Expanded | 1024 px and up | 240 px sidebar         |
///
/// The prototype switched to its sidebar at 820 px, but that leaves only about
/// 580 px of content, so Scoutship uses the three tiers above instead.
enum ScoutTier { compact, medium, expanded }

/// Single source of truth for Scoutship's responsive breakpoints.
class ScoutBreakpoints {
  ScoutBreakpoints._();

  /// Widest width still treated as compact. Below this the app shows the
  /// top bar and the bottom tab bar.
  static const double compactMax = 600;

  /// Narrowest width treated as expanded. At and above this the app shows the
  /// full 240 px sidebar.
  static const double expandedMin = 1024;

  /// Maximum content width, centred, on every tier.
  static const double maxContentWidth = 1080;

  /// Horizontal page padding per tier: 16 on phones, 24 on tablets, 48 on
  /// desktop.
  static const double compactPadding = 16;
  static const double mediumPadding = 24;
  static const double expandedPadding = 48;

  /// Content width at which opportunity cards move to two columns.
  static const double twoColumnContentWidth = 640;

  /// The gap between opportunity cards.
  static const double opportunityGap = 14;

  /// The narrowest an opportunity card may be.
  ///
  /// Two cards at this width plus the 14 px gap make exactly
  /// [twoColumnContentWidth], so the grid switches to two columns at the
  /// content width the specification asks for and stays at one column on a
  /// phone.
  static const double opportunityCardMinWidth =
      (twoColumnContentWidth - opportunityGap) / 2;

  /// Minimum width of a review card before the grid adds a second column.
  static const double reviewCardMinWidth = 300;

  /// The tier for a given viewport width.
  static ScoutTier tierForWidth(double width) {
    if (width < compactMax) return ScoutTier.compact;
    if (width < expandedMin) return ScoutTier.medium;
    return ScoutTier.expanded;
  }

  /// The tier for the nearest [MediaQuery].
  static ScoutTier tierOf(BuildContext context) =>
      tierForWidth(MediaQuery.sizeOf(context).width);

  /// True when the shell should collapse to the bottom tab bar.
  static bool isCompact(BuildContext context) =>
      tierOf(context) == ScoutTier.compact;

  /// True when the shell should collapse to the 72 px icon rail.
  static bool isMedium(BuildContext context) =>
      tierOf(context) == ScoutTier.medium;

  /// True when the shell should show the full 240 px sidebar.
  static bool isExpanded(BuildContext context) =>
      tierOf(context) == ScoutTier.expanded;

  /// Horizontal page padding for a tier.
  static double paddingFor(ScoutTier tier) => switch (tier) {
        ScoutTier.compact => compactPadding,
        ScoutTier.medium => mediumPadding,
        ScoutTier.expanded => expandedPadding,
      };

  /// Horizontal page padding for the current viewport.
  static double paddingOf(BuildContext context) =>
      paddingFor(tierOf(context));

  /// Number of columns a card grid should use for the given content width.
  ///
  /// Columns come from the content width, never the screen width, because the
  /// shell takes 240 px (or 72 px) away from the content area.
  static int columnsFor({
    required double contentWidth,
    required double minColumnWidth,
    int maxColumns = 2,
  }) {
    if (contentWidth <= 0) return 1;
    final columns = (contentWidth / minColumnWidth).floor();
    return columns.clamp(1, maxColumns);
  }
}

/// A page body that fills the viewport and scrolls, with the responsive page
/// padding applied.
///
/// Use this for screens whose content can be taller than the viewport (Browse,
/// Submit, Alerts, Users, Review) so the bottom padding keeps content clear
/// of the mobile tab bar.
class ResponsivePage extends StatelessWidget {
  final Widget child;
  final double? maxWidth;
  final EdgeInsets? padding;

  const ResponsivePage({
    super.key,
    required this.child,
    this.maxWidth,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final tier = ScoutBreakpoints.tierOf(context);
    final horizontal = ScoutBreakpoints.paddingFor(tier);

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: padding ??
              EdgeInsets.symmetric(horizontal: horizontal),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: maxWidth ?? ScoutBreakpoints.maxContentWidth,
              ),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// Lays out children in a number of columns derived from the content width.
///
/// Used for the opportunity grid and the review grid so the column count
/// follows the space the shell leaves behind.
class ResponsiveGrid extends StatelessWidget {
  final List<Widget> children;
  final double minColumnWidth;
  final double gap;
  final int maxColumns;

  const ResponsiveGrid({
    super.key,
    required this.children,
    required this.minColumnWidth,
    this.gap = 14,
    this.maxColumns = 2,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = ScoutBreakpoints.columnsFor(
          contentWidth: constraints.maxWidth,
          minColumnWidth: minColumnWidth,
          maxColumns: maxColumns,
        );
        final itemWidth = columns == 1
            ? constraints.maxWidth
            : (constraints.maxWidth - gap * (columns - 1)) / columns;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final child in children)
              SizedBox(width: itemWidth, child: child),
          ],
        );
      },
    );
  }
}

/// A row of two children that collapses to one column on compact.
///
/// Used by the Alerts create form and the approve dialog, both of which the
/// specification describes as two-column rows that collapse on phones.
class ResponsiveFieldRow extends StatelessWidget {
  final Widget first;
  final Widget second;
  final double gap;

  const ResponsiveFieldRow({
    super.key,
    required this.first,
    required this.second,
    this.gap = 12,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < ScoutBreakpoints.compactMax;
        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              first,
              SizedBox(height: gap),
              second,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: first),
            SizedBox(width: gap),
            Expanded(child: second),
          ],
        );
      },
    );
  }
}
