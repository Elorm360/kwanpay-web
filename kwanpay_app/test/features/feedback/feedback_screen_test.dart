import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/features/feedback/feedback_screen.dart';

/// A phone-sized screen, so the whole form fits.
void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('sends the chosen kind and message, then thanks', (tester) async {
    _phone(tester);
    FeedbackKind? sentKind;
    String? sentMessage;
    String? sentScreen;
    await tester.pumpWidget(MaterialApp(
      home: FeedbackScreen(
        screen: 'profile',
        send: (kind, message, screen) async {
          sentKind = kind;
          sentMessage = message;
          sentScreen = screen;
        },
      ),
    ));

    await tester.tap(find.text('An idea'));
    await tester.enterText(find.byType(TextField), '  Show prices in cedis on receipts  ');
    await tester.ensureVisible(find.byType(ElevatedButton));
    await tester.pump();
    await tester.tap(find.byType(ElevatedButton));
    await tester.pumpAndSettle();

    expect(sentKind, FeedbackKind.idea);
    expect(sentMessage, 'Show prices in cedis on receipts');
    expect(sentScreen, 'profile');
    expect(find.text('Thank you'), findsOneWidget);
  });

  testWidgets('asks for more when the message is too short', (tester) async {
    _phone(tester);
    var called = false;
    await tester.pumpWidget(MaterialApp(
      home: FeedbackScreen(send: (_, _, _) async => called = true),
    ));
    await tester.enterText(find.byType(TextField), 'ok');
    await tester.ensureVisible(find.byType(ElevatedButton));
    await tester.pump();
    await tester.tap(find.byType(ElevatedButton));
    await tester.pump();

    expect(called, isFalse);
    expect(find.textContaining('a little more'), findsOneWidget);
  });

  testWidgets('shows an error and keeps the message when sending fails', (tester) async {
    _phone(tester);
    await tester.pumpWidget(MaterialApp(
      home: FeedbackScreen(send: (_, _, _) async => throw Exception('offline')),
    ));
    await tester.enterText(find.byType(TextField), 'The pay button froze');
    await tester.ensureVisible(find.byType(ElevatedButton));
    await tester.pump();
    await tester.tap(find.byType(ElevatedButton));
    await tester.pumpAndSettle();

    expect(find.textContaining("couldn't send"), findsOneWidget);
    expect(find.text('The pay button froze'), findsOneWidget);
  });
}
