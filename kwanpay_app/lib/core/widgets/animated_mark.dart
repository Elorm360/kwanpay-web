import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// The KwanPay mark (same geometry as assets/images/kwanpay_mark.svg,
/// 64 x 64), with a point of light that travels the route from start to
/// destination as [travel] goes from 0 to 1: the path a payment takes.
/// The mark itself is always whole, so it matches the launch screen.
class AnimatedKwanPayMark extends StatelessWidget {
  final double size;

  /// Position of the travelling light along the route, 0 to 1. Outside
  /// that range, no light is drawn.
  final double travel;

  /// Strength of the glow around the tile, 0 to 1.
  final double glow;

  const AnimatedKwanPayMark({super.key, this.size = 96, this.travel = -1, this.glow = 0});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.markTile,
        borderRadius: BorderRadius.circular(size * 0.25),
        boxShadow: [
          if (glow > 0)
            BoxShadow(
              color: AppColors.accent.withValues(alpha: 0.22 * glow),
              blurRadius: size * 0.7,
              spreadRadius: size * 0.02,
            ),
        ],
      ),
      child: CustomPaint(painter: _MarkPainter(travel)),
    );
  }
}

class _MarkPainter extends CustomPainter {
  final double travel;

  _MarkPainter(this.travel);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 64;
    final accent = Paint()..color = AppColors.accent;

    final route = Path()
      ..moveTo(16 * s, 50 * s)
      ..cubicTo(18 * s, 34 * s, 30 * s, 40 * s, 34 * s, 28 * s)
      ..cubicTo(37 * s, 18 * s, 44 * s, 16 * s, 48 * s, 16 * s);
    canvas.drawPath(
      route,
      Paint()
        ..color = AppColors.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5 * s
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(Offset(16 * s, 50 * s), 4.5 * s, accent);

    // The destination ring brightens as the light arrives.
    final arriving = travel < 0 ? 0.0 : ((travel - 0.8) / 0.2).clamp(0.0, 1.0);
    canvas.drawCircle(
      Offset(48 * s, 16 * s),
      6 * s,
      Paint()
        ..color = Color.lerp(AppColors.accent, const Color(0xFFFFE2BF), arriving)!
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5 * s,
    );

    if (travel < 0 || travel > 1) return;
    final metric = route.computeMetrics().first;
    final point = metric.getTangentForOffset(metric.length * travel)!.position;
    // Fade in at the start and out on arrival.
    final strength = (travel < 0.12 ? travel / 0.12 : travel > 0.88 ? (1 - travel) / 0.12 : 1.0).clamp(0.0, 1.0);
    canvas.drawCircle(
      point,
      7 * s,
      Paint()
        ..color = const Color(0xFFFFE2BF).withValues(alpha: 0.45 * strength)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 * s),
    );
    canvas.drawCircle(point, 2.4 * s, Paint()..color = Colors.white.withValues(alpha: strength));
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.travel != travel;
}
