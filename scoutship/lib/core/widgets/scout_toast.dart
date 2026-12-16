import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:scoutship/core/breakpoints/scout_breakpoints.dart';
import 'package:scoutship/core/theme/app_theme.dart';

/// Kind of feedback a [showScoutToast] call represents.
enum ScoutToastKind { success, error, info, warning }

/// Shows a dark, bottom-centred toast that confirms a state change.
///
/// The message is announced to screen readers. The toast never holds the
/// only copy of important information: blocking errors stay inline with
/// [InlineBanner]. At most three toasts are visible; the oldest is dropped
/// when a fourth arrives.
///
/// A toast needs either a [message] or a [title]. Passing only a [title]
/// gives a compact one-line toast, which is what most confirmations use.
///
/// An optional [actionLabel] and [onAction] turn the toast into an undo
/// affordance, as the Alerts delete flow requires.
void showScoutToast(
  BuildContext context,
  String? message, {
  ScoutToastKind kind = ScoutToastKind.success,
  String? title,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 4),
}) {
  assert(
    title != null || (message != null && message.trim().isNotEmpty),
    'A toast needs a title or a message.',
  );
  _ToastHost.show(
    context,
    kind: kind,
    message: message,
    title: title,
    actionLabel: actionLabel,
    onAction: onAction,
    duration: duration,
  );
}

@immutable
class _ToastItem {
  final int id;
  final ScoutToastKind kind;
  final String? message;
  final String? title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Duration duration;

  const _ToastItem({
    required this.id,
    required this.kind,
    required this.message,
    required this.title,
    required this.actionLabel,
    required this.onAction,
    required this.duration,
  });
}

class _ToastHost {
  static final ValueNotifier<List<_ToastItem>> _items = ValueNotifier(const []);
  static OverlayEntry? _entry;
  static OverlayState? _overlay;
  static int _nextId = 0;

  static void show(
    BuildContext context, {
    required ScoutToastKind kind,
    String? message,
    String? title,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 4),
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    if (_entry == null || !identical(_overlay, overlay)) {
      _entry?.remove();
      _overlay = overlay;
      final entry = OverlayEntry(builder: (_) => const _ToastLayer());
      _entry = entry;
      overlay.insert(entry);
    }

    final updated = [
      ..._items.value,
      _ToastItem(
        id: _nextId++,
        kind: kind,
        message: message,
        title: title,
        actionLabel: actionLabel,
        onAction: onAction,
        duration: duration,
      ),
    ];
    while (updated.length > 3) {
      updated.removeAt(0);
    }
    _items.value = updated;

    final direction = Directionality.maybeOf(context) ?? TextDirection.ltr;
    final spoken = [if (title != null) title, if (message != null) message]
        .whereType<String>()
        .join('. ');
    final view = View.maybeOf(context);
    if (view != null) {
      SemanticsService.sendAnnouncement(view, spoken, direction);
    }
  }

  static void dismiss(int id) {
    final updated =
        _items.value.where((item) => item.id != id).toList(growable: false);
    _items.value = updated;
    if (updated.isEmpty) {
      _entry?.remove();
      _entry = null;
      _overlay = null;
    }
  }
}

class _ToastLayer extends StatelessWidget {
  const _ToastLayer();

  @override
  Widget build(BuildContext context) {
    // Phone: 86 px above the bottom edge so the toast floats above the tab
    // bar. Tablet and desktop: 24 px above the bottom edge.
    final compact = ScoutBreakpoints.isCompact(context);
    final bottomOffset = compact ? 86.0 : 24.0;

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: SafeArea(
        top: false,
        minimum: EdgeInsets.fromLTRB(
          AppSpace.s16,
          0,
          AppSpace.s16,
          bottomOffset,
        ),
        child: ValueListenableBuilder<List<_ToastItem>>(
          valueListenable: _ToastHost._items,
          builder: (context, items, _) {
            // Newest at the bottom.
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.s10),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: _ToastView(
                        key: ValueKey(item.id),
                        item: item,
                        onDismiss: () => _ToastHost.dismiss(item.id),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ToastView extends StatefulWidget {
  final _ToastItem item;
  final VoidCallback onDismiss;

  const _ToastView({
    super.key,
    required this.item,
    required this.onDismiss,
  });

  @override
  State<_ToastView> createState() => _ToastViewState();
}

class _ToastViewState extends State<_ToastView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.item.duration,
  );

  late final Animation<double> _entrance = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.12, curve: Curves.easeOut),
  );

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onDismiss();
      }
    });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (Color color, IconData icon) = switch (widget.item.kind) {
      ScoutToastKind.success => (AppTheme.toastSuccess, Icons.check),
      ScoutToastKind.error => (AppTheme.toastError, Icons.close),
      ScoutToastKind.info => (AppTheme.toastInfo, Icons.info_outline),
      ScoutToastKind.warning => (
          AppTheme.toastWarning,
          Icons.warning_amber_outlined,
        ),
    };

    final reduceMotion = MediaQuery.of(context).disableAnimations;

    final content = Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 8, 14),
        decoration: BoxDecoration(
          color: AppTheme.textPrimary,
          borderRadius: BorderRadius.circular(AppRadius.toast),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 32,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(AppRadius.control),
                  ),
                  child: Icon(icon, size: 18, color: color),
                ),
                const SizedBox(width: AppSpace.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.item.title != null &&
                          widget.item.title!.trim().isNotEmpty) ...[
                        Text(
                          widget.item.title!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: AppTheme.bodyFontFamily,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.surface,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                      ],
                      if (widget.item.message != null &&
                          widget.item.message!.trim().isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          widget.item.message!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTheme.bodyFontFamily,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.surface.withValues(alpha: 0.72),
                            height: 1.4,
                          ),
                        ),
                      ],
                      if (widget.item.actionLabel != null) ...[
                        const SizedBox(height: AppSpace.s8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () {
                              widget.item.onAction?.call();
                              widget.onDismiss();
                            },
                            style: TextButton.styleFrom(
                              minimumSize: const Size(0, 36),
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpace.s8,
                              ),
                              foregroundColor: AppTheme.surface,
                              textStyle: const TextStyle(
                                fontFamily: AppTheme.bodyFontFamily,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            child: Text(widget.item.actionLabel!),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  onPressed: widget.onDismiss,
                  tooltip: 'Dismiss',
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  icon: Icon(
                    Icons.close,
                    size: 18,
                    color: AppTheme.surface.withValues(alpha: 0.60),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s8),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  return LinearProgressIndicator(
                    value: 1 - _controller.value,
                    minHeight: 3,
                    backgroundColor: AppTheme.surface.withValues(alpha: 0.12),
                    color: color,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );

    if (reduceMotion) return content;

    return FadeTransition(
      opacity: _entrance,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.12),
          end: Offset.zero,
        ).animate(_entrance),
        child: content,
      ),
    );
  }
}
