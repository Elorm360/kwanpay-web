import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_notification.dart';

/// The signed-in person's latest notifications, newest first. Refresh with
/// `ref.invalidate(notificationsProvider)`.
final notificationsProvider = FutureProvider.autoDispose<List<AppNotification>>((ref) async {
  final client = Supabase.instance.client;
  if (client.auth.currentUser == null) return const [];
  final rows = await client
      .from('notifications')
      .select('id, kind, title, body, reference, created_at, read_at')
      .order('created_at', ascending: false)
      .limit(50);
  return rows.map(AppNotification.fromJson).toList();
});

/// How many are unread, for the badge on the bell. Zero while loading.
final unreadNotificationsProvider = Provider.autoDispose<int>((ref) {
  final list = ref.watch(notificationsProvider).valueOrNull ?? const [];
  return list.where((n) => !n.isRead).length;
});

Future<void> markNotificationsRead() =>
    Supabase.instance.client.rpc('mark_notifications_read');
