import 'package:flutter/material.dart';

import '../../../core/models/transaction_model.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/day_label.dart';
import '../../../core/widgets/road.dart';
import '../../receipts/receipt_details.dart';
import '../../receipts/receipt_screen.dart';

/// The latest payments as stops on the road: filled dots are money in,
/// rings are money out.
class RoadActivity extends StatelessWidget {
  final List<TransactionModel> transactions;

  const RoadActivity({super.key, required this.transactions});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text('Recent activity', style: AppTextStyles.title),
      const SizedBox(height: 8),
      for (final tx in transactions) _stop(context, tx),
    ],
  );

  Widget _stop(BuildContext context, TransactionModel tx) {
    final parts = tx.description.split(' · ').where((p) => p.trim().isNotEmpty).toList();
    final nothing = transactionMovedNoMoney(tx);
    final incoming = !tx.isOutgoing;
    final who = parts.isEmpty ? tx.type : parts.first;
    return RoadStop(
      title: tx.isTransfer && parts.length > 1 ? '${incoming ? 'From' : 'To'} $who' : who,
      subtitle: [
        dayLabel(tx.createdAt.toLocal()),
        if (!tx.isCompleted) tx.status,
        ...parts.skip(1),
      ].join(' · '),
      filled: incoming,
      last: tx == transactions.last,
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReceiptScreen(transaction: tx))),
      trailing: Text(
        '${nothing ? '' : (incoming ? '+' : '−')}${tx.amount.toStringAsFixed(2)}',
        semanticsLabel: '${incoming ? 'plus' : 'minus'} ${formatMoney(tx.amount, tx.currency)}',
        style: AppTextStyles.body.copyWith(
          fontWeight: FontWeight.w700,
          color: !tx.isCompleted ? AppColors.textSecondary : (incoming ? AppColors.success : AppColors.textPrimary),
          decoration: nothing ? TextDecoration.lineThrough : null,
        ),
      ),
    );
  }
}
