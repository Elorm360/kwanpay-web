import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// "Kwan" means road. KwanPay's logo is a road from a filled dot (where money
/// starts) to an open ring (where it lands), and so are these controls.

const _roadWidth = 290.0;

/// A road drawn in a 290-wide space, scaled to fit.
class _Shape {
  final double height;
  final double thickness;
  final double coin;
  final Path path;

  _Shape(this.height, this.thickness, this.coin, this.path);

  static final send = _Shape(
    246,
    48,
    27,
    Path()
      ..moveTo(36, 212)
      ..cubicTo(46, 118, 130, 158, 156, 92)
      ..cubicTo(174, 46, 214, 36, 252, 36),
  );

  late final _metric = path.computeMetrics().first;

  Offset at(double t) => _metric.getTangentForOffset(_metric.length * t.clamp(0.0, 1.0))!.position;

  /// The place on the road closest to [point], looking near [from] only, so
  /// the coin follows the road and never jumps across a bend.
  double nearest(Offset point, double from) {
    var best = from;
    var distance = double.infinity;
    for (var i = -30; i <= 30; i++) {
      final t = (from + i / 100).clamp(0.0, 1.0);
      final d = (at(t) - point).distance;
      if (d < distance) {
        distance = d;
        best = t;
      }
    }
    return best;
  }
}

class _RoadPainter extends CustomPainter {
  final _Shape shape;
  final double t;

  const _RoadPainter(this.shape, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _roadWidth);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      shape.path,
      line
        ..color = AppColors.markTile
        ..strokeWidth = shape.thickness,
    );
    final amber = Paint()..color = AppColors.accent;
    final metric = shape._metric;
    for (var d = 12.0; d < metric.length - 10; d += 11) {
      canvas.drawCircle(metric.getTangentForOffset(d)!.position, 1.4, amber);
    }
    if (t > 0) {
      canvas.drawPath(
        metric.extractPath(0, metric.length * t),
        line
          ..color = AppColors.accent
          ..strokeWidth = 12,
      );
    }
    canvas.drawCircle(shape.at(0), 8, amber);
    canvas.drawCircle(shape.at(1), 13, Paint()..color = AppColors.primary);
    canvas.drawCircle(
      shape.at(1),
      13,
      line
        ..color = AppColors.accent
        ..strokeWidth = 6,
    );

    final coin = shape.at(t);
    canvas.drawCircle(coin, shape.coin, amber);
    final arrow = line
      ..color = AppColors.primary
      ..strokeWidth = 3.2;
    canvas.drawLine(coin + const Offset(-7, 7), coin + const Offset(7, -7), arrow);
    canvas.drawPath(
      Path()
        ..moveTo(coin.dx - 4, coin.dy - 7)
        ..lineTo(coin.dx + 7, coin.dy - 7)
        ..lineTo(coin.dx + 7, coin.dy + 4),
      arrow,
    );
  }

  @override
  bool shouldRepaint(_RoadPainter old) => old.t != t || old.shape != shape;
}

/// Slide the coin from you to them to send. Nothing happens unless it
/// reaches the ring. Screen readers, and anyone who prefers it, get a button.
class RoadSlider extends StatefulWidget {
  /// Shown on the button, e.g. "Send 2.50 USDC".
  final String label;
  final bool busy;

  /// Completes when the attempt is over. If the screen is still here then,
  /// it didn't happen, and the coin rolls back.
  final Future<void> Function() onSend;

  const RoadSlider({super.key, required this.label, required this.busy, required this.onSend});

  @override
  State<RoadSlider> createState() => _RoadSliderState();
}

class _RoadSliderState extends State<RoadSlider> with SingleTickerProviderStateMixin {
  static const _buttonKey = 'send_with_button';

  late final _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
  double _t = 0;
  double _from = 0;
  bool _dragging = false;
  bool _button = false;

  @override
  void initState() {
    super.initState();
    _back.addListener(() => setState(() => _t = _from * (1 - Curves.easeOutCubic.transform(_back.value))));
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) setState(() => _button = prefs.getBool(_buttonKey) ?? false);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  void _goBack() {
    _from = _t;
    _back.forward(from: 0);
  }

  bool _onCoin(Offset local, double scale) =>
      !widget.busy && (local / scale - _Shape.send.at(_t)).distance < 48;

  Future<void> _release() async {
    if (!_dragging) return;
    _dragging = false;
    if (_t < 0.94) return _goBack();
    setState(() => _t = 1);
    HapticFeedback.mediumImpact();
    await widget.onSend();
    if (mounted) _goBack();
  }

  Future<void> _toggle() async {
    setState(() => _button = !_button);
    try {
      await (await SharedPreferences.getInstance()).setBool(_buttonKey, _button);
    } catch (_) {
      // It still applies this time.
    }
  }

  @override
  Widget build(BuildContext context) {
    final button = _button || MediaQuery.accessibleNavigationOf(context);
    return Column(
      children: [
        ExcludeSemantics(
          child: LayoutBuilder(builder: (context, box) {
            final width = math.min(box.maxWidth, 380.0);
            final scale = width / _roadWidth;
            return RawGestureDetector(
              key: const Key('road-slider'),
              behavior: HitTestBehavior.opaque,
              gestures: {
                _CoinDrag: GestureRecognizerFactoryWithHandlers<_CoinDrag>(_CoinDrag.new, (drag) {
                  drag
                    ..onCoin = ((local) => !button && _onCoin(local, scale))
                    ..onStart = (_) {
                      _dragging = true;
                      _back.stop();
                    }
                    ..onUpdate = (d) {
                      if (_dragging) setState(() => _t = _Shape.send.nearest(d.localPosition / scale, _t));
                    }
                    ..onEnd = ((_) => _release())
                    ..onCancel = _release;
                }),
              },
              child: CustomPaint(
                size: Size(width, _Shape.send.height * scale),
                painter: _RoadPainter(_Shape.send, widget.busy ? 1 : _t),
              ),
            );
          }),
        ),
        if (button) ...[
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: widget.busy ? null : widget.onSend,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: AppColors.primary,
                disabledBackgroundColor: AppColors.markTile,
                disabledForegroundColor: Colors.white70,
                minimumSize: const Size.fromHeight(56),
                textStyle: AppTextStyles.button,
              ),
              child: Text(widget.busy ? 'Sending…' : widget.label),
            ),
          ),
        ],
        if (!MediaQuery.accessibleNavigationOf(context))
          TextButton(
            onPressed: widget.busy ? null : _toggle,
            child: Text(
              _button ? 'Slide to send instead' : 'Use a button instead',
              style: AppTextStyles.caption.copyWith(color: Colors.white70),
            ),
          ),
      ],
    );
  }
}

/// Takes a touch only if it starts on the coin, so a stray one can't send
/// money, and takes it at once, so the page doesn't scroll instead.
class _CoinDrag extends PanGestureRecognizer {
  bool Function(Offset local) onCoin = (_) => false;

  @override
  bool isPointerAllowed(PointerEvent event) => onCoin(event.localPosition) && super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

/// One stop on a road down the page: a way to pay, or a past payment.
class RoadStop extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Filled for money coming in, a ring for money going out.
  final bool filled;
  final bool last;

  const RoadStop({
    super.key,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
    this.filled = false,
    this.last = false,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(14),
    child: CustomPaint(
      painter: _StopPainter(filled: filled, last: last),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(36, 10, 4, 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTextStyles.caption),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            trailing ?? const Icon(Icons.arrow_forward_rounded, size: 20, color: AppColors.textSecondary),
          ],
        ),
      ),
    ),
  );
}

class _StopPainter extends CustomPainter {
  final bool filled;
  final bool last;
  const _StopPainter({required this.filled, required this.last});

  @override
  void paint(Canvas canvas, Size size) {
    const centre = Offset(12, 21);
    if (!last) {
      canvas.drawLine(
        centre + const Offset(0, 8),
        Offset(12, size.height + 13),
        Paint()
          ..color = AppColors.roadLine
          ..strokeWidth = 3,
      );
    }
    if (filled) {
      canvas.drawCircle(centre, 8, Paint()..color = AppColors.accent);
    } else {
      canvas.drawCircle(
        centre,
        6.5,
        Paint()
          ..color = AppColors.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5,
      );
    }
  }

  @override
  bool shouldRepaint(_StopPainter old) => old.filled != filled || old.last != last;
}

/// "Soon", on a stop that can't be used yet.
class SoonBadge extends StatelessWidget {
  const SoonBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: AppColors.accent.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      'Soon',
      style: AppTextStyles.caption.copyWith(color: AppColors.accentInk, fontWeight: FontWeight.w700),
    ),
  );
}
