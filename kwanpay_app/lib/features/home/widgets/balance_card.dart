import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/providers/test_dollars_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/cedis.dart';

/// Home's money card, kept to what matters: one balance and two actions.
/// Every balance, and the wallet ID for receiving, are one tap away.
class BalanceCard extends StatefulWidget {
  /// Test dollars in the wallet; null while loading or not set up.
  final double? testDollars;
  final bool testDollarsLoading;

  /// Cedi, dollar and naira wallet balances by currency code.
  final Map<String, double> walletBalances;
  final double pendingCedis;
  final String? walletId;
  final VoidCallback onPay;
  final VoidCallback onAddMoney;

  /// Cedis per dollar today; when known, test dollars lead in cedis.
  final double? cediRate;

  const BalanceCard({
    super.key,
    required this.testDollars,
    required this.testDollarsLoading,
    required this.walletBalances,
    required this.pendingCedis,
    required this.walletId,
    required this.onPay,
    required this.onAddMoney,
    this.cediRate,
  });

  @override
  State<BalanceCard> createState() => _BalanceCardState();
}

class _BalanceCardState extends State<BalanceCard> {
  bool _hidden = false;

  void _showBalances() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.large)),
      ),
      builder: (_) => _BalancesSheet(
        testDollars: widget.testDollars,
        walletBalances: widget.walletBalances,
        pendingCedis: widget.pendingCedis,
        walletId: widget.walletId,
        cediRate: widget.cediRate,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final headline = homeHeadline(
      walletBalances: widget.walletBalances,
      testDollars: widget.testDollars,
    );
    final testLeads = headline == HomeHeadline.testDollars;
    final code = testLeads ? 'USD' : 'GHS';
    final amount = testLeads ? (widget.testDollars ?? 0) : (widget.walletBalances['GHS'] ?? 0);
    // Test dollars read in cedis for people in Ghana, dollars underneath.
    final cedis = testLeads ? approxCedis(amount, widget.cediRate) : null;
    final headlineText = cedis ?? '$code ${amount.toStringAsFixed(2)}';
    final hiddenText = cedis != null ? 'GH₵ ••••' : '$code ••••';
    final loading = widget.testDollarsLoading &&
        widget.testDollars == null &&
        !widget.walletBalances.values.any((a) => a > 0);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Container(
        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.lg),
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(AppRadius.large),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  testLeads ? 'Your balance · test money' : 'Your balance',
                  style: AppTextStyles.body.copyWith(color: Colors.white70),
                ),
                const Spacer(),
                IconButton(
                  tooltip: _hidden ? 'Show balance' : 'Hide balance',
                  onPressed: () => setState(() => _hidden = !_hidden),
                  icon: Icon(
                    _hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                    color: Colors.white70,
                    size: 20,
                  ),
                ),
              ],
            ),
            // Tap the balance for every balance and the wallet ID.
            Semantics(
              button: true,
              hint: 'Shows all balances',
              child: InkWell(
                onTap: _showBalances,
                borderRadius: BorderRadius.circular(AppRadius.small),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Row(
                    children: [
                      if (loading)
                        Container(
                          width: 160,
                          height: 36,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        )
                      else
                        Flexible(
                          child: Text(
                            _hidden ? hiddenText : headlineText,
                            style: AppTextStyles.headline.copyWith(color: Colors.white, fontSize: 34),
                          ),
                        ),
                      const SizedBox(width: AppSpacing.xs),
                      const Icon(Icons.chevron_right_rounded, color: Colors.white54),
                    ],
                  ),
                ),
              ),
            ),
            if (cedis != null)
              Text(
                _hidden ? 'USD •••• · test money' : 'USD ${amount.toStringAsFixed(2)} · test money',
                style: AppTextStyles.caption.copyWith(color: Colors.white70),
              ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: widget.onPay,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: AppColors.primary,
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.medium)),
                      textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    child: const Text('Pay'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: OutlinedButton(
                    onPressed: widget.onAddMoney,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white54),
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.medium)),
                      textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    child: const Text('Add money'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Every balance that has money in it, money on the way, and the wallet ID
/// people share to receive money.
class _BalancesSheet extends StatelessWidget {
  final double? testDollars;
  final Map<String, double> walletBalances;
  final double pendingCedis;
  final String? walletId;
  final double? cediRate;

  const _BalancesSheet({
    required this.testDollars,
    required this.walletBalances,
    required this.pendingCedis,
    required this.walletId,
    this.cediRate,
  });

  static const _names = {'GHS': 'Cedis', 'USD': 'Dollars', 'NGN': 'Naira'};

  @override
  Widget build(BuildContext context) {
    final testCedis = testDollars == null ? null : aboutCedis(testDollars!, cediRate);
    final rows = <(String, String, String?)>[
      if (testDollars != null)
        (
          'Test dollars',
          'USD ${testDollars!.toStringAsFixed(2)}',
          testCedis == null
              ? 'For trying out payments to businesses'
              : 'That is $testCedis, for trying out payments to businesses',
        ),
      for (final entry in walletBalances.entries)
        if (entry.value > 0)
          (_names[entry.key] ?? entry.key, '${entry.key} ${entry.value.toStringAsFixed(2)}', null),
      if (pendingCedis > 0)
        ('On the way', 'GHS ${pendingCedis.toStringAsFixed(2)}', 'Waiting for confirmation'),
    ];
    final noWalletMoney = !walletBalances.values.any((a) => a > 0);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Your money', style: AppTextStyles.title),
            const SizedBox(height: AppSpacing.md),
            if (rows.isEmpty)
              Text(
                'No money yet.',
                style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
              )
            else
              for (final row in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(row.$1, style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600)),
                            if (row.$3 != null)
                              Text(row.$3!, style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary)),
                          ],
                        ),
                      ),
                      Text(row.$2, style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
            if (noWalletMoney) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Cedis, dollars and naira will show here once Mobile Money top-ups open.',
                style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
              ),
            ],
            if (walletId != null) ...[
              const Divider(height: AppSpacing.xl),
              Text('Receive money', style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(
                'Share your wallet ID with another KwanPay user.',
                style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: AppSpacing.sm),
              OutlinedButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: walletId!));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Wallet ID copied. Share it to receive money.')),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: Text(walletId!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
