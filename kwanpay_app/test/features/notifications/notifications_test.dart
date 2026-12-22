import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/features/notifications/app_notification.dart';
import 'package:kwanpay_app/features/notifications/notification_bell.dart';
import 'package:kwanpay_app/features/notifications/notifications_provider.dart';
import 'package:kwanpay_app/features/notifications/notifications_screen.dart';
import 'package:kwanpay_app/features/notifications/push_service.dart';

AppNotification note(String id, {String kind = 'payment_received', bool read = false}) =>
    AppNotification.fromJson({
      'id': id,
      'kind': kind,
      'title': 'You received USD 1.50',
      'body': 'Fresh coconut $id',
      'reference': 'KWP-REQ-$id',
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'read_at': read ? '2026-12-22T10:00:00Z' : null,
    });

void main() {
  Widget app(Widget child, Future<List<AppNotification>> Function() load) => ProviderScope(
    overrides: [notificationsProvider.overrideWith((ref) => load())],
    child: MaterialApp(home: child),
  );

  Widget screen(Future<List<AppNotification>> Function() load, {
    Future<void> Function()? markRead,
    bool canTurnOn = false,
  }) => app(
    NotificationsScreen(markRead: markRead ?? () async {}, canTurnOn: () async => canTurnOn),
    load,
  );

  test('reads a row from the database', () {
    final n = note('A', kind: 'payment_unmatched');
    expect(n.isRead, isFalse);
    expect(n.isForBusiness, isTrue);
    expect(n.needsAttention, isTrue);
    expect(note('B', kind: 'payment_sent', read: true).isForBusiness, isFalse);
  });

  testWidgets('the bell counts unread ones only', (tester) async {
    await tester.pumpWidget(app(
      const Scaffold(body: NotificationBell()),
      () async => [note('A'), note('B'), note('C', read: true)],
    ));
    await tester.pumpAndSettle();
    expect(find.text('2'), findsOneWidget);
    expect(find.byTooltip('Notifications, 2 new'), findsOneWidget);
  });

  testWidgets('no badge when everything is read', (tester) async {
    await tester.pumpWidget(app(
      const Scaffold(body: NotificationBell()),
      () async => [note('A', read: true)],
    ));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Notifications'), findsOneWidget);
    expect(find.text('1'), findsNothing);
    expect(find.text('0'), findsNothing);
  });

  testWidgets('opening the list marks new ones read once, and keeps them highlighted', (tester) async {
    var read = false;
    var calls = 0;
    await tester.pumpWidget(screen(
      () async => [note('A', read: read)],
      markRead: () async {
        calls++;
        read = true;
      },
    ));
    await tester.pumpAndSettle();
    expect(find.text('You received USD 1.50'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(calls, 1);
    expect(find.bySemanticsLabel(RegExp(r'\bNew\b')), findsOneWidget);
  });

  testWidgets('says so when there is nothing yet', (tester) async {
    await tester.pumpWidget(screen(() async => []));
    await tester.pumpAndSettle();
    expect(find.text('Nothing yet'), findsOneWidget);
    expect(find.text('Turn on'), findsNothing);
  });

  testWidgets('offers to turn phone notifications on when they are off', (tester) async {
    await tester.pumpWidget(screen(() async => [], canTurnOn: true));
    await tester.pumpAndSettle();
    expect(find.text('Turn on'), findsOneWidget);
  });

  testWidgets('a failed load can be tried again', (tester) async {
    var fail = true;
    await tester.pumpWidget(screen(() async {
      if (fail) throw Exception('offline');
      return [note('A', read: true)];
    }));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't load your notifications"), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Fresh coconut A'), findsOneWidget);
  });

  testWidgets('one that arrives while the app is open is shown by the phone', (tester) async {
    const channel = MethodChannel('app.kwanpay/notifications');
    MethodCall? shown;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      shown = call;
      return null;
    });
    const message = RemoteMessage(
      messageId: 'm1',
      notification: RemoteNotification(
        title: 'Payment made',
        body: 'You paid USD 1.50.',
        android: AndroidNotification(tag: 'n1'),
      ),
    );
    expect(await PushService.instance.show(message), isTrue);
    expect(shown?.method, 'show');
    expect(shown?.arguments, {
      'messageId': 'm1',
      'tag': 'n1',
      'title': 'Payment made',
      'body': 'You paid USD 1.50.',
    });
    messenger.setMockMethodCallHandler(channel, (_) => throw PlatformException(code: 'refused'));
    expect(await PushService.instance.show(message), isFalse);
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('without Firebase, everything is a quiet no', () async {
    final push = PushService.instance;
    expect(push.isSupported, isFalse);
    expect(await push.isOn(), isFalse);
    expect(await push.shouldAsk(), isFalse);
    expect(await push.turnOn(), isFalse);
    expect(await push.openedFromNotification(), isFalse);
    await push.registerPhone();
    await push.forgetPhone();
  });
}
