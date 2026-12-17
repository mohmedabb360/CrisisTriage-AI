import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// CrisisTriage-AI kalkan + bina + kırmızı tarama çizgisi vektör logosu.
class CrisisLogo extends StatelessWidget {
  const CrisisLogo({
    super.key,
    this.size = 64,
    this.showContainer = true,
  });

  final double size;
  final bool showContainer;

  @override
  Widget build(BuildContext context) {
    final mark = CustomPaint(
      size: Size(size * 0.6, size * 0.6),
      painter: const _CrisisLogoPainter(),
    );

    if (!showContainer) {
      return mark;
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(size * 0.25),
        border: Border.all(color: const Color(0xFFCBD5E1)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryText.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(child: mark),
    );
  }
}

class _CrisisLogoPainter extends CustomPainter {
  const _CrisisLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 40.0;
    final sy = size.height / 40.0;

    final shieldPath = Path()
      ..moveTo(20 * sx, 3 * sy)
      ..lineTo(6 * sx, 8.5 * sy)
      ..lineTo(6 * sx, 19.5 * sy)
      ..cubicTo(
        6 * sx,
        28.4 * sy,
        11.97 * sx,
        36.55 * sy,
        20 * sx,
        39 * sy,
      )
      ..cubicTo(
        28.03 * sx,
        36.55 * sy,
        34 * sx,
        28.4 * sy,
        34 * sx,
        19.5 * sy,
      )
      ..lineTo(34 * sx, 8.5 * sy)
      ..close();

    final shieldFill = Paint()
      ..color = AppColors.background
      ..style = PaintingStyle.fill;
    canvas.drawPath(shieldPath, shieldFill);

    final shieldStroke = Paint()
      ..color = AppColors.primaryText
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2 * sx
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(shieldPath, shieldStroke);

    final buildingPath = Path()
      ..moveTo(14 * sx, 27 * sy)
      ..lineTo(14 * sx, 15 * sy)
      ..lineTo(20 * sx, 12 * sy)
      ..lineTo(26 * sx, 15 * sy)
      ..lineTo(26 * sx, 27 * sy)
      ..close();

    final buildingStroke = Paint()
      ..color = AppColors.primaryText
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8 * sx
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(buildingPath, buildingStroke);

    final doorPath = Path()
      ..moveTo(18 * sx, 27 * sy)
      ..lineTo(18 * sx, 22 * sy)
      ..lineTo(22 * sx, 22 * sy)
      ..lineTo(22 * sx, 27 * sy);
    canvas.drawPath(doorPath, buildingStroke);

    final scanLine = Paint()
      ..color = AppColors.emergencyRed
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 * sx
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(8 * sx, 20 * sy),
      Offset(32 * sx, 20 * sy),
      scanLine,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
