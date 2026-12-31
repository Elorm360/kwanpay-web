import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/person.dart';
import '../../../core/providers/cedi_rate_provider.dart';
import '../../../core/providers/test_dollars_provider.dart';
import '../../../core/providers/wallet_dashboard_provider.dart';
import '../../../core/services/people_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_shadows.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/cedis.dart';
import '../../../core/widgets/road_card.dart';
import '../../notifications/notification_bell.dart';
import '../../notifications/notifications_provider.dart';
import '../../people/choose_tag_screen.dart';
import '../../people/requests_screen.dart';
import '../../receive/receive_screen.dart';
import '../../send/presentation/send_screen.dart';
import '../../business/data/business_provider.dart';
import '../../business/presentation/new_request_screen.dart';
import '../widgets/demo_payment_card.dart';
import '../widgets/money_menus.dart';
import '../widgets/no_activity.dart';
import '../widgets/road_activity.dart';
import 'add_funds_screen.dart';

/// Who you are, what you have, then what you can do with it.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _hidden = false;

  Future<void> _refresh() async {
    ref.invalidate(testDollarsProvider);
    ref.invalidate(notificationsProvider);
    ref.invalidate(moneyRequestsProvider);
    ref.invalidate(recentPeopleProvider);
    await ref.read(walletDashboardProvider.notifier).refresh();
  }

  Future<void> _go(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) await _refresh();
  }

  Future<void> _menu(Future<bool> menu) async {
    if (await menu && mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = ref.watch(walletDashboardProvider);
    final waiting = (ref.watch(moneyRequestsProvider).valueOrNull ?? const <MoneyRequest>[])
        .where((r) => r.incoming && r.isOpen)
        .toList();
    final people = ref.watch(recentPeopleProvider).valueOrNull ?? const <Person>[];
    final transactions = dashboard.transactions;
    final business = ref.watch(myBusinessProvider).valueOrNull;
    // Once there's money to try it with, until the first payment.
    final canTryDemo =
        !dashboard.loading &&
        dashboard.error == null &&
        (ref.watch(testDollarsProvider).valueOrNull ?? 0) > 0 &&
        !transactions.any((t) => t.isPayment);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppColors.paper,
        body: RefreshIndicator(
          color: AppColors.accent,
          edgeOffset: MediaQuery.paddingOf(context).top,
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()),
            padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + AppSpacing.sm, 20, AppSpacing.xl),
            children: [
              Row(
                children: [
                  Expanded(
                    child: _Me(name: dashboard.profile?.fullName ?? '', onTap: _go),
                  ),
                  const NotificationBell(),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              _Balance(
                hidden: _hidden,
                onToggle: () => setState(() => _hidden = !_hidden),
                onGetTestMoney: () => _go(const AddFundsScreen()),
              ),
              const SizedBox(height: 20),
              _Actions(
                onPay: () async {
                  await scanToPay(context);
                  if (mounted) await _refresh();
                },
                onAsk: business == null || !business.canTakePayments
                    ? null
                    : () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                NewRequestScreen(businessName: business.name, inCedis: business.country == 'GH'),
                          ),
                        );
                        if (mounted) await _refresh();
                      },
                onReceive: () => _menu(showReceiveMenu(context, ref)),
                onSend: () => _menu(showSendMenu(context)),
              ),
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (canTryDemo) ...[DemoPaymentCard(onDone: _refresh), const SizedBox(height: AppSpacing.lg)],
                    for (final request in waiting.take(2)) ...[
                      RequestCard(request: request),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    if (waiting.length > 2)
                      TextButton(
                        onPressed: () => _go(const RequestsScreen()),
                        child: Text('See all ${waiting.length} requests'),
                      ),
                    if (people.isNotEmpty) ...[
                      if (waiting.isNotEmpty) const SizedBox(height: AppSpacing.md),
                      const Text('Send again', style: AppTextStyles.title),
                      const SizedBox(height: AppSpacing.sm),
                      _People(
                        people: people,
                        onPick: (tag) => _go(SendScreen(tag: tag)),
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    if (transactions.isEmpty)
                      NoActivity(
                        loading: dashboard.loading,
                        error: dashboard.error,
                        onRetry: () => ref.read(walletDashboardProvider.notifier).refresh(),
                      )
                    else
                      RoadActivity(title: 'Recent activity', transactions: transactions.take(5).toList()),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Your name and tag. Opens your code, or choosing a tag if you have none.
class _Me extends ConsumerWidget {
  final String name;
  final void Function(Widget screen) onTap;
  const _Me({required this.name, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tag = ref.watch(myTagProvider);
    final mine = tag.valueOrNull;
    // Only offer to choose once we know there isn't one.
    final unknown = mine == null && (tag.isLoading || tag.hasError);
    final first = name.trim().split(' ').first;
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => onTap(mine == null && !unknown ? const ChooseTagScreen() : const ReceiveScreen()),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: AppColors.primary,
                child: first.isEmpty
                    ? const Icon(Icons.person_rounded, color: Colors.white)
                    : ExcludeSemantics(
                        child: Text(
                          first.characters.first.toUpperCase(),
                          style: AppTextStyles.title.copyWith(color: AppColors.accent, fontSize: 20),
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      first.isEmpty ? 'Welcome' : 'Hi, $first',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption,
                    ),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            unknown ? 'KwanPay' : (mine == null ? 'Choose your tag' : '@$mine'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700, fontSize: 18),
                          ),
                        ),
                        if (!unknown) ...[
                          const SizedBox(width: 6),
                          Icon(
                            mine == null ? Icons.arrow_forward_rounded : Icons.qr_code_2_rounded,
                            size: 20,
                            color: AppColors.accentInk,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Balance extends ConsumerWidget {
  final bool hidden;
  final VoidCallback onToggle;
  final VoidCallback onGetTestMoney;
  const _Balance({required this.hidden, required this.onToggle, required this.onGetTestMoney});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balance = ref.watch(testDollarsProvider);
    final soft = AppTextStyles.body.copyWith(color: Colors.white70);
    final unit = AppTextStyles.title.copyWith(color: Colors.white70, fontSize: 20, fontWeight: FontWeight.w600);
    if (!balance.hasValue && balance.hasError) {
      return RoadCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("We can't show your balance right now.", style: AppTextStyles.title.copyWith(color: Colors.white)),
            const SizedBox(height: AppSpacing.xs),
            Text('Your money is safe.', style: soft),
            TextButton(
              onPressed: () => ref.invalidate(testDollarsProvider),
              style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: AppColors.accent),
              child: const Text('Try again'),
            ),
          ],
        ),
      );
    }
    // No wallet yet means nothing in it. It is made when first needed.
    final noWallet = balance.hasValue && balance.value == null;
    final amount = balance.hasValue ? (balance.value ?? 0.0) : null;
    final cedis = amount == null ? null : dollarsToCedis(amount, ref.watch(cediRateProvider).valueOrNull);
    return RoadCard(
      pulse: amount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The label goes under with very large text.
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: Text('Your balance', style: soft)),
                    IconButton(
                      tooltip: hidden ? 'Show balance' : 'Hide balance',
                      onPressed: onToggle,
                      iconSize: 20,
                      icon: Icon(
                        hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
                const CardPill('Test money'),
              ],
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Semantics(
              label: hidden
                  ? 'Balance hidden'
                  : amount == null
                  ? 'Loading your balance'
                  : cedis == null
                  ? 'Balance ${amount.toStringAsFixed(2)} USDC'
                  : 'Balance about ${formatCedis(cedis)}',
              excludeSemantics: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  if (cedis != null && !hidden) ...[Text('GH₵', style: unit), const SizedBox(width: 8)],
                  Text(
                    hidden || amount == null ? '••••' : groupedAmount(cedis ?? amount),
                    style: AppTextStyles.headline.copyWith(
                      color: Colors.white,
                      fontSize: 54,
                      height: 1.1,
                      letterSpacing: -1.8,
                    ),
                  ),
                  if (cedis == null && !hidden && amount != null) ...[
                    const SizedBox(width: 10),
                    Text('USDC', style: unit),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 2),
          // Keeps its line while hidden, so the card doesn't change size.
          if (noWallet)
            TextButton(
              onPressed: onGetTestMoney,
              style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: AppColors.accent),
              child: const Text('Get free test money'),
            )
          else
            Text(
              hidden || cedis == null || amount == null ? '' : "${groupedAmount(amount)} USDC at today's rate",
              style: soft,
            ),
        ],
      ),
    );
  }
}

/// Scan to pay, then Receive and Send, and Ask for payment for approved
/// businesses. All one above the other with large
/// text.
class _Actions extends StatelessWidget {
  final VoidCallback onPay;
  final VoidCallback onReceive;
  final VoidCallback onSend;

  /// Null for people without an approved business.
  final VoidCallback? onAsk;
  const _Actions({required this.onPay, required this.onReceive, required this.onSend, this.onAsk});

  @override
  Widget build(BuildContext context) {
    final pay = _ActionButton(label: 'Scan to pay', icon: Icons.qr_code_scanner_rounded, onTap: onPay, strong: true);
    final receive = _ActionButton(label: 'Receive', icon: Icons.south_west_rounded, onTap: onReceive);
    final send = _ActionButton(label: 'Send', icon: Icons.north_east_rounded, onTap: onSend);
    final ask = onAsk == null
        ? null
        : _ActionButton(label: 'Ask for payment', icon: Icons.storefront_outlined, onTap: onAsk!);
    if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
      return Column(
        children: [
          for (final button in [pay, receive, send, ?ask]) ...[
            button,
            if (button != (ask ?? send)) const SizedBox(height: 12),
          ],
        ],
      );
    }
    return Column(
      children: [
        pay,
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(child: receive),
            const SizedBox(width: 14),
            Expanded(child: send),
          ],
        ),
        if (ask != null) ...[const SizedBox(height: 14), ask],
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool strong;
  final VoidCallback onTap;

  const _ActionButton({required this.label, required this.icon, required this.onTap, this.strong = false});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), boxShadow: AppShadows.card),
    child: Material(
      color: strong ? AppColors.accent : AppColors.surface,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Semantics(
          button: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: strong ? AppColors.primary : AppColors.accentTint,
                  ),
                  child: Icon(icon, size: 22, color: strong ? AppColors.accent : AppColors.accentInk),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    label,
                    style: AppTextStyles.body.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _People extends StatelessWidget {
  final List<Person> people;
  final void Function(String tag) onPick;
  const _People({required this.people, required this.onPick});

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final person in people)
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => onPick(person.tag),
            child: Semantics(
              button: true,
              label: 'Send to ${person.name}',
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: AppColors.accentTint,
                      child: Text(
                        person.name.characters.first.toUpperCase(),
                        style: AppTextStyles.title.copyWith(color: AppColors.accentInk),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(person.handle, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTextStyles.caption),
                  ],
                ),
              ),
            ),
          ),
        ),
      for (var i = people.length; i < 3; i++) const Spacer(),
    ],
  );
}
