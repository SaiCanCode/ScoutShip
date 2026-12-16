import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';

/// The surface used by every raised block of content (specification 3.6).
///
/// Cards stay flat with a 1 px border and no shadow. When [onTap] is set on a
/// wide layout, hovering turns the border primary, lifts the card by 3 px
/// and adds a faint green shadow (0 12px 28px at 14% primary). Motion is
/// skipped when the platform asks for reduced motion.
class AppCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool hoverLift;
  final Color? backgroundColor;
  final BorderRadius? borderRadius;

  /// When true the child is clipped to the card's rounded corners, which a
  /// card needs when its first and last blocks are flush with the edge (the
  /// review card's screenshot and actions).
  final bool clip;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpace.s20),
    this.onTap,
    this.hoverLift = true,
    this.backgroundColor,
    this.borderRadius,
    this.clip = false,
  });

  @override
  State<AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<AppCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final interactive = widget.onTap != null;
    final lifted =
        interactive && widget.hoverLift && _hovered && !reduceMotion;
    final radius = widget.borderRadius ?? BorderRadius.circular(AppRadius.card);

    return MouseRegion(
      cursor: interactive ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, lifted ? -3 : 0, 0),
        decoration: BoxDecoration(
          color: widget.backgroundColor ?? AppTheme.surface,
          borderRadius: radius,
          border: Border.all(
            color: lifted
                ? AppTheme.primary.withValues(alpha: 0.35)
                : AppTheme.border,
          ),
          boxShadow: lifted
              ? [
                  BoxShadow(
                    color: AppTheme.primary.withValues(alpha: 0.14),
                    blurRadius: 28,
                    offset: const Offset(0, 12),
                  ),
                ]
              : const [],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: radius,
            child: widget.clip
                ? ClipRRect(
                    borderRadius: radius,
                    child: Padding(
                      padding: widget.padding,
                      child: widget.child,
                    ),
                  )
                : Padding(padding: widget.padding, child: widget.child),
          ),
        ),
      ),
    );
  }
}
