import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_spacing.dart';

/// KwanPay's dark card, for whatever matters most on a screen. A road runs
/// along the bottom from a filled dot (where money starts) to a ring (where
/// it lands). A light travels it when the card appears and whenever [pulse]
/// changes, such as a new balance.
class RoadCard extends StatefulWidget {
  final Widget child;
  final Object? pulse;

  /// False for cards full of text: only the faint lines, no road.
  final bool road;
  final EdgeInsets padding;

  const RoadCard({
    super.key,
    required this.child,
    this.pulse,
    this.road = true,
    this.padding = const EdgeInsets.fromLTRB(22, 20, 22, 22),
  });

  /// Room the road needs under the content.
  static const roadSpace = 72.0;

  @override
  State<RoadCard> createState() => _RoadCardState();
}

class _RoadCardState extends State<RoadCard> with SingleTickerProviderStateMixin {
  late final _light = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _travel());
  }

  @override
  void didUpdateWidget(RoadCard old) {
    super.didUpdateWidget(old);
    if (old.pulse != widget.pulse) _travel();
  }

  @override
  void dispose() {
    _light.dispose();
    super.dispose();
  }

  void _travel() {
    if (!mounted || !widget.road || MediaQuery.disableAnimationsOf(context)) return;
    _light.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(AppRadius.extraLarge),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF2B3258), AppColors.primary, Color(0xFF161A31)],
        stops: [0, 0.55, 1],
      ),
      boxShadow: AppShadows.raised,
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.extraLarge),
      child: CustomPaint(
        painter: _RoadCardPainter(_light, road: widget.road),
        child: Padding(
          padding: widget.road
              ? widget.padding.copyWith(bottom: widget.padding.bottom + RoadCard.roadSpace)
              : widget.padding,
          child: SizedBox(width: double.infinity, child: widget.child),
        ),
      ),
    ),
  );
}

class _RoadCardPainter extends CustomPainter {
  final Animation<double> light;
  final bool road;

  _RoadCardPainter(this.light, {required this.road}) : super(repaint: light);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final b = size.height;
    final path = Path()
      ..moveTo(-24, b - 30)
      ..cubicTo(w * .30, b - 30, w * .38, b - 34, w * .55, b - 58)
      ..cubicTo(w * .70, b - 80, w * .80, b - 86, w + 24, b - 86);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Hills beside the road, like the lines on a map.
    for (var i = 1; i <= 6; i++) {
      canvas.drawPath(
        path.shift(Offset(i * 7, -14.0 - i * 21)),
        line
          ..color = Colors.white.withValues(alpha: .055 - i * .006)
          ..strokeWidth = 1.2,
      );
    }
    if (!road) return;

    canvas.drawPath(
      path,
      line
        ..color = const Color(0xFF3A4370)
        ..strokeWidth = 32,
    );
    canvas.drawPath(
      path,
      line
        ..color = const Color(0xFF2A3154)
        ..strokeWidth = 29,
    );

    final metric = path.computeMetrics().first;
    final start = _at(metric, 34);
    final end = _at(metric, w - 36);
    for (var d = 0.0; d < metric.length; d += 15) {
      final onTheWay = d > start + 10 && d + 7 < end - 12;
      canvas.drawPath(
        metric.extractPath(d, d + 7),
        line
          ..color = onTheWay ? AppColors.accent : Colors.white.withValues(alpha: .10)
          ..strokeWidth = 2,
      );
    }

    final t = Curves.easeInOutCubic.transform(light.value);
    final travelling = light.value > 0 && light.value < 1;
    if (travelling) {
      final here = start + (end - start) * t;
      canvas.drawPath(
        metric.extractPath((here - 70).clamp(start, here), here),
        line
          ..color = const Color(0xFFFFC27A)
          ..strokeWidth = 4,
      );
      final position = metric.getTangentForOffset(here)!.position;
      canvas.drawCircle(
        position,
        13,
        Paint()
          ..color = const Color(0x99FFB45C)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      canvas.drawCircle(position, 6, Paint()..color = const Color(0xFFFFE2BC));
    }

    canvas.drawCircle(metric.getTangentForOffset(start)!.position, 7, Paint()..color = AppColors.accent);
    final ring = metric.getTangentForOffset(end)!.position;
    canvas.drawCircle(ring, 8, Paint()..color = AppColors.primary);
    canvas.drawCircle(
      ring,
      8,
      line
        ..color = AppColors.accent
        ..strokeWidth = 4,
    );
  }

  /// How far along the road its [x] is. The road only ever goes right.
  static double _at(ui.PathMetric metric, double x) {
    var low = 0.0, high = metric.length;
    for (var i = 0; i < 20; i++) {
      final middle = (low + high) / 2;
      metric.getTangentForOffset(middle)!.position.dx < x ? low = middle : high = middle;
    }
    return low;
  }

  @override
  bool shouldRepaint(_RoadCardPainter old) => old.road != road;
}

/// A white panel for lists, matching [RoadCard]'s shape.
class RoadPanel extends StatelessWidget {
  final Widget child;
  const RoadPanel({super.key, required this.child});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(AppRadius.large),
      boxShadow: AppShadows.card,
    ),
    child: Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.large),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: const EdgeInsets.all(AppSpacing.md), child: child),
    ),
  );
}

/// A small label on a [RoadCard], such as "Test money".
class CardPill extends StatelessWidget {
  final String text;
  const CardPill(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .10),
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Text(
      text,
      style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
    ),
  );
}
