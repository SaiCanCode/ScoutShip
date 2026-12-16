import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:scoutship/core/breakpoints/scout_breakpoints.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/widgets/brand_mark.dart';
import 'package:scoutship/core/widgets/initial_avatar.dart';
import 'package:scoutship/core/widgets/scout_button.dart';

/// One navigable destination in the app shell.
///
/// [index] is the position in the `IndexedStack` owned by `HomeScreen`, so
/// display order and screen order can differ (the mobile bar puts Alerts
/// before Submit while the screens keep Browse/Submit/Alerts).
@immutable
class ScoutDestination {
  final int index;
  final String label;
  final IconData icon;
  final int badgeCount;

  const ScoutDestination({
    required this.index,
    required this.label,
    required this.icon,
    this.badgeCount = 0,
  });
}

/// Responsive app shell (specification section 5).
///
/// | Tier     | Width          | Shell                  |
/// | -------- | -------------- | ---------------------- |
/// | Compact  | under 600 px   | top bar + tab bar      |
/// | Medium   | 600 – 1023 px  | 72 px icon rail        |
/// | Expanded | 1024 px and up | 240 px sidebar         |
///
/// The expanded sidebar shows every destination and the account footer with
/// the real email, role label and Log out. The medium rail collapses to
/// icons with tooltips. On compact the shell shows a slim top bar, a frosted
/// bottom bar with four tabs and a More tab that opens a sheet with the
/// remaining destinations, the account block and Log out.
class ScoutScaffold extends StatelessWidget {
  final Widget body;
  final int currentIndex;
  final ValueChanged<int> onIndexChanged;
  final List<ScoutDestination> destinations;
  final List<ScoutDestination> mobileTabs;
  final String userEmail;
  final String roleLabel;
  final Future<void> Function()? onLogout;

  const ScoutScaffold({
    super.key,
    required this.body,
    required this.currentIndex,
    required this.onIndexChanged,
    this.destinations = const [],
    this.mobileTabs = const [],
    this.userEmail = '',
    this.roleLabel = 'Member',
    this.onLogout,
  });

  static const double sidebarWidth = 240;
  static const double iconRailWidth = 72;

  @override
  Widget build(BuildContext context) {
    // Standalone screens (e.g. the interests flow) can use the shell without
    // navigation chrome.
    if (destinations.isEmpty) {
      return Scaffold(backgroundColor: AppTheme.background, body: body);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final tier = ScoutBreakpoints.tierForWidth(constraints.maxWidth);
        switch (tier) {
          case ScoutTier.compact:
            return _compactLayout(context);
          case ScoutTier.medium:
            return _mediumLayout(context);
          case ScoutTier.expanded:
            return _expandedLayout(context);
        }
      },
    );
  }

  // -------------------------------------------------------------------------
  // Expanded: full 240 px sidebar
  // -------------------------------------------------------------------------

  Widget _expandedLayout(BuildContext context) {
    // A Scaffold here (not a bare Row) is what lets SnackBars/toasts and the
    // Overlay used by showScoutToast work on desktop/web.
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Row(
        children: [
          SizedBox(
            width: sidebarWidth,
            child: Material(
              color: AppTheme.surface,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppSpace.s20,
                      AppSpace.s20,
                      AppSpace.s14,
                      AppSpace.s18,
                    ),
                    child: Row(
                      children: [
                        BrandMark(size: 30),
                        SizedBox(width: AppSpace.s10),
                        Expanded(
                          child: Text(
                            'Scoutship',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppTheme.headingFontFamily,
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                              letterSpacing: -0.3,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.s14,
                      ),
                      children: [
                        for (final destination in destinations)
                          _SidebarItem(
                            destination: destination,
                            selected: destination.index == currentIndex,
                            onTap: () => onIndexChanged(destination.index),
                          ),
                      ],
                    ),
                  ),
                  _SidebarFooter(
                    email: userEmail,
                    roleLabel: roleLabel,
                    onLogout: onLogout,
                  ),
                ],
              ),
            ),
          ),
          Container(width: 1, color: AppTheme.border),
          Expanded(
            child: Material(color: AppTheme.background, child: body),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Medium: 72 px icon rail
  // -------------------------------------------------------------------------

  Widget _mediumLayout(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Row(
        children: [
          SizedBox(
            width: iconRailWidth,
            child: Material(
              color: AppTheme.surface,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpace.s20),
                    child: Center(child: BrandMark(size: 30)),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.s10,
                      ),
                      children: [
                        for (final destination in destinations)
                          _RailItem(
                            destination: destination,
                            selected: destination.index == currentIndex,
                            onTap: () => onIndexChanged(destination.index),
                          ),
                      ],
                    ),
                  ),
                  _RailFooter(
                    email: userEmail,
                    roleLabel: roleLabel,
                    onLogout: onLogout,
                  ),
                ],
              ),
            ),
          ),
          Container(width: 1, color: AppTheme.border),
          Expanded(
            child: Material(color: AppTheme.background, child: body),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Compact: top bar + bottom tab bar
  // -------------------------------------------------------------------------

  Widget _compactLayout(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Column(
        children: [
          _TopBar(
            email: userEmail,
            onMore: () => _showMoreSheet(context),
          ),
          Expanded(child: body),
        ],
      ),
      bottomNavigationBar: _FrostedTabBar(
        tabs: mobileTabs,
        currentIndex: currentIndex,
        showMoreAsSelected: !mobileTabs
            .any((destination) => destination.index == currentIndex),
        onSelect: onIndexChanged,
        onMore: () => _showMoreSheet(context),
      ),
    );
  }

  Future<void> _showMoreSheet(BuildContext context) async {
    final remaining = destinations
        .where(
          (destination) => !mobileTabs
              .any((tab) => tab.index == destination.index),
        )
        .toList(growable: false);

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.s24,
            0,
            AppSpace.s24,
            AppSpace.s24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  InitialAvatar(email: userEmail, size: 40),
                  const SizedBox(width: AppSpace.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          userEmail.isEmpty ? 'Signed in' : userEmail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: AppTheme.bodyFontFamily,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          roleLabel,
                          style: const TextStyle(
                            fontFamily: AppTheme.bodyFontFamily,
                            fontSize: 13,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s16),
              const Divider(height: 1, color: AppTheme.border),
              for (final destination in remaining)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  minTileHeight: AppSize.tapTarget,
                  leading: Icon(
                    destination.icon,
                    color: AppTheme.textSecondary,
                  ),
                  title: Text(
                    destination.label,
                    style: const TextStyle(
                      fontFamily: AppTheme.bodyFontFamily,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  trailing: destination.badgeCount > 0
                      ? _CountBadge(count: destination.badgeCount)
                      : null,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    onIndexChanged(destination.index);
                  },
                ),
              if (onLogout != null) ...[
                const SizedBox(height: AppSpace.s8),
                const Divider(height: 1, color: AppTheme.border),
                const SizedBox(height: AppSpace.s12),
                ScoutButton(
                  key: const Key('logout_button'),
                  label: 'Log out',
                  icon: Icons.logout,
                  variant: ScoutButtonVariant.destructiveOutlined,
                  expand: true,
                  onPressed: () async {
                    Navigator.of(sheetContext).pop();
                    await onLogout!();
                  },
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Expanded sidebar pieces
// ---------------------------------------------------------------------------

class _SidebarItem extends StatelessWidget {
  final ScoutDestination destination;
  final bool selected;
  final VoidCallback onTap;

  const _SidebarItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? AppTheme.primaryOnLight : AppTheme.textSecondary;

    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? AppTheme.primaryLight : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.control),
          child: Container(
            constraints: const BoxConstraints(minHeight: AppSize.tapTarget),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.s12,
              vertical: AppSpace.s10,
            ),
            child: Row(
              children: [
                Icon(
                  destination.icon,
                  size: 20,
                  color: selected ? AppTheme.primary : foreground,
                ),
                const SizedBox(width: AppSpace.s12),
                Expanded(
                  child: Text(
                    destination.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTheme.bodyFontFamily,
                      fontSize: 15,
                      fontWeight:
                          selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected
                          ? AppTheme.primaryOnLight
                          : AppTheme.textPrimary,
                    ),
                  ),
                ),
                if (destination.badgeCount > 0)
                  _CountBadge(count: destination.badgeCount),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  final int count;

  const _CountBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 20),
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppTheme.primary,
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.pill)),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(
          fontFamily: AppTheme.bodyFontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppTheme.surface,
          fontFeatures: AppTheme.tabularFigures,
          height: 1,
        ),
      ),
    );
  }
}

class _SidebarFooter extends StatelessWidget {
  final String email;
  final String roleLabel;
  final Future<void> Function()? onLogout;

  const _SidebarFooter({
    required this.email,
    required this.roleLabel,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.s14),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppTheme.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              InitialAvatar(email: email, size: 34),
              const SizedBox(width: AppSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      email.isEmpty ? 'Signed in' : email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppTheme.bodyFontFamily,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      roleLabel,
                      style: const TextStyle(
                        fontFamily: AppTheme.bodyFontFamily,
                        fontSize: 13,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (onLogout != null) ...[
            const SizedBox(height: AppSpace.s12),
            ScoutButton(
              key: const Key('logout_button'),
              label: 'Log out',
              icon: Icons.logout,
              variant: ScoutButtonVariant.outlined,
              small: true,
              expand: true,
              onPressed: onLogout,
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Medium icon rail pieces
// ---------------------------------------------------------------------------

class _RailItem extends StatelessWidget {
  final ScoutDestination destination;
  final bool selected;
  final VoidCallback onTap;

  const _RailItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Tooltip(
        message: destination.label,
        waitDuration: const Duration(milliseconds: 400),
        child: Material(
          color: selected ? AppTheme.primaryLight : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.control),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.control),
            child: SizedBox(
              height: AppSize.tapTarget,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Center(
                    child: Icon(
                      destination.icon,
                      size: 20,
                      color: selected
                          ? AppTheme.primary
                          : AppTheme.textSecondary,
                    ),
                  ),
                  if (destination.badgeCount > 0)
                    Positioned(
                      right: 8,
                      top: 6,
                      child: _CountBadge(count: destination.badgeCount),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RailFooter extends StatelessWidget {
  final String email;
  final String roleLabel;
  final Future<void> Function()? onLogout;

  const _RailFooter({
    required this.email,
    required this.roleLabel,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppTheme.border)),
      ),
      child: Column(
        children: [
          Tooltip(
            message: email.isEmpty ? roleLabel : email,
            child: InitialAvatar(email: email, size: 34),
          ),
          if (onLogout != null) ...[
            const SizedBox(height: AppSpace.s8),
            Tooltip(
              message: 'Log out',
              child: IconButton(
                onPressed: onLogout,
                tooltip: 'Log out',
                constraints: const BoxConstraints(
                  minWidth: AppSize.tapTarget,
                  minHeight: AppSize.tapTarget,
                ),
                icon: const Icon(
                  Icons.logout,
                  size: 20,
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Compact shell pieces
// ---------------------------------------------------------------------------

class _TopBar extends StatelessWidget {
  final String email;
  final VoidCallback onMore;

  const _TopBar({required this.email, required this.onMore});

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.s16,
            vertical: AppSpace.s12,
          ),
          decoration: BoxDecoration(
            color: AppTheme.background.withValues(alpha: 0.86),
            border: const Border(
              bottom: BorderSide(color: AppTheme.border),
            ),
          ),
          child: Row(
            children: [
              const BrandMark(size: 26),
              const SizedBox(width: AppSpace.s8),
              const Text(
                'Scoutship',
                style: TextStyle(
                  fontFamily: AppTheme.headingFontFamily,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
              const Spacer(),
              Semantics(
                button: true,
                label: 'Account and menu',
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  onTap: onMore,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.s4),
                    child: InitialAvatar(email: email, size: 32),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FrostedTabBar extends StatelessWidget {
  final List<ScoutDestination> tabs;
  final int currentIndex;
  final bool showMoreAsSelected;
  final ValueChanged<int> onSelect;
  final VoidCallback onMore;

  const _FrostedTabBar({
    required this.tabs,
    required this.currentIndex,
    required this.showMoreAsSelected,
    required this.onSelect,
    required this.onMore,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          decoration: BoxDecoration(
            color: AppTheme.surface.withValues(alpha: 0.90),
            border: const Border(
              top: BorderSide(color: AppTheme.border),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.s8,
                vertical: AppSpace.s6,
              ),
              child: Row(
                children: [
                  for (final tab in tabs)
                    Expanded(
                      child: _TabItem(
                        icon: tab.icon,
                        label: tab.label,
                        selected: tab.index == currentIndex,
                        badgeCount: tab.badgeCount,
                        onTap: () => onSelect(tab.index),
                      ),
                    ),
                  Expanded(
                    child: _TabItem(
                      icon: Icons.more_horiz,
                      label: 'More',
                      selected: showMoreAsSelected,
                      badgeCount: 0,
                      onTap: onMore,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final int badgeCount;
  final VoidCallback onTap;

  const _TabItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.badgeCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppTheme.primaryOnLight : AppTheme.textSecondary;

    return Semantics(
      button: true,
      selected: selected,
      label: badgeCount > 0 ? '$label, $badgeCount pending' : label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.s4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: selected ? 52 : 32,
                    height: 28,
                    decoration: BoxDecoration(
                      color: selected
                          ? AppTheme.primaryLight
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    alignment: Alignment.center,
                    child: Icon(icon, size: 20, color: color),
                  ),
                  if (badgeCount > 0)
                    Positioned(
                      right: -8,
                      top: -4,
                      child: _CountBadge(count: badgeCount),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTheme.bodyFontFamily,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
