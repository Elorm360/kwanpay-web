import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/core/services/people_service.dart';
import 'package:kwanpay_app/core/utils/destination.dart';
import 'package:kwanpay_app/features/home/presentation/home_screen.dart';
import 'package:kwanpay_app/features/people/requests_screen.dart';
import 'package:kwanpay_app/features/receive/ask_screen.dart';
import 'package:kwanpay_app/features/receive/receive_screen.dart';
import 'package:kwanpay_app/features/receipts/receipt_details.dart';
import 'package:kwanpay_app/features/send/presentation/confirm_send_screen.dart';
import 'package:kwanpay_app/features/send/presentation/send_screen.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  void phone(WidgetTester tester, {double textScale = 1}) {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
  }

  /// Drags the coin the whole way, in steps, as a finger would.
  Future<void> slide(WidgetTester tester, {double upTo = 1}) async {
    final road = tester.getRect(find.byKey(const Key('road-slider')));
    final scale = road.width / 290;
    Offset on(double x, double y) => road.topLeft + Offset(x, y) * scale;
    // Along the painted curve, from "you" to the ring.
    final stops = [
      on(36, 212), on(48, 178), on(70, 154), on(95, 140), on(120, 129), on(143, 113), //
      on(156, 92), on(170, 68), on(190, 50), on(220, 39), on(252, 36),
    ];
    final finger = await tester.startGesture(stops.first);
    final last = (10 * upTo).round();
    for (var i = 1; i <= last; i++) {
      for (var step = 1; step <= 8; step++) {
        await finger.moveTo(Offset.lerp(stops[i - 1], stops[i], step / 8)!);
        await tester.pump(const Duration(milliseconds: 8));
      }
    }
    await finger.up();
    await tester.pump();
  }

  Widget confirm(FakePeople people, {String? requestId}) => app(
    ConfirmSendScreen(person: lily, amount: 2.5, requestId: requestId, checkEvery: const Duration(milliseconds: 10)),
    people: people,
  );

  testWidgets('the title can be read on the dark confirm screen', (tester) async {
    await tester.pumpWidget(confirm(FakePeople()));
    final title = tester.renderObject<RenderParagraph>(find.text('Check and send'));
    expect(title.text.style?.color, Colors.white);
  });

  group('what was typed or scanned', () {
    test('tags, phone numbers and wallet addresses are told apart', () {
      expect((Destination.parse(' @Lily28 ') as TagDestination).tag, 'lily28');
      expect(Destination.parse('024 412 3456'), isA<PhoneDestination>());
      expect(Destination.parse('+233 24 412 3456'), isA<PhoneDestination>());
      expect(Destination.parse('G${'A' * 55}'), isA<WalletDestination>());
      for (final bad in ['', 'ab', '1ama', 'a__b', 'ama_', 'two words', 'a' * 21]) {
        expect(Destination.parse(bad), isNull, reason: bad);
      }
    });

    test("a person's code comes back as the same tag and amount", () {
      final to = Destination.parse(personLink('lily28', amount: 2.5)) as TagDestination;
      expect((to.tag, to.amount), ('lily28', 2.5));
      expect((Destination.parse(personLink('lily28')) as TagDestination).amount, isNull);
    });

    test('links to other places are not people', () {
      for (final bad in [
        'https://kwanpay.app.evil.com/u/lily28',
        'https://evil.com/u/lily28',
        'http://www.kwanpay.app/u/lily28',
        'https://www.kwanpay.app/contact',
      ]) {
        expect(Destination.parse(bad), isNull, reason: bad);
      }
    });

    test('amounts', () {
      expect(parseAmount('1,250.5'), 1250.5);
      for (final bad in ['', '0', '-1', '2.555', '1e5', 'abc']) {
        expect(parseAmount(bad), isNull, reason: bad);
      }
    });
  });

  group('home', () {
    testWidgets('shows the balance in USDC with the cedis under it, people and activity', (tester) async {
      phone(tester);
      await tester.pumpWidget(
        app(const HomeScreen(), transactions: [transfer(incoming: true), transfer(incoming: false)]),
      );
      await tester.pumpAndSettle();
      expect(find.text('45.00'), findsOneWidget);
      expect(find.text("≈ GH₵ 540 at today's rate"), findsOneWidget);
      expect(find.text('@ama'), findsOneWidget);
      expect(find.text('@lily28'), findsOneWidget);
      expect(find.text('From Kofi Boateng'), findsOneWidget);
      expect(find.text('+12.50 USDC'), findsOneWidget);
      expect(find.text('To Lily Mensah'), findsOneWidget);
      expect(find.text('−2.50 USDC'), findsOneWidget);
      expect(find.text('≈ GH₵ 30'), findsOneWidget);
    });

    testWidgets('the demo payment is offered until someone has paid', (tester) async {
      phone(tester);
      await tester.pumpWidget(app(const HomeScreen(), balance: () async => 0));
      await tester.pumpAndSettle();
      expect(find.text('Try your first payment'), findsNothing); // nothing to pay with
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(const HomeScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Try your first payment'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(const HomeScreen(), transactions: [payment()]));
      await tester.pumpAndSettle();
      expect(find.text('Try your first payment'), findsNothing);
    });

    testWidgets('Send slides up its ways to pay, and a tag goes on to who and how much', (tester) async {
      phone(tester);
      await tester.pumpWidget(app(const HomeScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(find.text('Where is it going?'), findsOneWidget);
      await tester.tap(find.text('KwanPay tag'));
      await tester.pumpAndSettle();
      expect(find.byType(SendScreen), findsOneWidget);
    });

    testWidgets('Receive slides up its ways in, also with very large text', (tester) async {
      phone(tester, textScale: 2);
      await tester.pumpWidget(app(const HomeScreen(), transactions: [transfer(incoming: true)]));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Receive'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('My tag and QR code'));
      await tester.pumpAndSettle();
      expect(find.byType(ReceiveScreen), findsOneWidget);
    });

    testWidgets("ways that aren't ready say so and do nothing", (tester) async {
      phone(tester);
      await tester.pumpWidget(app(const HomeScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(find.text('Soon'), findsNWidgets(3));
      await tester.tap(find.text('Mobile Money'));
      await tester.pumpAndSettle();
      expect(find.text('Where is it going?'), findsOneWidget);
    });

    testWidgets('requesting money without a tag chooses one first', (tester) async {
      phone(tester);
      final people = FakePeople(tag: null);
      await tester.pumpWidget(app(const HomeScreen(), people: people));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Receive'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Request money'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'ama_k');
      await tester.tap(find.text('Save tag'));
      await tester.pumpAndSettle();
      expect(find.byType(AskScreen), findsOneWidget);
    });

    testWidgets('hiding the balance hides the cedis too', (tester) async {
      phone(tester);
      await tester.pumpWidget(app(const HomeScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Hide balance'));
      await tester.pumpAndSettle();
      expect(find.text('45.00'), findsNothing);
      expect(find.textContaining('540'), findsNothing);
    });

    testWidgets("a balance that can't be read says so, and never shows zero", (tester) async {
      phone(tester);
      await tester.pumpWidget(app(const HomeScreen(), balance: () async => throw Exception('down')));
      await tester.pumpAndSettle();
      expect(find.text("We can't show your balance right now."), findsOneWidget);
      expect(find.text('0.00'), findsNothing);
    });

    testWidgets('someone new, with no wallet yet, is shown how to start', (tester) async {
      phone(tester);
      await tester.pumpWidget(app(const HomeScreen(), balance: () async => null));
      await tester.pumpAndSettle();
      expect(find.text('Get free test money'), findsOneWidget);
    });

    testWidgets('nobody with a wallet is asked to set one up', (tester) async {
      phone(tester);
      await tester.pumpWidget(app(const HomeScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Get free test money'), findsNothing);
    });

    testWidgets('someone asking for money shows first', (tester) async {
      phone(tester);
      await tester.pumpWidget(app(const HomeScreen(), people: FakePeople(waiting: [request()])));
      await tester.pumpAndSettle();
      expect(find.text('Lily Mensah asks for 12.50 USDC'), findsOneWidget);
    });
  });

  group('choosing who and how much', () {
    testWidgets('shows the name, then goes on to check it', (tester) async {
      phone(tester);
      await tester.pumpWidget(app(const SendScreen()));
      await tester.enterText(find.byType(TextField).at(0), '@Lily28');
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
      expect(find.text('Lily Mensah'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(1), '2.50');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.byType(ConfirmSendScreen), findsOneWidget);
    });

    testWidgets('an unknown tag, a phone number and too much money all stop here', (tester) async {
      phone(tester);
      await tester.pumpWidget(app(const SendScreen()));
      final to = find.byType(TextField).at(0);
      await tester.enterText(to, 'nobody');
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
      expect(find.textContaining('Nobody else has that tag'), findsOneWidget);

      await tester.enterText(to, '0244123456');
      await tester.pumpAndSettle();
      expect(find.textContaining('Mobile Money is coming soon'), findsOneWidget);

      await tester.enterText(to, 'lily28');
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
      await tester.enterText(find.byType(TextField).at(1), '46');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('You have 45.00 USDC.'), findsOneWidget);
      expect(find.byType(ConfirmSendScreen), findsNothing);
    });
  });

  group('sliding to send', () {
    testWidgets('sends once when the coin reaches the ring', (tester) async {
      phone(tester);
      final people = FakePeople();
      await tester.pumpWidget(confirm(people));
      await tester.pumpAndSettle();
      await slide(tester);
      await tester.pumpAndSettle();
      expect(people.sentReferences, hasLength(1));
      expect(find.text('It arrived'), findsOneWidget);
    });

    testWidgets('letting go early, or touching elsewhere on the road, sends nothing', (tester) async {
      phone(tester);
      final people = FakePeople();
      await tester.pumpWidget(confirm(people));
      await tester.pumpAndSettle();
      await slide(tester, upTo: 0.6);
      await tester.pumpAndSettle();
      final road = tester.getRect(find.byKey(const Key('road-slider')));
      await tester.dragFrom(road.topRight + const Offset(-60, 40), const Offset(40, 0));
      await tester.pumpAndSettle();
      expect(people.sentReferences, isEmpty);
      expect(find.byType(ConfirmSendScreen), findsOneWidget);
    });

    testWidgets('a lost answer is checked with the same reference', (tester) async {
      phone(tester);
      final people = FakePeople(answers: [SendResult.checking, SendResult.checking, SendResult.sent]);
      await tester.pumpWidget(confirm(people));
      await tester.pumpAndSettle();
      await slide(tester);
      await tester.pumpAndSettle();
      expect(people.sentReferences, hasLength(3));
      expect(people.sentReferences.toSet(), hasLength(1));
      expect(find.text('It arrived'), findsOneWidget);
    });

    testWidgets('never claims it arrived while unsure', (tester) async {
      phone(tester);
      await tester.pumpWidget(confirm(FakePeople(answers: [SendResult.checking])));
      await tester.pumpAndSettle();
      await slide(tester);
      await tester.pumpAndSettle();
      expect(find.text('On its way'), findsOneWidget);
      expect(find.text('It arrived'), findsNothing);
    });

    testWidgets('after an unclear error, trying again keeps the same reference', (tester) async {
      phone(tester);
      final people = FakePeople(answers: [Exception('connection lost'), SendResult.sent]);
      await tester.pumpWidget(confirm(people));
      await tester.pumpAndSettle();
      await slide(tester);
      await tester.pumpAndSettle();
      await slide(tester);
      await tester.pumpAndSettle();
      expect(people.sentReferences, hasLength(2));
      expect(people.sentReferences.toSet(), hasLength(1));
    });

    testWidgets('only a certain refusal starts a new payment', (tester) async {
      phone(tester);
      final people = FakePeople(answers: [const SendRefused('Not enough money.'), SendResult.sent]);
      await tester.pumpWidget(confirm(people));
      await tester.pumpAndSettle();
      await slide(tester);
      await tester.pumpAndSettle();
      expect(find.text('Not enough money.'), findsOneWidget);
      await slide(tester);
      await tester.pumpAndSettle();
      expect(people.sentReferences.toSet(), hasLength(2));
    });

    testWidgets('anyone can use a button instead', (tester) async {
      phone(tester);
      final people = FakePeople();
      await tester.pumpWidget(confirm(people));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use a button instead'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send 2.50 USDC'));
      await tester.pumpAndSettle();
      expect(people.sentReferences, hasLength(1));
    });

    testWidgets('screen readers get the button without asking', (tester) async {
      phone(tester);
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        accessibleNavigation: true,
      );
      await tester.pumpWidget(confirm(FakePeople()));
      await tester.pumpAndSettle();
      expect(find.text('Send 2.50 USDC'), findsOneWidget);
    });
  });

  group('receiving', () {
    testWidgets('the code holds my tag, and an amount if I set one', (tester) async {
      phone(tester);
      await tester.pumpWidget(app(const ReceiveScreen()));
      await tester.pumpAndSettle();
      expect(find.text('@ama'), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
      await tester.tap(find.text('Add an amount'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '2.5');
      await tester.tap(find.text('Set'));
      await tester.pumpAndSettle();
      expect(find.text('Asking for 2.50 USDC'), findsOneWidget);
    });

    testWidgets('without a tag it offers to choose one', (tester) async {
      phone(tester);
      final people = FakePeople(tag: null);
      await tester.pumpWidget(app(const ReceiveScreen(), people: people));
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsNothing);
      await tester.tap(find.text('Choose my tag'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Ama_K');
      await tester.tap(find.text('Save tag'));
      await tester.pumpAndSettle();
      expect(people.tag, 'ama_k');
      expect(find.byType(QrImageView), findsOneWidget);
    });

    testWidgets('asking someone sends their tag, the amount and the note', (tester) async {
      phone(tester);
      final people = FakePeople();
      await tester.pumpWidget(app(const AskScreen(), people: people));
      await tester.enterText(find.byType(TextField).at(0), '@lily28');
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
      await tester.enterText(find.byType(TextField).at(1), '12.5');
      await tester.enterText(find.byType(TextField).at(2), 'Lunch');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send request'));
      await tester.pumpAndSettle();
      expect(people.asked, [('lily28', 12.5, 'Lunch')]);
      expect(find.text('Request sent'), findsOneWidget);
    });

    testWidgets('a request can be declined, or paid as that request', (tester) async {
      phone(tester);
      final people = FakePeople(waiting: [request()]);
      await tester.pumpWidget(app(const RequestsScreen(), people: people));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pay'));
      await tester.pumpAndSettle();
      await slide(tester);
      await tester.pumpAndSettle();
      expect(people.sentRequests, ['req-1']);

      final other = FakePeople(waiting: [request()]);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(const RequestsScreen(), people: other));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      expect(other.closed, ['req-1']);
    });

    testWidgets('answered requests have nothing left to press', (tester) async {
      phone(tester);
      await tester.pumpWidget(
        app(
          const RequestsScreen(),
          people: FakePeople(
            waiting: [
              request(status: 'paid'),
              request(incoming: false, status: 'expired'),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(TextButton), findsNothing);
    });
  });

  test('receipts name the person, not a wallet', () {
    final sent = ReceiptDetails.from(transfer(incoming: false));
    expect(sent.title, 'Sent to Lily Mensah');
    expect(sent.lines.firstWhere((l) => l.label == 'To').value, 'Lily Mensah (@lily28)');
    final received = ReceiptDetails.from(transfer(incoming: true));
    expect(received.title, 'Received from Kofi Boateng');
    expect(received.lines.firstWhere((l) => l.label == 'For').value, 'Lunch');
    expect(received.amount, '+ USDC 12.50');
    expect(ReceiptDetails.from(transfer(incoming: false, status: 'Failed')).title, 'Transfer to Lily Mensah');
  });
}
