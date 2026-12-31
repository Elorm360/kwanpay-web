import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/features/business/data/business_models.dart';
import 'package:kwanpay_app/features/business/data/business_provider.dart';
import 'package:kwanpay_app/features/business/data/business_service.dart';
import 'package:kwanpay_app/features/business/presentation/business_home_screen.dart';
import 'package:kwanpay_app/features/home/presentation/home_screen.dart';
import 'package:kwanpay_app/features/navigation/home_tab.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'people/fakes.dart';

BusinessPaymentRequest code(double amount, {bool paid = true}) => BusinessPaymentRequest(
  id: 'r$amount',
  reference: 'KWP-REQ-0000000000000000',
  amount: amount,
  description: 'Airport pickup',
  paymentUri: 'web+stellar:pay?destination=G',
  status: paid ? 'paid' : 'cancelled',
  expiresAt: DateTime.now(),
  paidAt: paid ? DateTime.now() : null,
  createdAt: DateTime.now(),
);

class FakeBusiness implements BusinessService {
  final String? status;
  final String country;
  final asked = <double>[];
  FakeBusiness(this.status, {this.country = 'GH'});

  @override
  Future<OwnedBusiness?> myBusiness() async => status == null
      ? null
      : OwnedBusiness(id: 'b', name: 'Coast Tours', status: status!, receivingAddress: 'G', country: country);

  @override
  Future<List<BusinessPaymentRequest>> requests({int limit = 50}) async => [code(41.67)];

  @override
  Future<BusinessPaymentRequest> create({
    required double amount,
    String? description,
    String? bookingReference,
    int validForMinutes = 30,
  }) async {
    asked.add(amount);
    return code(amount);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<FakeBusiness> open(
    WidgetTester tester, {
    String? status,
    String country = 'GH',
    AccountUse? use,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(360 * 3, 780 * 3);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final service = FakeBusiness(status, country: country);
    await tester.pumpWidget(
      app(
        const HomeTab(),
        overrides: [businessServiceProvider.overrideWithValue(service), accountUseProvider.overrideWith((ref) => use)],
      ),
    );
    await tester.pumpAndSettle();
    return service;
  }

  testWidgets('a traveler sees only their wallet', (tester) async {
    await open(tester, use: AccountUse.travel);
    expect(find.text('Scan to pay'), findsOneWidget);
    expect(find.text('Business'), findsNothing);
    expect(find.byType(BusinessHomeScreen), findsNothing);
  });

  testWidgets('an owner opens on the business, with their wallet a tap away', (tester) async {
    await open(tester, status: 'approved', use: AccountUse.business);
    expect(find.text('Coast Tours'), findsOneWidget);
    expect(find.text('Ask for payment'), findsOneWidget);
    expect(find.text('≈ GH₵ 500'), findsNWidgets(2)); // today, and the payment
    expect(find.text('Scan to pay'), findsNothing);

    await tester.tap(find.text('My wallet'));
    await tester.pumpAndSettle();
    expect(find.text('Scan to pay'), findsOneWidget);
    expect(find.text('Ask for payment'), findsNothing);
  });

  testWidgets('someone who said business but has none is asked to register, and can say no', (tester) async {
    await open(tester, use: AccountUse.business);
    expect(find.text('Register your business'), findsOneWidget);
    expect(find.text("I don't run a business"), findsOneWidget);
  });

  testWidgets('a business that was turned down opens on the wallet', (tester) async {
    await open(tester, status: 'rejected', use: AccountUse.business);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Scan to pay'), findsOneWidget);
  });

  testWidgets('both sides fit with very large text', (tester) async {
    await open(tester, status: 'approved', use: AccountUse.business, textScale: 2);
    await tester.tap(find.text('My wallet'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a Ghana business types cedis and asks for the same in dollars', (tester) async {
    final service = await open(tester, status: 'approved', use: AccountUse.business);
    await tester.tap(find.text('Ask for payment'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '500');
    await tester.pumpAndSettle();
    expect(find.text("41.67 USDC at today's rate"), findsOneWidget);
    await tester.tap(find.text('Show payment code'));
    await tester.pumpAndSettle();
    expect(service.asked, [41.67]);
    expect(find.text('≈ GH₵ 500'), findsOneWidget);
  });

  testWidgets('a business elsewhere types dollars', (tester) async {
    final service = await open(tester, status: 'approved', country: 'KE', use: AccountUse.business);
    await tester.tap(find.text('Ask for payment'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '25');
    await tester.tap(find.text('Show payment code'));
    await tester.pumpAndSettle();
    expect(service.asked, [25]);
    expect(find.textContaining('GH₵'), findsNothing);
  });
}
