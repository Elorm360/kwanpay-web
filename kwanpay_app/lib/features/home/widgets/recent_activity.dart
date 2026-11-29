import 'package:flutter/material.dart';

import '../../../core/models/transaction_model.dart';
import '../../../core/models/transaction_status.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../receipts/receipt_details.dart';
import '../../receipts/receipt_screen.dart';

class RecentActivity extends StatelessWidget {
  final List<TransactionModel> transactions;
  final String title;
  final int? limit;

  /// While true and there is nothing to show yet, a loading state is shown
  /// instead of "No transactions yet".
  final bool loading;

  /// Shown, with [onRetry], when loading failed and there is nothing to show.
  final String? error;
  final VoidCallback? onRetry;

  const RecentActivity({
    super.key,
    required this.transactions,
    this.title = 'Recent activity',
    this.limit,
    this.loading = false,
    this.error,
    this.onRetry,
  });

  IconData getTransactionIcon(String type) {
    switch (type) {
      case "Top Up":
        return Icons.south_west_rounded;
      case "Send":
        return Icons.north_east_rounded;
      case "Receive":
      case "Convert In":
        return Icons.south_west_rounded;
      case "Convert Out":
      case "Exchange":
        return Icons.currency_exchange;
      case "Payment":
        return Icons.credit_card_rounded;
      default:
        return Icons.receipt_long;
    }
  }

  Color getTransactionColor(String type) {
    switch (type) {
      case "Top Up":
      case "Receive":
      case "Convert In":
        return AppColors.success;
      case "Send":
      case "Payment":
      case "Convert Out":
        return AppColors.primary;
      case "Exchange":
        return AppColors.accent;
      default:
        return AppColors.textSecondary;
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case TransactionStatus.completed:
        return AppColors.success;
      case TransactionStatus.failed:
      case TransactionStatus.cancelled:
        return AppColors.error;
      default:
        return AppColors.textSecondary;
    }
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(local.year, local.month, local.day);

    if (day == today) return 'Today';
    if (day == today.subtract(const Duration(days: 1))) return 'Yesterday';
    return '${local.day}/${local.month}/${local.year}';
  }

  @override
  Widget build(BuildContext context) {
    if (transactions.isEmpty && loading) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
        ),
        child: const Column(
          children: [
            SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            SizedBox(height: 14),
            Text('Loading your activity…', style: AppTextStyles.body),
          ],
        ),
      );
    }

    if (transactions.isEmpty && error != null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          children: [
            const Icon(Icons.cloud_off_rounded, size: 44, color: AppColors.textSecondary),
            const SizedBox(height: 12),
            const Text("Couldn't load your activity", style: AppTextStyles.title),
            const SizedBox(height: 6),
            Text(
              'Check your connection and try again.',
              style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
            ],
          ],
        ),
      );
    }

    if (transactions.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          children: [
            const Icon(
              Icons.receipt_long_outlined,
              size: 54,
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: 16),
            const Text("No transactions yet", style: AppTextStyles.title),
            const SizedBox(height: 8),
            Text(
              "Payments, transfers and conversions will appear here.",
              style: AppTextStyles.body.copyWith(
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    final visible = limit == null
        ? transactions
        : transactions.take(limit!).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTextStyles.title),
          const SizedBox(height: 20),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: visible.length,
            separatorBuilder: (_, _) => const Divider(height: 24),
            itemBuilder: (context, index) {
              final tx = visible[index];
              final outgoing = tx.isOutgoing;
              final noMoneyMoved = transactionMovedNoMoney(tx);
              final sign = noMoneyMoved ? '' : (outgoing ? '- ' : '+ ');
              final completed = tx.isCompleted;

              return InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ReceiptScreen(transaction: tx),
                  ),
                ),
                child: Semantics(
                  button: true,
                  hint: 'Opens the receipt',
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: AppColors.paper,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(
                          getTransactionIcon(tx.type),
                          color: getTransactionColor(tx.type),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tx.type,
                              style: AppTextStyles.body.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(tx.description, style: AppTextStyles.caption),
                            if (tx.reference != null &&
                                tx.reference!.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(tx.reference!, style: AppTextStyles.caption),
                            ],
                            const SizedBox(height: 4),
                            Text(
                              "${_formatDate(tx.createdAt)} • ${tx.status}",
                              style: AppTextStyles.caption.copyWith(
                                color: _statusColor(tx.status),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        "$sign${formatMoney(tx.amount, tx.currency)}",
                        style: AppTextStyles.body.copyWith(
                          color: !completed
                              ? AppColors.textSecondary
                              : outgoing
                              ? AppColors.textPrimary
                              : AppColors.success,
                          fontWeight: FontWeight.bold,
                          decoration: noMoneyMoved
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
