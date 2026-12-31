import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/features/pay/models/listed_business.dart';
import 'package:kwanpay_app/features/business/data/business_provider.dart';
import 'package:kwanpay_app/features/trips/data/trip_service.dart';
import 'package:kwanpay_app/features/trips/trips_screen.dart';

import 'features/one_wallet_test.dart' show FakeBusiness;
import 'features/people/fakes.dart';
import 'features/trips_test.dart' show FakeTrips;

const _eatery = ListedBusiness(id: 'b1', name: "Enono's Eatery", category: 'food', city: 'Accra', country: 'GH');

Future<void> _show(WidgetTester tester, Future<List<ListedBusiness>> Function() load) async {
  await tester.binding.setSurfaceSize(const Size(390, 1200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    app(
      TripsScreen(loadBusinesses: load),
      overrides: [
        businessServiceProvider.overrideWithValue(FakeBusiness(null)),
        tripServiceProvider.overrideWithValue(FakeTrips([])),
      ],
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('listed business shows a readable category and place', () {
    expect(_eatery.categoryLabel, 'Food and drink');
    expect(_eatery.place, 'Accra, Ghana');
    expect(_eatery.matches('accra'), isTrue);
    expect(_eatery.matches('food'), isTrue);
    expect(_eatery.matches('hotel'), isFalse);
    final parsed = ListedBusiness.fromJson({
      'id': 'x',
      'display_name': ' Coast Tours ',
      'category': 'tours',
      'city': 'Cape Coast',
      'country': 'GH',
    });
    expect(parsed.name, 'Coast Tours');
    expect(parsed.categoryLabel, 'Tours');
  });

  testWidgets('shows only approved businesses, no hard-coded operator', (tester) async {
    await _show(tester, () async => [_eatery]);

    expect(find.text("Enono's Eatery"), findsOneWidget);
    expect(find.text('Food and drink · Accra, Ghana'), findsOneWidget);
    expect(find.textContaining('TransVista'), findsNothing);
  });

  testWidgets('tapping a business explains how to pay it', (tester) async {
    await _show(tester, () async => [_eatery]);

    await tester.tap(find.text("Enono's Eatery"));
    await tester.pumpAndSettle();

    expect(find.text('Reviewed and approved by KwanPay'), findsOneWidget);
    expect(find.textContaining("Ask them for their KwanPay code"), findsOneWidget);
    expect(find.text('Scan their code'), findsOneWidget);
    expect(find.text('Type the code they sent'), findsOneWidget);
  });

  testWidgets('says plainly when no business is listed yet', (tester) async {
    await _show(tester, () async => []);
    expect(find.text('No businesses listed yet'), findsOneWidget);
  });

  testWidgets('offers a retry when the list cannot load', (tester) async {
    await _show(tester, () async => throw Exception('offline'));
    expect(find.text("We couldn't load businesses"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
}
