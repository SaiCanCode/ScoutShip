import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';

enum InlineBannerKind { info, success, warning, error }

/// Inline message tied to the content around it (specification section 3.5).
///
/// Four kinds, each a 12 px radius box with a 20 px icon, 14 px text and
/// 12 by 14 padding. Banners carry persistent information and never replace
/// toasts.
class InlineBanner extends StatelessWidget {
  final InlineBannerKind kind;
  final String message;
  final String? title;
  final Widget? action;
  final VoidCallback? onDismiss;

  const InlineBanner({
    super.key,
    required this.message,
    this.kind = InlineBannerKind.info,
    this.title,
    this.action,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final (Color surface, Color foreground, IconData icon) = switch (kind) {
      InlineBannerKind.info => (
          AppTheme.infoSurface,
          AppTheme.primaryOnLight,
          Icons.info_outline,
        ),
      InlineBannerKind.success => (
          AppTheme.successSurface,
          AppTheme.success,
          Icons.check_circle_outline,
        ),
      InlineBannerKind.warning => (
          AppTheme.warningSurface,
          AppTheme.warning,
          Icons.warning_amber_outlined,
        ),
      InlineBannerKind.error => (
          AppTheme.errorSurface,
          AppTheme.error,
          Icons.error_outline,
        ),
    };

    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.s14,
          vertical: AppSpace.s12,
        ),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: foreground),
            const SizedBox(width: AppSpace.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (title != null && title!.trim().isNotEmpty) ...[
                    Text(
                      title!,
                      style: TextStyle(
                        fontFamily: AppTheme.bodyFontFamily,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: foreground,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: AppSpace.s4),
                  ],
                  Text(
                    message,
                    style: TextStyle(
                      fontFamily: AppTheme.bodyFontFamily,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: foreground,
                      height: 1.45,
                    ),
                  ),
                  if (action != null) ...[
                    const SizedBox(height: AppSpace.s8),
                    action!,
                  ],
                ],
              ),
            ),
            if (onDismiss != null)
              IconButton(
                onPressed: onDismiss,
                tooltip: 'Dismiss',
                constraints: const BoxConstraints(
                  minWidth: AppSize.tapTarget,
                  minHeight: AppSize.tapTarget,
                ),
                icon: Icon(Icons.close, size: 18, color: foreground),
              ),
          ],
        ),
      ),
    );
  }
}
