import 'package:flutter/material.dart';

import '../../../core/services/stellar/recoverable_wallet_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/money_error.dart';
import '../../../core/widgets/road_card.dart';
import '../../pay/presentation/pay_request_screen.dart';

/// Early access: a pretend café to pay with test money. Only for people who
/// haven't paid anyone yet.
class DemoPaymentCard extends StatefulWidget {
  final VoidCallback onDone;
  const DemoPaymentCard({super.key, required this.onDone});

  @override
  State<DemoPaymentCard> createState() => _DemoPaymentCardState();
}

class _DemoPaymentCardState extends State<DemoPaymentCard> {
  bool _busy = false;

  Future<void> _try() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final code = await RecoverableWalletService().demoPaymentCode();
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => PayRequestScreen(initialCode: code)));
      widget.onDone();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(moneyErrorMessage(error))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: _try,
    borderRadius: BorderRadius.circular(24),
    child: RoadPanel(
      child: Row(
        children: [
          SizedBox.square(
            dimension: 28,
            child: _busy
                ? const CircularProgressIndicator(strokeWidth: 2.5)
                : const Icon(Icons.local_cafe_outlined, color: AppColors.accentInk, size: 28),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Try your first payment', style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700)),
                const Text('Pay a pretend café with your test money', style: AppTextStyles.caption),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
        ],
      ),
    ),
  );
}
