import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart' show RemoteMessage;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/test_dollars_provider.dart';
import '../../core/providers/wallet_dashboard_provider.dart';
import '../../core/services/people_service.dart';
import '../home/presentation/activity_screen.dart';
import '../home/presentation/home_screen.dart';
import '../home/widgets/premium_bottom_nav.dart';
import '../notifications/notifications_provider.dart';
import '../notifications/notifications_screen.dart';
import '../notifications/push_service.dart';
import '../pay/presentation/pay_screen.dart';
import '../profile/presentation/profile_screen.dart';

class MainNavigationScreen extends ConsumerStatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  ConsumerState<MainNavigationScreen> createState() =>
      _MainNavigationScreenState();
}

class _MainNavigationScreenState
    extends ConsumerState<MainNavigationScreen> {

  int currentIndex = 0;

  final List<Widget> pages = [
    const HomeScreen(),
    const PayScreen(),
    const ActivityScreen(),
    const ProfileScreen(),
  ];

  final _push = PushService.instance;
  final _subscriptions = <StreamSubscription<void>>[];

  @override
  void initState() {
    super.initState();
    _subscriptions
      ..add(_push.onTapped.listen((_) => _openNotifications()))
      ..add(_push.onArrived.listen(_arrived));
    WidgetsBinding.instance.addPostFrameCallback((_) => _startNotifications());
  }

  @override
  void dispose() {
    for (final s in _subscriptions) {
      s.cancel();
    }
    super.dispose();
  }

  Future<void> _startNotifications() async {
    unawaited(_push.registerPhone());
    if (await _push.openedFromNotification()) {
      _openNotifications();
      return;
    }
    if (!await _push.shouldAsk() || !mounted) return;
    await _push.rememberAsked();
    if (!mounted) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Know when money moves?'),
        content: const Text(
          'KwanPay can tell you when you pay or get paid, even when the app is closed.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not now')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Turn on')),
        ],
      ),
    );
    if (yes == true) await _push.turnOn();
  }

  void _refreshMoney() {
    ref.invalidate(notificationsProvider);
    ref.invalidate(testDollarsProvider);
    ref.invalidate(moneyRequestsProvider);
    ref.read(walletDashboardProvider.notifier).refresh();
  }

  void _openNotifications() {
    if (!mounted) return;
    _refreshMoney();
    Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
  }

  Future<void> _arrived(RemoteMessage message) async {
    if (mounted) _refreshMoney();
    if (await _push.show(message)) return;
    // The phone couldn't show it: say it inside the app instead.
    final title = message.notification?.title ?? '';
    if (!mounted || title.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(title),
      action: SnackBarAction(label: 'See', onPressed: _openNotifications),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: currentIndex,
        children: pages,
      ),
      bottomNavigationBar: PremiumBottomNav(
        selectedIndex: currentIndex,
        onTap: (index) {
          setState(() {
            currentIndex = index;
          });

          if (index == 0) ref.invalidate(notificationsProvider);
          if (index == 0 || index == 2) {
            ref.read(walletDashboardProvider.notifier).refresh();
          }
        },
      ),
    );
  }
}
