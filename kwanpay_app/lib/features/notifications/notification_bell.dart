import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import 'notifications_provider.dart';
import 'notifications_screen.dart';

/// The bell on Home, with how many are unread.
class NotificationBell extends ConsumerWidget {
  /// White on Home's indigo; dark everywhere else.
  final Color color;

  const NotificationBell({super.key, this.color = AppColors.textPrimary});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadNotificationsProvider);
    return IconButton(
      iconSize: 28,
      constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
      color: color,
      tooltip: unread == 0 ? 'Notifications' : 'Notifications, $unread new',
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const NotificationsScreen()),
      ),
      icon: Badge(
        isLabelVisible: unread > 0,
        backgroundColor: AppColors.error,
        label: Text(unread > 9 ? '9+' : '$unread'),
        child: const Icon(Icons.notifications_none_rounded),
      ),
    );
  }
}
