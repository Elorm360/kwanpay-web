import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'primary_button.dart';
import 'road.dart';

/// Every pop-up in the app: a panel that slides up from the bottom.
/// Completes with null if it's closed without choosing.
Future<T?> showRoadSheet<T>(
  BuildContext context, {
  required String title,
  String? message,
  required List<Widget> Function(BuildContext sheet) children,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (sheet) => Padding(
    // Stay above the keyboard.
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(title, style: AppTextStyles.title.copyWith(fontSize: 24))),
            if (message != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                message,
                style: AppTextStyles.body.copyWith(color: AppColors.textSecondary, height: 1.4),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            ...children(sheet),
          ],
        ),
      ),
    ),
  ),
);

/// Asks a yes or no question. Null if it was closed without answering.
Future<bool?> confirmSheet(
  BuildContext context, {
  required String title,
  required String message,
  required String yes,
  required String no,
  bool danger = false,
}) => showRoadSheet<bool>(
  context,
  title: title,
  message: message,
  children: (sheet) => [
    if (danger)
      FilledButton(
        onPressed: () => Navigator.pop(sheet, true),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.error,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(56),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          textStyle: AppTextStyles.button.copyWith(fontFamily: 'Geist'),
        ),
        child: Text(yes),
      )
    else
      PrimaryButton(text: yes, onPressed: () => Navigator.pop(sheet, true)),
    const SizedBox(height: AppSpacing.sm),
    TextButton(
      onPressed: () => Navigator.pop(sheet, false),
      style: TextButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        foregroundColor: AppColors.textPrimary,
      ),
      child: Text(no),
    ),
  ],
);

/// One choice in [showRoadOptions]. Without [onTap] it isn't ready: "Soon".
class RoadOption {
  final IconData icon;
  final String title;
  final String subtitle;
  final Future<void> Function()? onTap;

  const RoadOption({required this.icon, required this.title, required this.subtitle, this.onTap});
}

/// A menu whose choices are stops on a road. Completes once the chosen one
/// has finished: true if something was chosen.
Future<bool> showRoadOptions(
  BuildContext context, {
  required String title,
  String? message,
  required List<RoadOption> options,
}) async {
  final picked = await showRoadSheet<RoadOption>(
    context,
    title: title,
    message: message,
    children: (sheet) => [
      for (final (i, option) in options.indexed)
        _Arrive(
          index: i,
          child: _OptionRow(
            option: option,
            first: i == 0,
            last: i == options.length - 1,
            onTap: option.onTap == null ? null : () => Navigator.pop(sheet, option),
          ),
        ),
    ],
  );
  await picked?.onTap?.call();
  return picked != null;
}

/// Each stop follows the one above it into place.
class _Arrive extends StatelessWidget {
  final int index;
  final Widget child;
  const _Arrive({required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 260 + 70 * index),
      curve: Curves.easeOutCubic,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 22 * (1 - t)), child: child),
      ),
      child: child,
    );
  }
}

class _OptionRow extends StatelessWidget {
  final RoadOption option;
  final bool first;
  final bool last;
  final VoidCallback? onTap;

  const _OptionRow({required this.option, required this.first, required this.last, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final ready = onTap != null;
    return Semantics(
      button: ready,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: CustomPaint(
          painter: _OptionRoad(first: first, last: last),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: ready ? AppColors.accentTint : AppColors.paper,
                  ),
                  child: Icon(
                    option.icon,
                    size: 23,
                    color: ready ? AppColors.accentInk : AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        option.title,
                        style: AppTextStyles.body.copyWith(
                          fontWeight: FontWeight.w600,
                          color: ready ? AppColors.textPrimary : AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(option.subtitle, style: AppTextStyles.caption),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                if (ready)
                  const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary)
                else
                  const SoonBadge(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OptionRoad extends CustomPainter {
  final bool first;
  final bool last;
  const _OptionRoad({required this.first, required this.last});

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    canvas.drawLine(
      Offset(24, first ? middle : 0),
      Offset(24, last ? middle : size.height),
      Paint()
        ..color = AppColors.roadLine
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_OptionRoad old) => old.first != first || old.last != last;
}
