import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// A premium steaming-bowl food loader animation widget for OrderBhojan.
/// Renders an authentic clay/ceramic bowl with smooth rising steam wisps.
class BhojanFoodLoader extends StatefulWidget {
  final double size;
  final String? message;
  final Color? color;

  const BhojanFoodLoader({
    super.key,
    this.size = 54,
    this.message,
    this.color,
  });

  @override
  State<BhojanFoodLoader> createState() => _BhojanFoodLoaderState();
}

class _BhojanFoodLoaderState extends State<BhojanFoodLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = widget.color ?? BhojanColors.oliveGreen;

    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            return CustomPaint(
              size: Size(widget.size, widget.size),
              painter: _SteamingBowlPainter(
                progress: _controller.value,
                color: primaryColor,
              ),
            );
          },
        ),
        if (widget.message != null) ...[
          const SizedBox(height: 12),
          Text(
            widget.message!,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: BhojanColors.onSurfaceVariant.withValues(alpha: 0.85),
              letterSpacing: 0.2,
            ),
          ),
        ],
      ],
    );
  }
}

class _SteamingBowlPainter extends CustomPainter {
  final double progress;
  final Color color;

  _SteamingBowlPainter({
    required this.progress,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Draw Bowl
    final bowlPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final rimPaint = Paint()
      ..color = color.withValues(alpha: 0.9)
      ..strokeWidth = w * 0.06
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final bowlTop = h * 0.52;
    final bowlBottom = h * 0.88;
    final bowlWidth = w * 0.72;
    final bowlLeft = (w - bowlWidth) / 2;

    // Base stand
    final baseRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.92),
        width: bowlWidth * 0.44,
        height: h * 0.08,
      ),
      Radius.circular(w * 0.03),
    );
    canvas.drawRRect(baseRect, bowlPaint);

    // Ceramic Bowl Body (semi-circle curve)
    final bowlPath = Path()
      ..moveTo(bowlLeft, bowlTop)
      ..quadraticBezierTo(
        bowlLeft,
        bowlBottom,
        w * 0.5,
        bowlBottom,
      )
      ..quadraticBezierTo(
        bowlLeft + bowlWidth,
        bowlBottom,
        bowlLeft + bowlWidth,
        bowlTop,
      )
      ..close();

    canvas.drawPath(bowlPath, bowlPaint);

    // Bowl Rim
    canvas.drawLine(
      Offset(bowlLeft - w * 0.02, bowlTop),
      Offset(bowlLeft + bowlWidth + w * 0.02, bowlTop),
      rimPaint,
    );

    // Warm Food Glimmer / Garnish accent inside bowl
    final accentPaint = Paint()
      ..color = BhojanColors.goldAccent.withValues(alpha: 0.85)
      ..strokeWidth = w * 0.05
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset(w * 0.42, bowlTop + h * 0.06),
      Offset(w * 0.58, bowlTop + h * 0.06),
      accentPaint,
    );

    // Draw 3 Rising Steam Wisps
    _drawSteamWisp(canvas, size, xOffsetPercent: 0.35, phaseOffset: 0.0);
    _drawSteamWisp(canvas, size, xOffsetPercent: 0.50, phaseOffset: 0.33);
    _drawSteamWisp(canvas, size, xOffsetPercent: 0.65, phaseOffset: 0.66);
  }

  void _drawSteamWisp(
    Canvas canvas,
    Size size, {
    required double xOffsetPercent,
    required double phaseOffset,
  }) {
    final w = size.width;
    final h = size.height;

    // Compute cycle progress for this wisp
    final t = (progress + phaseOffset) % 1.0;

    // Steam rises from bowlTop up toward 0
    final startY = h * 0.48 - (t * (h * 0.42));
    final length = h * 0.18;
    final endY = startY - length;

    // Opacity fades in and fades out near the top
    final double alpha = math.sin(t * math.pi).clamp(0.0, 1.0);
    if (alpha <= 0.05) return;

    final steamPaint = Paint()
      ..color = color.withValues(alpha: alpha * 0.55)
      ..strokeWidth = w * 0.045
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final baseX = w * xOffsetPercent;
    final sway = math.sin((t * 2 * math.pi) + (xOffsetPercent * 10)) * (w * 0.06);

    final steamPath = Path()
      ..moveTo(baseX + sway * 0.3, startY)
      ..cubicTo(
        baseX + sway,
        startY - length * 0.4,
        baseX - sway,
        startY - length * 0.7,
        baseX + (sway * 0.5),
        endY,
      );

    canvas.drawPath(steamPath, steamPaint);
  }

  @override
  bool shouldRepaint(covariant _SteamingBowlPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color;
  }
}
