import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/providers/test_dollars_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

/// Home's money card: the balance people can use first, the others below,
/// and the two actions that matter (scan to pay, add funds).
class BalanceCard extends StatefulWidget {
  /// Test dollars in the wallet; null while loading or not set up.
  final double? testDollars;
  final bool testDollarsLoading;

  /// Cedi, dollar and naira wallet balances by currency code.
  final Map<String, double> walletBalances;
  final double pendingCedis;
  final String? walletId;
  final VoidCallback onScanToPay;
  final VoidCallback onAddFunds;

  const BalanceCard({
    super.key,
    required this.testDollars,
    required this.testDollarsLoading,
    required this.walletBalances,
    required this.pendingCedis,
    required this.walletId,
    required this.onScanToPay,
    required this.onAddFunds,
  });

  @override
  State<BalanceCard> createState() => _BalanceCardState();
}

class _BalanceCardState extends State<BalanceCard> {
  bool _hidden = false;

  String _money(String code, double amount) =>
      _hidden ? '$code ••••' : '$code ${amount.toStringAsFixed(2)}';

  void _copyWalletId() {
    final id = widget.walletId;
    if (id == null) return;
    Clipboard.setData(ClipboardData(text: id));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Wallet ID copied. Share it to receive money.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final headline = homeHeadline(
      walletBalances: widget.walletBalances,
      testDollars: widget.testDollars,
    );
    final cedis = widget.walletBalances['GHS'] ?? 0;
    final dollars = widget.walletBalances['USD'] ?? 0;
    final naira = widget.walletBalances['NGN'] ?? 0;
    final anyWalletMoney = widget.walletBalances.values.any((a) => a > 0);

    final String label;
    final String amount;
    if (headline == HomeHeadline.testDollars) {
      label = 'Test dollars to pay with';
      amount = _money('USD', widget.testDollars ?? 0);
    } else {
      label = 'Cedi balance';
      amount = _money('GHS', cedis);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(AppRadius.large),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(label, style: AppTextStyles.body.copyWith(color: Colors.white70)),
                ),
                IconButton(
                  tooltip: _hidden ? 'Show amounts' : 'Hide amounts',
                  onPressed: () => setState(() => _hidden = !_hidden),
                  icon: Icon(
                    _hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                    color: Colors.white70,
                    size: 20,
                  ),
                ),
              ],
            ),
            if (widget.testDollarsLoading && widget.testDollars == null && !anyWalletMoney)
              const _Placeholder(width: 160, height: 34)
            else
              Text(amount, style: AppTextStyles.headline.copyWith(color: Colors.white, fontSize: 32)),
            if (headline == HomeHeadline.testDollars) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  'Test money · no real value',
                  style: AppTextStyles.caption.copyWith(color: AppColors.accent, fontWeight: FontWeight.w700),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(AppRadius.medium),
              ),
              child: Column(
                children: [
                  if (headline == HomeHeadline.cedis && widget.testDollars != null)
                    _Line(label: 'Test dollars', value: _money('USD', widget.testDollars!)),
                  if (headline == HomeHeadline.testDollars)
                    _Line(
                      label: 'Cedis',
                      value: _money('GHS', cedis),
                      note: cedis > 0 ? null : 'top-ups soon',
                    ),
                  _Line(label: 'Dollars', value: _money('USD', dollars)),
                  _Line(label: 'Naira', value: _money('NGN', naira)),
                  if (widget.pendingCedis > 0)
                    _Line(label: 'On the way', value: _money('GHS', widget.pendingCedis), note: 'Waiting for confirmation'),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            InkWell(
              onTap: widget.walletId == null ? null : _copyWalletId,
              borderRadius: BorderRadius.circular(AppRadius.small),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Row(
                  children: [
                    const Icon(Icons.account_balance_wallet_outlined, color: Colors.white70, size: 18),
                    const SizedBox(width: AppSpacing.sm),
                    Text('Wallet ID', style: AppTextStyles.caption.copyWith(color: Colors.white70)),
                    const SizedBox(width: AppSpacing.sm),
                    if (widget.walletId == null) ...[
                      const Spacer(),
                      const _Placeholder(width: 110, height: 14),
                    ] else ...[
                      Expanded(
                        child: Text(
                          widget.walletId!,
                          textAlign: TextAlign.end,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.caption.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      const Icon(Icons.copy_rounded, color: Colors.white70, size: 16),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: widget.onScanToPay,
                    icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                    label: const Text('Scan to pay'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.medium)),
                      textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: OutlinedButton(
                    onPressed: widget.onAddFunds,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white54),
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.medium)),
                      textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    child: const Text('Add funds'),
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

class _Line extends StatelessWidget {
  final String label;
  final String value;
  final String? note;

  const _Line({required this.label, required this.value, this.note});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Text(label, style: AppTextStyles.caption.copyWith(color: Colors.white70)),
          const SizedBox(width: 6),
          Expanded(
            child: note == null
                ? const SizedBox.shrink()
                : Text(
                    '· $note',
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(color: Colors.white54),
                  ),
          ),
          const SizedBox(width: 6),
          Text(value, style: AppTextStyles.caption.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

/// A soft grey block in place of a value that is still loading.
class _Placeholder extends StatelessWidget {
  final double width;
  final double height;

  const _Placeholder({required this.width, required this.height});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }
}
