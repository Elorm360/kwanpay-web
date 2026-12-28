import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/person.dart';
import '../../core/services/people_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/day_label.dart';
import '../../core/utils/destination.dart';
import '../../core/utils/money_error.dart';
import '../send/presentation/confirm_send_screen.dart';

/// Everyone asking this person for money, and everyone they've asked.
class RequestsScreen extends ConsumerWidget {
  const RequestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(moneyRequestsProvider);
    final list = requests.valueOrNull;
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(title: const Text('Requests')),
      body: RefreshIndicator(
        color: AppColors.accent,
        onRefresh: () => ref.refresh(moneyRequestsProvider.future).then((_) {}, onError: (_) {}),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            if (list == null && requests.hasError)
              _Note(
                "Couldn't load your requests. Pull down to try again.",
              )
            else if (list == null)
              const Padding(
                padding: EdgeInsets.only(top: 80),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (list.isEmpty)
              const _Note('Nothing yet. When you ask someone for money, or they ask you, it shows here.')
            else
              for (final request in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: RequestCard(request: request),
                ),
          ],
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  final String text;
  const _Note(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 80),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
    ),
  );
}

/// One request, with what this person can do about it.
class RequestCard extends ConsumerStatefulWidget {
  final MoneyRequest request;

  const RequestCard({super.key, required this.request});

  @override
  ConsumerState<RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends ConsumerState<RequestCard> {
  bool _busy = false;

  Future<void> _close() async {
    setState(() => _busy = true);
    try {
      await ref.read(peopleServiceProvider).closeRequest(widget.request.id);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(moneyErrorMessage(error))));
      }
    }
    ref.invalidate(moneyRequestsProvider);
    if (mounted) setState(() => _busy = false);
  }

  void _pay() {
    final request = widget.request;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ConfirmSendScreen(
          person: request.person,
          amount: request.amount,
          note: request.note,
          requestId: request.id,
        ),
      ),
    );
  }

  String get _state => switch (widget.request.status) {
    'paid' => 'Paid',
    'declined' => 'Declined',
    'cancelled' => 'Cancelled',
    'expired' => 'Expired',
    _ => 'Waiting',
  };

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final person = request.person;
    // Someone who has since given up their tag can't be paid by it.
    final canPay = person.tag.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.medium),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            request.incoming
                ? '${person.name} asks for ${usdc(request.amount)}'
                : 'You asked ${person.name} for ${usdc(request.amount)}',
            style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            [
              if (canPay) person.handle,
              if (request.note != null) request.note!,
              dayLabel(request.createdAt.toLocal()),
              if (!request.isOpen || !request.incoming) _state,
            ].join(' · '),
            style: AppTextStyles.caption,
          ),
          if (request.isOpen)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Wrap(
                spacing: AppSpacing.sm,
                children: [
                  if (request.incoming && canPay)
                    FilledButton(
                      onPressed: _busy ? null : _pay,
                      style: FilledButton.styleFrom(minimumSize: const Size(96, 48)),
                      child: const Text('Pay'),
                    ),
                  TextButton(
                    onPressed: _busy ? null : _close,
                    style: TextButton.styleFrom(minimumSize: const Size(96, 48)),
                    child: Text(request.incoming ? 'Decline' : 'Cancel request'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
