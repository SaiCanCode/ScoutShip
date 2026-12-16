import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';

/// Shimmering placeholder used while content loads (specification 3.6).
///
/// A muted shimmer that stops and renders a flat block when the platform asks
/// for reduced motion.
class SkeletonBox extends StatefulWidget {
  final double? width;
  final double height;
  final BorderRadius? borderRadius;

  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius,
  });

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.of(context).disableAnimations;
    if (_reduceMotion) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius =
        widget.borderRadius ?? BorderRadius.circular(AppRadius.card);

    if (_reduceMotion) {
      return _box(radius, AppTheme.surfaceMuted);
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final shift = _controller.value * 2.4 - 1.2;
        return _box(
          radius,
          null,
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment(shift - 1, 0),
              end: Alignment(shift + 1, 0),
              colors: const [
                AppTheme.surfaceMuted,
                AppTheme.border,
                AppTheme.surfaceMuted,
              ],
              stops: const [0.25, 0.5, 0.75],
            ),
          ),
        );
      },
    );
  }

  Widget _box(BorderRadius radius, Color? color, {BoxDecoration? decoration}) {
    return Container(
      width: widget.width,
      height: widget.height,
      decoration: decoration ??
          BoxDecoration(
            color: color ?? AppTheme.surfaceMuted,
            borderRadius: radius,
          ),
    );
  }
}
