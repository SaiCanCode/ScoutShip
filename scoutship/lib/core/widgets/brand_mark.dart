import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';

/// Rounded green square with a compass needle (specification section 5.1).
///
/// Drawn with a painter so the app needs no image asset.
class BrandMark extends StatelessWidget {
  final double size;

  const BrandMark({super.key, this.size = 30});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Scoutship',
      image: true,
      excludeSemantics: true,
      child: CustomPaint(
        size: Size.square(size),
        painter: _CompassPainter(),
      ),
    );
  }
}

class _CompassPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final rect = Offset.zero & Size.square(side);
    final radius = Radius.circular(side * 0.28);

    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, radius),
      Paint()..color = AppTheme.primary,
    );

    final centre = Offset(side / 2, side / 2);
    final north = Path()
      ..moveTo(centre.dx, side * 0.18)
      ..lineTo(centre.dx + side * 0.13, centre.dy + side * 0.02)
      ..lineTo(centre.dx - side * 0.13, centre.dy + side * 0.02)
      ..close();
    canvas.drawPath(north, Paint()..color = Colors.white);

    final south = Path()
      ..moveTo(centre.dx, side * 0.82)
      ..lineTo(centre.dx + side * 0.13, centre.dy - side * 0.02)
      ..lineTo(centre.dx - side * 0.13, centre.dy - side * 0.02)
      ..close();
    canvas.drawPath(
      south,
      Paint()..color = Colors.white.withValues(alpha: 0.55),
    );

    canvas.drawCircle(
      centre,
      side * 0.055,
      Paint()..color = AppTheme.primary,
    );
  }

  @override
  bool shouldRepaint(covariant _CompassPainter oldDelegate) => false;
}
