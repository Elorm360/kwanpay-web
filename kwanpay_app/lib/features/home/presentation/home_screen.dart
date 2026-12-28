import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/person.dart';
import '../../../core/providers/cedi_rate_provider.dart';
import '../../../core/providers/test_dollars_provider.dart';
import '../../../core/providers/wallet_dashboard_provider.dart';
import '../../../core/services/people_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/cedis.dart';
import '../../../core/widgets/road.dart';
import '../../notifications/notification_bell.dart';
import '../../notifications/notifications_provider.dart';
import '../../people/choose_tag_screen.dart';
import '../../people/requests_screen.dart';
import '../../receive/receive_screen.dart';
import '../../send/presentation/send_screen.dart';
import '../widgets/recent_activity.dart';
import '../widgets/road_activity.dart';

/// One balance, one road. Drag the coin left to receive or right to send.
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

  @override
  Widget build(BuildContext context) {
    final dashboard = ref.watch(walletDashboardProvider);
    final waiting = (ref.watch(moneyRequestsProvider).valueOrNull ?? const <MoneyRequest>[])
        .where((r) => r.incoming && r.isOpen)
        .toList();
    final people = ref.watch(recentPeopleProvider).valueOrNull ?? const <Person>[];
    final transactions = dashboard.transactions;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.paper,
        body: RefreshIndicator(
          color: AppColors.accent,
          edgeOffset: MediaQuery.paddingOf(context).top,
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()),
            padding: const EdgeInsets.only(bottom: AppSpacing.xl),
            children: [
              Container(
                color: AppColors.primary,
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  MediaQuery.paddingOf(context).top + AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Align(alignment: Alignment.centerLeft, child: _TagChip(onTap: _go)),
                        ),
                        const NotificationBell(color: Colors.white),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _Balance(hidden: _hidden, onToggle: () => setState(() => _hidden = !_hidden)),
                    const SizedBox(height: AppSpacing.md),
                    RoadSwitch(
                      onReceive: () => _go(const ReceiveScreen()),
                      onSend: () => _go(const SendScreen()),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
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
                      _People(people: people, onPick: (tag) => _go(SendScreen(tag: tag))),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    if (transactions.isEmpty)
                      RecentActivity(
                        transactions: transactions,
                        loading: dashboard.loading,
                        error: dashboard.error,
                        onRetry: () => ref.read(walletDashboardProvider.notifier).refresh(),
                      )
                    else
                      RoadActivity(transactions: transactions.take(5).toList()),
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

class _TagChip extends ConsumerWidget {
  final void Function(Widget screen) onTap;
  const _TagChip({required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tag = ref.watch(myTagProvider);
    // Only offer to choose once we know there isn't one.
    if (tag.valueOrNull == null && (tag.isLoading || tag.hasError)) return const SizedBox(height: 48);
    final mine = tag.valueOrNull;
    return Material(
      color: AppColors.markTile,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => onTap(mine == null ? const ChooseTagScreen() : const ReceiveScreen()),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  mine == null ? 'Choose your tag' : '@$mine',
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.body.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Icon(
                mine == null ? Icons.alternate_email_rounded : Icons.qr_code_2_rounded,
                size: 20,
                color: AppColors.accent,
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
  const _Balance({required this.hidden, required this.onToggle});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balance = ref.watch(testDollarsProvider);
    final soft = AppTextStyles.body.copyWith(color: Colors.white70);
    if (!balance.hasValue && balance.hasError) {
      return Column(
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
      );
    }
    // No wallet yet means nothing in it.
    final amount = balance.hasValue ? (balance.value ?? 0.0) : null;
    final cedis = amount == null ? null : approxCedis(amount, ref.watch(cediRateProvider).valueOrNull);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  hidden || amount == null ? '••••' : amount.toStringAsFixed(2),
                  semanticsLabel: hidden
                      ? 'Balance hidden'
                      : amount == null
                      ? 'Loading your balance'
                      : 'Balance ${amount.toStringAsFixed(2)} USDC',
                  style: AppTextStyles.headline.copyWith(
                    color: Colors.white,
                    fontSize: 64,
                    height: 1.05,
                    letterSpacing: -2,
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: hidden ? 'Show balance' : 'Hide balance',
              onPressed: onToggle,
              icon: Icon(
                hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                color: Colors.white70,
              ),
            ),
          ],
        ),
        Text(['USDC', if (!hidden) ?cedis, 'test money'].join(' · '), style: soft),
      ],
    );
  }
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
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: const Color(0xFFF6E6D3),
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
