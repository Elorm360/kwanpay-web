import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../send/presentation/send_money_screen.dart';
import '../presentation/pay_request_screen.dart';
import '../presentation/pay_screen.dart';

/// "Pay" asks how, instead of assuming every payment is a QR code.
/// Returns once the chosen flow is closed.
Future<void> showPayOptions(BuildContext context) async {
  final choice = await showModalBottomSheet<_PayOption>(
    context: context,
    backgroundColor: AppColors.surface,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.large)),
    ),
    builder: (_) => const _PayOptionsSheet(),
  );
  if (choice == null || !context.mounted) return;
  await Navigator.push(context, MaterialPageRoute(builder: (_) => choice.screen()));
}

class _PayOption {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget Function() screen;

  const _PayOption(this.icon, this.title, this.subtitle, this.screen);
}

final _options = [
  _PayOption(
    Icons.qr_code_scanner_rounded,
    'Scan a payment code',
    'At a business that shows a KwanPay code',
    () => const PayRequestScreen(startWithScan: true),
  ),
  _PayOption(
    Icons.keyboard_alt_outlined,
    'Enter a payment code',
    'Type the code the business gave you',
    () => const PayRequestScreen(),
  ),
  _PayOption(
    Icons.storefront_outlined,
    'Pay a listed business',
    'Choose from businesses on KwanPay',
    () => const PayScreen(),
  ),
  _PayOption(
    Icons.send_rounded,
    'Send to a friend',
    'To another KwanPay wallet',
    () => const SendMoneyScreen(),
  ),
];

class _PayOptionsSheet extends StatelessWidget {
  const _PayOptionsSheet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              child: Text('How do you want to pay?', style: AppTextStyles.title),
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final option in _options)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.medium)),
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(AppRadius.small),
                  ),
                  child: Icon(option.icon, color: AppColors.primary),
                ),
                title: Text(option.title, style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  option.subtitle,
                  style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
                onTap: () => Navigator.pop(context, option),
              ),
          ],
        ),
      ),
    );
  }
}
