import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/wallet_dashboard_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/day_label.dart';
import '../business/presentation/business_home_screen.dart';
import '../receipts/receipt_screen.dart';
import '../people/requests_screen.dart';
import '../trips/trip_screen.dart';
import 'app_notification.dart';
import 'notifications_provider.dart';
import 'push_service.dart';

/// Everything under the bell: payments made and received, newest first.
/// Opening it marks them read; the ones that were new stay highlighted
/// until the person leaves.
class NotificationsScreen extends ConsumerStatefulWidget {
  /// Swappable in tests.
  final Future<void> Function() markRead;
  final Future<bool> Function()? canTurnOn;

  const NotificationsScreen({super.key, this.markRead = markNotificationsRead, this.canTurnOn});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  final Set<String> _new = {};
  bool _offerToTurnOn = false;

  @override
  void initState() {
    super.initState();
    _checkPhone();
    // Home may already hold an older list; always show the latest.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(notificationsProvider);
    });
  }

  Future<void> _checkPhone() async {
    final push = PushService.instance;
    final offer = widget.canTurnOn != null
        ? await widget.canTurnOn!()
        : push.isSupported && !await push.isOn();
    if (mounted) setState(() => _offerToTurnOn = offer);
  }

  Future<void> _turnOn() async {
    final on = await PushService.instance.turnOn();
    if (!mounted) return;
    setState(() => _offerToTurnOn = !on);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(on
          ? 'Notifications are on.'
          : "Your phone is blocking them. Turn on notifications for KwanPay in your phone's settings."),
    ));
  }

  Future<void> _markRead(List<AppNotification> list) async {
    final unread = list.where((n) => !n.isRead).map((n) => n.id).toSet();
    if (unread.difference(_new).isEmpty) return;
    setState(() => _new.addAll(unread));
    try {
      await widget.markRead();
      if (mounted) ref.invalidate(notificationsProvider);
    } catch (_) {
      // Still unread on the server; the next visit marks them.
    }
  }

  void _open(AppNotification n) {
    // For KwanPay's own team: there is no receipt behind it.
    if (n.kind == 'system_alert') return;
    if (n.kind == 'money_requested' || n.kind == 'request_declined') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const RequestsScreen()));
      return;
    }
    if (n.kind == 'trip_cancelled') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => TripScreen(code: n.reference)));
      return;
    }
    if (n.isForBusiness) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const BusinessHomeScreen()));
      return;
    }
    for (final tx in ref.read(walletDashboardProvider).transactions) {
      if (tx.reference == n.reference) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => ReceiptScreen(transaction: tx)));
        return;
      }
    }
    // Just arrived: fetch it so the next tap opens the receipt.
    ref.read(walletDashboardProvider.notifier).refresh();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Loading this payment. Tap again in a moment.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(notificationsProvider, (_, next) {
      final list = next.valueOrNull;
      if (list != null) _markRead(list);
    });
    final notifications = ref.watch(notificationsProvider);
    final list = notifications.valueOrNull;

    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(title: const Text('Notifications')),
      body: RefreshIndicator(
        color: AppColors.accent,
        onRefresh: () => ref.refresh(notificationsProvider.future).then((_) {}, onError: (_) {}),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.xxl),
          children: [
            if (_offerToTurnOn) _TurnOnCard(onTurnOn: _turnOn),
            if (list == null && notifications.hasError)
              _Message(
                icon: Icons.cloud_off_rounded,
                title: "Couldn't load your notifications",
                text: 'Check your connection and try again.',
                action: TextButton(
                  onPressed: () => ref.invalidate(notificationsProvider),
                  child: const Text('Try again'),
                ),
              )
            else if (list == null)
              const Padding(
                padding: EdgeInsets.only(top: 80),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (list.isEmpty)
              const _Message(
                icon: Icons.notifications_none_rounded,
                title: 'Nothing yet',
                text: 'When you pay or get paid, it will show here.',
              )
            else
              ..._rows(list),
          ],
        ),
      ),
    );
  }

  List<Widget> _rows(List<AppNotification> list) {
    final rows = <Widget>[];
    String? day;
    for (final n in list) {
      final label = dayLabel(n.createdAt.toLocal());
      if (label != day) {
        day = label;
        rows.add(Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.sm),
          child: Text(label, style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary)),
        ));
      }
      rows.add(_NotificationRow(
        notification: n,
        isNew: !n.isRead || _new.contains(n.id),
        onTap: () => _open(n),
      ));
    }
    return rows;
  }
}

class _NotificationRow extends StatelessWidget {
  final AppNotification notification;
  final bool isNew;
  final VoidCallback onTap;

  const _NotificationRow({required this.notification, required this.isNew, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final n = notification;
    final (icon, color) = switch (n.kind) {
      'payment_unmatched' => (Icons.error_outline_rounded, AppColors.error),
      'system_alert' => (Icons.campaign_rounded, AppColors.primary),
      'money_requested' => (Icons.alternate_email_rounded, AppColors.accentInk),
      'trip_cancelled' => (Icons.event_busy_outlined, AppColors.error),
      'request_declined' => (Icons.close_rounded, AppColors.textSecondary),
      'payment_sent' => (Icons.credit_card_rounded, AppColors.primary),
      _ => (Icons.south_west_rounded, AppColors.success),
    };
    final at = n.createdAt.toLocal();
    final time = '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.medium),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.medium),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: color, size: 24),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        n.title,
                        style: AppTextStyles.body.copyWith(
                          fontWeight: isNew ? FontWeight.w700 : FontWeight.w500,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(n.body, style: AppTextStyles.body.copyWith(color: AppColors.textSecondary)),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(time, style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary)),
                    if (isNew) ...[
                      const SizedBox(height: 8),
                      Semantics(
                        label: 'New',
                        child: Container(
                          width: 9,
                          height: 9,
                          decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TurnOnCard extends StatelessWidget {
  final VoidCallback onTurnOn;

  const _TurnOnCard({required this.onTurnOn});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: AppColors.accent.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(AppRadius.medium),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Get these on your phone too, even when KwanPay is closed.',
          style: AppTextStyles.body.copyWith(color: AppColors.textPrimary),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(onPressed: onTurnOn, child: const Text('Turn on')),
        ),
      ],
    ),
  );
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final Widget? action;

  const _Message({required this.icon, required this.title, required this.text, this.action});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 80),
    child: Column(
      children: [
        Icon(icon, size: 42, color: AppColors.textSecondary),
        const SizedBox(height: AppSpacing.md),
        Text(title, style: AppTextStyles.title, textAlign: TextAlign.center),
        const SizedBox(height: AppSpacing.xs),
        Text(
          text,
          textAlign: TextAlign.center,
          style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
        ),
        ?action,
      ],
    ),
  );
}
