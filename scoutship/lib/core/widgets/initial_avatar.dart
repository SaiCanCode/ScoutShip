import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';

/// Circular avatar showing one initial (specification section 3.4).
///
/// 34 px circle with the first letter of the email in 14 / 700. The colour
/// comes from a five-colour palette chosen by hashing the email, so one
/// person always gets the same colour.
class InitialAvatar extends StatelessWidget {
  final String email;
  final double size;

  const InitialAvatar({super.key, required this.email, this.size = 34});

  /// Five tints with matching dark text, so the initial always has enough
  /// contrast. The palette lives in the theme layer.
  static const List<Color> palette = AppTheme.avatarTints;

  static const List<Color> foregrounds = AppTheme.avatarTintText;

  @override
  Widget build(BuildContext context) {
    final trimmed = email.trim();
    final initial =
        trimmed.isEmpty ? '?' : trimmed.substring(0, 1).toUpperCase();
    final hash = trimmed.codeUnits.fold<int>(0, (sum, unit) => sum + unit);
    final index = hash % palette.length;

    return Semantics(
      label: trimmed.isEmpty ? 'Account' : 'Account $trimmed',
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: palette[index],
          shape: BoxShape.circle,
        ),
        child: Text(
          initial,
          style: TextStyle(
            fontFamily: AppTheme.bodyFontFamily,
            color: foregrounds[index],
            fontSize: size * 0.41,
            fontWeight: FontWeight.w700,
            height: 1,
          ),
        ),
      ),
    );
  }
}
