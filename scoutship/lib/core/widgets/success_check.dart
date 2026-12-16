import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';

/// The 56 px green check that opens a success panel.
///
/// Shared by the Submit and Feedback confirmations (specification 7.3 and
/// 7.5), which both show "the green check" above a 20 px heading.
class SuccessCheck extends StatelessWidget {
  final double size;

  const SuccessCheck({super.key, this.size = 56});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: AppTheme.successSurface,
        shape: BoxShape.circle,
      ),
      child: Icon(
        Icons.check_rounded,
        color: AppTheme.success,
        size: size * 0.57,
      ),
    );
  }
}
