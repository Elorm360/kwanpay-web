import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/features/statements/statement.dart';
import 'package:kwanpay_app/features/statements/statement_screen.dart';

Statement statement(StatementMonth month, {int payments = 1, int strays = 0}) {
  StatementLine line(String description) => StatementLine(
    at: month.start,
    type: 'Payment',
    description: description,
    amount: 10,
    currency: 'USDC',
  );
  return Statement(
    owner: "Enono's Eatery",
    month: month,
    business: true,
    lines: List.generate(payments, (i) => line('Lunch ${month.key} $i')),
    strays: List.generate(strays, (_) => line('Paid after the code expired')),
  );
}

void main() {
  // Two months, so there is one to switch to.
  final now = DateTime.now().toUtc();
  final since = DateTime.utc(now.year, now.month - 1, 15);
  final current = StatementMonth.of(now);
  final previous = StatementMonth.of(since);

  Future<void> open(
    WidgetTester tester,
    Future<Statement> Function(StatementMonth) load,
  ) => tester.pumpWidget(
    MaterialApp(
      home: StatementScreen(since: since, load: load),
    ),
  );

  Future<void> pick(WidgetTester tester, StatementMonth month) async {
    await tester.tap(find.byType(DropdownButtonFormField<StatementMonth>));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text(month.label).last);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('shows the total, each payment and both files', (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester, (m) async => statement(m, payments: 2, strays: 1));
    await tester.pump();
    expect(find.text('USDC 20.00'), findsOneWidget);
    expect(find.text('Lunch ${current.key} 0'), findsOneWidget);
    expect(find.text('Share PDF'), findsOneWidget);
    expect(find.text('Share spreadsheet'), findsOneWidget);
    expect(
      find.text('USDC 10.00, not counted in the total above.'),
      findsOneWidget,
    );
    expect(find.textContaining('test money'), findsOneWidget);
  });

  testWidgets('an empty month offers no files', (tester) async {
    await open(tester, (m) async => statement(m, payments: 0));
    await tester.pump();
    expect(find.text('No payments in ${current.label}'), findsOneWidget);
    expect(find.text('Share PDF'), findsNothing);
  });

  testWidgets('a failed load can be tried again', (tester) async {
    var fail = true;
    await open(tester, (m) async {
      if (fail) throw Exception('offline');
      return statement(m);
    });
    await tester.pump();
    expect(find.text('We could not load this statement.'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Try again'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Share PDF'), findsOneWidget);
  });

  testWidgets('a slow answer for another month is ignored', (tester) async {
    final slow = Completer<Statement>();
    await open(
      tester,
      (m) => m == current ? slow.future : Future.value(statement(m)),
    );
    await pick(tester, previous);
    expect(find.text('Lunch ${previous.key} 0'), findsOneWidget);
    slow.complete(statement(current));
    await tester.pump();
    expect(find.text('Lunch ${previous.key} 0'), findsOneWidget);
    expect(find.text('Lunch ${current.key} 0'), findsNothing);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, (m) async => statement(m, payments: 5));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
