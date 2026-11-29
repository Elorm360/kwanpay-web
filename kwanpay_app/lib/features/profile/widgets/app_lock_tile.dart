import 'package:flutter/material.dart';

import '../../../core/services/app_lock_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/theme_colors.dart';

/// Profile switch for fingerprint or face unlock. Hidden on phones with no
/// fingerprint or face enrolled.
class AppLockTile extends StatefulWidget {
  const AppLockTile({super.key});

  @override
  State<AppLockTile> createState() => _AppLockTileState();
}

class _AppLockTileState extends State<AppLockTile> {
  final _lock = AppLockService();
  bool? _available;
  bool _enabled = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final available = await _lock.isAvailable();
    final enabled = await _lock.isEnabled();
    if (!mounted) return;
    setState(() {
      _available = available;
      _enabled = enabled;
    });
  }

  Future<void> _toggle(bool on) async {
    if (on) {
      final ok = await _lock.enable();
      if (mounted) setState(() => _enabled = ok);
    } else {
      // Turning protection off needs the same proof as turning it on.
      if (!await _lock.confirm('Confirm it\'s you to turn off unlock')) return;
      await _lock.disable();
      if (mounted) setState(() => _enabled = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_available != true) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(AppRadius.medium),
            ),
            child: const Icon(Icons.fingerprint_rounded, color: AppColors.primary, size: 24),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Fingerprint or face unlock',
                  style: AppTextStyles.body.copyWith(
                    fontWeight: FontWeight.w600,
                    color: context.colorTextPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _enabled ? 'Asked when you open KwanPay' : 'Off',
                  style: AppTextStyles.caption.copyWith(color: context.colorTextSecondary),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: _enabled,
            activeTrackColor: AppColors.accent,
            onChanged: _toggle,
          ),
        ],
      ),
    );
  }
}
