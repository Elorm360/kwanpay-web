import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart' show RemoteMessage;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/test_dollars_provider.dart';
import '../../core/providers/wallet_dashboard_provider.dart';
import '../../core/services/people_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/trip_link.dart';
import '../business/data/business_provider.dart';
import '../home/presentation/activity_screen.dart';
import '../home/presentation/home_screen.dart';
import '../home/widgets/premium_bottom_nav.dart';
import '../notifications/notifications_provider.dart';
import '../notifications/notifications_screen.dart';
import '../notifications/push_service.dart';
import '../profile/presentation/profile_screen.dart';
import '../trips/data/trip_service.dart';
import '../trips/trip_screen.dart';
import '../trips/trips_screen.dart';
import '../../core/widgets/road_sheet.dart';

class MainNavigationScreen extends ConsumerStatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  ConsumerState<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends ConsumerState<MainNavigationScreen> {
  int currentIndex = 0;

  final List<Widget> pages = [const HomeScreen(), const TripsScreen(), const ActivityScreen(), const ProfileScreen()];

  final _push = PushService.instance;
  final _subscriptions = <StreamSubscription<void>>[];

  @override
  void initState() {
    super.initState();
    _subscriptions
      ..add(_push.onTapped.listen((_) => _openNotifications()))
      ..add(_push.onArrived.listen(_arrived));
    tappedTrip.addListener(_openTappedTrip);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startNotifications();
      _openTappedTrip();
    });
  }

  @override
  void dispose() {
    tappedTrip.removeListener(_openTappedTrip);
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
    final yes = await confirmSheet(
      context,
      title: 'Know when money moves?',
      message: 'KwanPay can tell you when you pay or get paid, even when the app is closed.',
      yes: 'Turn on',
      no: 'Not now',
    );
    if (yes == true) await _push.turnOn();
  }

  void _openTappedTrip() {
    final code = tappedTrip.value;
    if (code == null || !mounted) return;
    tappedTrip.value = null;
    Navigator.push(context, MaterialPageRoute(builder: (_) => TripScreen(code: code)));
  }

  void _refreshMoney() {
    ref.invalidate(myTripsProvider);
    ref.invalidate(notificationsProvider);
    ref.invalidate(testDollarsProvider);
    ref.invalidate(moneyRequestsProvider);
    ref.invalidate(myBusinessProvider);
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(title),
        action: SnackBarAction(label: 'See', onPressed: _openNotifications),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Tabs have no app bar, so ask for a clock and battery that can be read.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        systemNavigationBarColor: AppColors.surface,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        body: IndexedStack(index: currentIndex, children: pages),
        bottomNavigationBar: PremiumBottomNav(
          selectedIndex: currentIndex,
          onTap: (index) {
            setState(() {
              currentIndex = index;
            });

            if (index == 0) {
              ref.invalidate(notificationsProvider);
              ref.invalidate(myBusinessProvider);
            }
            if (index == 1) ref.invalidate(myTripsProvider);
            if (index == 0 || index == 2) {
              ref.read(walletDashboardProvider.notifier).refresh();
            }
          },
        ),
      ),
    );
  }
}
