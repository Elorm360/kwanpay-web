import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/transaction_model.dart';
import '../../../core/providers/cedi_rate_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/cedis.dart';
import '../../../core/utils/day_label.dart';
import '../../../core/utils/display_currency.dart';
import '../../../core/widgets/road.dart';
import '../../../core/widgets/road_card.dart';
import '../../receipts/receipt_details.dart';
import '../../receipts/receipt_screen.dart';

/// Payments as stops on the road: filled dots are money in, rings are money
/// out. With a [title] it's one panel; without, one panel for each day.
class RoadActivity extends ConsumerWidget {
  final List<TransactionModel> transactions;
  final String? title;

  const RoadActivity({super.key, required this.transactions, this.title});

  static String _day(TransactionModel tx) => dayLabel(tx.createdAt.toLocal());

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rate = ref.watch(cediRateProvider).valueOrNull;
    final groups = <(String, List<TransactionModel>)>[];
    if (title != null) {
      groups.add((title!, transactions));
    } else {
      for (final tx in transactions) {
        if (groups.isEmpty || groups.last.$1 != _day(tx)) groups.add((_day(tx), []));
        groups.last.$2.add(tx);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (heading, stops)) in groups.indexed) ...[
          if (i > 0) const SizedBox(height: AppSpacing.lg),
          Semantics(
            header: true,
            child: Text(
              heading,
              style: title != null ? AppTextStyles.title : AppTextStyles.body.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 10),
          RoadPanel(
            child: Column(children: [for (final tx in stops) _stop(context, tx, rate, last: tx == stops.last)]),
          ),
        ],
      ],
    );
  }

  Widget _stop(BuildContext context, TransactionModel tx, double? rate, {required bool last}) {
    final parts = tx.description.split(' · ').where((p) => p.trim().isNotEmpty).toList();
    final nothing = transactionMovedNoMoney(tx);
    final incoming = !tx.isOutgoing;
    final who = parts.isEmpty ? tx.type : parts.first;
    final cedis = displayCurrency(tx.currency) == 'USDC' ? roundCedis(tx.amount, rate) : null;
    final sign = nothing ? '' : (incoming ? '+' : '−');
    final time = TimeOfDay.fromDateTime(tx.createdAt.toLocal());
    return RoadStop(
      title: tx.isTransfer && !tx.isCustomerPayment && parts.length > 1 ? '${incoming ? 'From' : 'To'} $who' : who,
      subtitle: [
        if (title != null)
          _day(tx)
        else
          '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
        if (!tx.isCompleted) tx.status,
        ...parts.skip(1),
      ].join(' · '),
      filled: incoming,
      last: last,
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReceiptScreen(transaction: tx))),
      // Amounts shrink rather than push the name out, however large the text.
      trailing: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.4),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                cedis ?? '$sign${tx.amount.toStringAsFixed(2)}',
                semanticsLabel: '${incoming ? 'plus' : 'minus'} ${formatMoney(tx.amount, tx.currency)}',
                style: AppTextStyles.body.copyWith(
                  fontWeight: FontWeight.w700,
                  color: !tx.isCompleted
                      ? AppColors.textSecondary
                      : (incoming ? AppColors.success : AppColors.textPrimary),
                  decoration: nothing ? TextDecoration.lineThrough : null,
                ),
              ),
              ExcludeSemantics(
                child: Text(
                  cedis == null ? displayCurrency(tx.currency) : '$sign${tx.amount.toStringAsFixed(2)} USDC',
                  style: AppTextStyles.caption,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
