import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/core/utils/destination.dart';
import 'package:kwanpay_app/core/utils/trip_link.dart';
import 'package:kwanpay_app/core/widgets/primary_button.dart';
import 'package:kwanpay_app/features/business/data/business_provider.dart';
import 'package:kwanpay_app/features/trips/data/trip.dart';
import 'package:kwanpay_app/features/trips/data/trip_service.dart';
import 'package:kwanpay_app/features/trips/trip_screen.dart';
import 'package:kwanpay_app/features/trips/trips_screen.dart';

import 'one_wallet_test.dart' show FakeBusiness;
import 'people/fakes.dart';

const tripCodeForTests = 'ABCDEFGH23';

/// A trip as the database describes it.
Trip trip({
  bool mine = false,
  double deposit = 30,
  List<String> paid = const [],
  String? due = 'deposit',
  double? amount = 30,
  bool cancelled = false,
  bool active = true,
}) => Trip.fromJson({
  'code': tripCodeForTests,
  'title': 'Cape Coast day trip',
  'customer': mine ? 'The Mensahs' : null,
  'note': 'Bring water',
  'starts_on': '2027-01-05',
  'items': [
    {'kind': 'tour', 'title': 'Castle tour for 2', 'amount': 60},
    {'kind': 'driver', 'title': 'Driver for the day', 'amount': 40.5},
  ],
  'total': 100.5,
  'deposit': deposit,
  'payments': [
    for (final part in paid) {'part': part, 'amount': 1, 'paid_at': '2026-12-31T10:00:00Z'},
  ],
  'due_part': due,
  'due_amount': amount,
  'cancelled': cancelled,
  'business_name': 'Coast Tours',
  'business_city': 'Cape Coast',
  'business_active': active,
  'mine': mine,
});

class FakeTrips implements TripService {
  final List<Trip> trips;
  Object? error;
  final made = <String, Object?>{};
  final cancelled = <String>[];
  FakeTrips(this.trips);

  @override
  Future<List<Trip>> mine() async => trips;

  @override
  Future<Trip?> open(String code) async => error != null ? throw error! : trips.firstOrNull;

  @override
  Future<Trip> create({
    required String title,
    required List<TripItem> items,
    double deposit = 0,
    DateTime? startsOn,
    String customer = '',
    String note = '',
  }) async {
    made.addAll({'title': title, 'items': items, 'deposit': deposit, 'note': note});
    trips.add(trip(mine: true));
    return trips.last;
  }

  @override
  Future<Trip> cancel(String code) async {
    cancelled.add(code);
    return trip(mine: true, due: null, amount: null, cancelled: true);
  }

  @override
  Future<String> paymentCode(String code) async => throw error ?? Exception('This trip was cancelled');
}

Future<FakeTrips> _show(WidgetTester tester, Widget screen, List<Trip> trips, {String? business, Object? error}) async {
  await tester.binding.setSurfaceSize(const Size(390, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final service = FakeTrips(trips)..error = error;
  await tester.pumpWidget(
    app(
      screen,
      overrides: [
        tripServiceProvider.overrideWithValue(service),
        businessServiceProvider.overrideWithValue(FakeBusiness(business)),
      ],
    ),
  );
  await tester.pumpAndSettle();
  return service;
}

const _screen = TripScreen(code: tripCodeForTests);

void main() {
  test('only a real trip link is a trip link', () {
    String? code(String link) => tripCode(Uri.parse(link));
    expect(code(tripLink(tripCodeForTests)), tripCodeForTests);
    expect(code('https://www.kwanpay.app/t/abcdefgh23'), tripCodeForTests);
    expect(code('https://app.kwanpay.app/?trip=ABCDEFGH23'), tripCodeForTests);
    expect(code('https://evil.example/t/ABCDEFGH23'), isNull);
    expect(code('https://evil.example/?trip=ABCDEFGH23'), isNull);
    expect(code('https://www.kwanpay.app/t/ABCDEFGH2'), isNull);
    expect(code('https://www.kwanpay.app/t/ABCDEFGH01'), isNull);
    expect(code('https://www.kwanpay.app/u/lily28'), isNull);
    expect((Destination.parse(tripLink(tripCodeForTests)) as TripDestination).code, tripCodeForTests);
  });

  test('the deposit is to the cent and always leaves something for later', () {
    expect(depositOf(100.5, 30), 30.15);
    expect(depositOf(33.33, 50), 16.67);
    expect(depositOf(0.01, 50), 0);
    expect(depositOf(100, 0), 0);
    expect(trip(deposit: 30.15).parts, [(TripPart.deposit, 30.15), (TripPart.balance, 70.35)]);
  });

  testWidgets('a traveler sees what they get and one button', (tester) async {
    await _show(tester, _screen, [trip()]);
    expect(find.text('Cape Coast day trip'), findsOneWidget);
    expect(find.text('Coast Tours · Cape Coast · 5 Jan 2027'), findsOneWidget);
    expect(find.text('Castle tour for 2'), findsOneWidget);
    expect(find.text('≈ GH₵ 1,206'), findsOneWidget);
    expect(find.text('Due now, to book'), findsOneWidget);
    expect(find.text('Pay deposit · 30.00 USDC'), findsOneWidget);
    expect(find.text('Share link'), findsNothing);
    expect(find.byTooltip('More'), findsNothing);
  });

  testWidgets('then the balance, then nothing', (tester) async {
    await _show(tester, _screen, [
      trip(paid: ['deposit'], due: 'balance', amount: 70.5),
    ]);
    expect(find.text('Pay balance · 70.50 USDC'), findsOneWidget);
    expect(find.textContaining('Paid '), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _show(tester, _screen, [
      trip(paid: ['deposit', 'balance'], due: null, amount: null),
    ]);
    expect(find.text('Paid in full. Enjoy your trip!'), findsOneWidget);
    expect(find.byType(PrimaryButton), findsNothing);
  });

  testWidgets('says why it cannot be paid', (tester) async {
    await _show(tester, _screen, [
      trip(paid: ['deposit'], due: null, amount: null, cancelled: true),
    ]);
    expect(find.textContaining('Ask them to return the 30.00 USDC'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _show(tester, _screen, [trip(active: false)]);
    expect(find.text('This business is not taking payments right now.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _show(tester, _screen, [trip()]);
    await tester.tap(find.byType(PrimaryButton));
    await tester.pumpAndSettle();
    expect(find.text('This trip was cancelled'), findsOneWidget);
  });

  testWidgets('a wrong link, and no signal', (tester) async {
    await _show(tester, _screen, []);
    expect(find.text("We couldn't find that trip"), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _show(tester, _screen, [], error: Exception('No signal'));
    expect(find.text('No signal'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('the business shares it, and can cancel it', (tester) async {
    final service = await _show(tester, _screen, [
      trip(mine: true, paid: ['deposit'], due: 'balance', amount: 70.5),
    ]);
    expect(find.text('The Mensahs · 5 Jan 2027'), findsOneWidget);
    expect(find.text('Waiting for payment'), findsOneWidget);
    expect(find.text('Share link'), findsOneWidget);
    expect(find.textContaining('Pay balance'), findsNothing);
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel trip'));
    await tester.pumpAndSettle();
    expect(find.textContaining('You have been paid 30.00 USDC'), findsOneWidget);
    await tester.tap(find.text('Keep it'));
    await tester.pumpAndSettle();
    expect(service.cancelled, isEmpty);
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel trip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel the trip'));
    await tester.pumpAndSettle();
    expect(service.cancelled, [tripCodeForTests]);
    expect(find.text('You cancelled this trip.'), findsOneWidget);
    expect(find.text('Share link'), findsNothing);
  });

  testWidgets('only an approved business can create a trip', (tester) async {
    final list = TripsScreen(loadBusinesses: () async => []);
    await _show(tester, list, []);
    expect(find.text('Create a trip'), findsNothing);
    expect(find.text('Your trips'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _show(tester, list, [], business: 'pending');
    expect(find.text('Create a trip'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _show(tester, list, [trip(mine: true)], business: 'approved');
    expect(find.text('Create a trip'), findsOneWidget);
    expect(find.text('The Mensahs · 5 Jan 2027 · Deposit due 30.00 USDC'), findsOneWidget);
  });

  testWidgets('creating a trip, from nothing to its link', (tester) async {
    final service = await _show(tester, TripsScreen(loadBusinesses: () async => []), [], business: 'approved');
    await tester.tap(find.text('Create a trip'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PrimaryButton, 'Create trip'));
    await tester.pumpAndSettle();
    expect(find.text('Give the trip a name.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Cape Coast day trip');

    Future<void> add(String button, String kind, String what, String price) async {
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, kind));
      await tester.enterText(find.widgetWithText(TextField, 'What is it?'), what);
      await tester.enterText(find.widgetWithText(TextField, 'Price'), price);
      await tester.tap(find.widgetWithText(PrimaryButton, 'Add'));
      await tester.pumpAndSettle();
    }

    await add("Add what's included", 'Tour', 'Castle tour', '0');
    expect(find.text('Enter a price, like 25.00.'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Price'), '60');
    await tester.tap(find.widgetWithText(PrimaryButton, 'Add'));
    await tester.pumpAndSettle();
    await add('Add something else', 'Driver', 'Driver for the day', '40.50');
    await add('Add something else', 'Meals', 'Lunch', '9');
    expect(find.text('109.50 USDC'), findsOneWidget);
    await tester.tap(find.text('Lunch'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove it'));
    await tester.pumpAndSettle();
    expect(find.text('They pay 30.15 USDC now and 70.35 USDC later.'), findsOneWidget);
    await tester.tap(find.text('None'));
    await tester.pumpAndSettle();
    expect(find.text('They pay 100.50 USDC in one go.'), findsOneWidget);
    await tester.tap(find.text('20%'));
    await tester.tap(find.widgetWithText(PrimaryButton, 'Create trip'));
    await tester.pumpAndSettle();
    expect(service.made['title'], 'Cape Coast day trip');
    expect(service.made['deposit'], 20.1);
    expect((service.made['items'] as List).length, 2);
    expect(find.text('Share link'), findsOneWidget);
  });

  testWidgets('everything fits with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _show(tester, _screen, [trip(mine: true)]);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await _show(tester, TripsScreen(loadBusinesses: () async => []), [trip(mine: true)], business: 'approved');
    await tester.tap(find.text('Create a trip'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
