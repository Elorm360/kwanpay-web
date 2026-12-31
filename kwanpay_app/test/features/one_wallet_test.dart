import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/features/business/data/business_models.dart';
import 'package:kwanpay_app/features/business/data/business_provider.dart';
import 'package:kwanpay_app/features/business/data/business_service.dart';
import 'package:kwanpay_app/features/business/presentation/business_home_screen.dart';
import 'package:kwanpay_app/features/receipts/receipt_details.dart';
import 'package:kwanpay_app/core/models/transaction_model.dart';
import 'package:kwanpay_app/features/home/presentation/home_screen.dart';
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

  /// Whether its account can receive yet, and whether opening it works.
  bool ready;
  final bool opens;
  final String country;
  final asked = <double>[];
  FakeBusiness(this.status, {this.country = 'GH', this.ready = true, this.opens = true});

  @override
  Future<void> openReceivingAccount() async {
    if (!opens) throw Exception('Not now');
    ready = true;
  }

  @override
  Future<OwnedBusiness?> myBusiness() async => status == null
      ? null
      : OwnedBusiness(
          id: 'b',
          name: 'Coast Tours',
          status: status!,
          receivingAddress: ready ? 'G' : null,
          country: country,
        );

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
    FakeBusiness? business,
    Widget screen = const HomeScreen(),
    List<TransactionModel> transactions = const [],
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(360 * 3, 780 * 3);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final service = business ?? FakeBusiness(null);
    await tester.pumpWidget(
      app(screen, transactions: transactions, overrides: [businessServiceProvider.overrideWithValue(service)]),
    );
    await tester.pumpAndSettle();
    return service;
  }

  Future<void> ask(WidgetTester tester, String amount) async {
    await tester.tap(find.text('Receive'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ask for payment'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, amount);
    await tester.pumpAndSettle();
  }

  const askCustomer = 'Ask for payment';

  Future<void> receive(WidgetTester tester) async {
    await tester.tap(find.text('Receive'));
    await tester.pumpAndSettle();
    expect(find.text('Receive money'), findsOneWidget);
  }

  testWidgets('Home has Receive and Send, and nothing else to press', (tester) async {
    await open(tester, business: FakeBusiness('approved'));
    expect(find.text('Receive'), findsOneWidget);
    expect(find.text('Send'), findsOneWidget);
    expect(find.text('Scan to pay'), findsNothing);
    expect(find.text(askCustomer), findsNothing);
  });

  testWidgets('only an approved business can ask a customer, inside Receive', (tester) async {
    for (final status in [null, 'pending', 'rejected', 'suspended']) {
      await open(tester, business: FakeBusiness(status));
      await receive(tester);
      expect(find.text(askCustomer), findsNothing, reason: '$status');
      await tester.pumpWidget(const SizedBox());
    }
    await open(tester, business: FakeBusiness('approved'));
    await receive(tester);
    expect(find.text(askCustomer), findsOneWidget);
    expect(find.text('A QR code for your customers'), findsOneWidget);
  });

  testWidgets('a newly approved business is made ready on its own', (tester) async {
    final service = await open(tester, business: FakeBusiness('approved', ready: false));
    expect(service.ready, isTrue);
    await receive(tester);
    expect(find.text(askCustomer), findsOneWidget);
  });

  testWidgets('if that fails, Receive still works', (tester) async {
    await open(tester, business: FakeBusiness('approved', ready: false, opens: false));
    await receive(tester);
    expect(find.text('My tag and QR code'), findsOneWidget);
    expect(find.text(askCustomer), findsNothing);
  });

  testWidgets('Home and its menus fit with very large text', (tester) async {
    await open(tester, business: FakeBusiness('approved'), textScale: 2);
    await receive(tester);
    await tester.binding.handlePopRoute(); // the menu fills the screen
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Send'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(find.text('Send money'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a Ghana business types USDC and sees about how many cedis', (tester) async {
    final service = await open(tester, business: FakeBusiness('approved'));
    await ask(tester, '41.67');
    expect(find.text('about GH₵ 500'), findsOneWidget);
    await tester.tap(find.text('Show payment code'));
    await tester.pumpAndSettle();
    expect(service.asked, [41.67]);
    expect(find.text('41.67 USDC'), findsOneWidget);
    expect(find.text('≈ GH₵ 500'), findsOneWidget);
  });

  testWidgets('a business elsewhere sees no cedis', (tester) async {
    final service = await open(tester, business: FakeBusiness('approved', country: 'KE'));
    await ask(tester, '25');
    expect(find.textContaining('GH₵'), findsNothing);
    await tester.tap(find.text('Show payment code'));
    await tester.pumpAndSettle();
    expect(service.asked, [25]);
  });

  testWidgets('the business page shows today and its payments', (tester) async {
    await open(tester, business: FakeBusiness('approved'), screen: const BusinessHomeScreen());
    expect(find.text('Coast Tours'), findsOneWidget);
    expect(find.text('41.67 USDC'), findsNWidgets(2)); // today, and the payment
    expect(find.textContaining('≈ GH₵ 500'), findsNWidgets(2));
    expect(find.text('Statements'), findsOneWidget);
  });

  testWidgets('a customer payment reads as one in Activity and on its receipt', (tester) async {
    final paid = TransactionModel(
      id: 'c',
      type: 'Receive',
      amount: 41.67,
      currency: 'USDC',
      status: 'Completed',
      description: 'Customer payment · BK1 · Airport pickup',
      createdAt: DateTime.now(),
      reference: 'KWP-REQ-0123456789ABCDEF-R',
      provider: 'stellar_testnet',
      providerReference: 'KWP-REQ-0123456789ABCDEF',
    );
    await open(tester, business: FakeBusiness('approved'), transactions: [paid]);
    await tester.scrollUntilVisible(find.text('Customer payment'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('+41.67 USDC'), findsOneWidget);
    final receipt = ReceiptDetails.from(paid);
    expect(receipt.title, 'Customer payment');
    expect(receipt.lines.any((l) => l.label == 'For' && l.value == 'BK1 · Airport pickup'), isTrue);
  });
}
