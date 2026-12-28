import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/core/models/transaction_model.dart';
import 'package:kwanpay_app/features/statements/statement.dart';
import 'package:kwanpay_app/features/statements/statement_pdf.dart';

const december = StatementMonth(2026, 12);

TransactionModel tx({
  String type = 'Payment',
  double amount = 12.5,
  String currency = 'USDC',
  String status = 'Completed',
  String description = "Enono's Eatery · BOOK-1",
  String? provider = 'stellar_testnet',
  String? providerReference = 'abc123',
}) => TransactionModel(
  id: 'id',
  type: type,
  amount: amount,
  currency: currency,
  status: status,
  description: description,
  createdAt: DateTime.utc(2026, 12, 22, 16, 18),
  reference: 'KWP-TXN-1',
  provider: provider,
  providerReference: providerReference,
);

Statement person(List<TransactionModel> transactions) => Statement.forPerson(
  owner: 'Ama Mensah',
  month: december,
  transactions: transactions,
);

Map<String, dynamic> paid({Object amount = 12.5, String? description}) => {
  'reference': 'KWP-REQ-A',
  'amount': amount,
  'description': description,
  'booking_reference': 'BOOK-1',
  'paid_at': '2026-12-22T16:18:53.99+00:00',
  'paid_tx_hash': 'abc123',
};

Map<String, dynamic> stray({String reason = 'expired', String? refunded}) => {
  'amount': 4,
  'reason': reason,
  'received_at': '2026-12-23T09:05:00+00:00',
  'refunded_at': refunded,
  'tx_hash': 'def456',
  'payment_requests': {'reference': 'KWP-REQ-B'},
};

Statement business(
  List<Map<String, dynamic>> payments, [
  List<Map<String, dynamic>> unmatched = const [],
]) => Statement.forBusiness(
  owner: "Enono's Eatery",
  month: december,
  paid: payments,
  unmatched: unmatched,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('months', () {
    test('run from their first moment to the next month, in GMT', () {
      expect(december.start, DateTime.utc(2026, 12));
      expect(december.end, DateTime.utc(2027));
      expect(december.label, 'December 2026');
    });

    test('are listed newest first, across a year end', () {
      final months = StatementMonth.since(
        DateTime.utc(2026, 11, 28),
        now: DateTime.utc(2027, 1, 31, 23, 59),
      );
      expect(months.map((m) => m.key), ['2027-01', '2026-12', '2026-11']);
    });

    test('always include this month, even if the clock is behind', () {
      final months = StatementMonth.since(
        DateTime.utc(2027, 2),
        now: DateTime.utc(2026, 12, 22),
      );
      expect(months, [december]);
    });
  });

  group('a business statement', () {
    test('adds in cents, so small amounts never drift', () {
      final s = business(List.generate(1000, (_) => paid(amount: '0.10')));
      expect(s.totals.single.amount, 'USDC 100.00');
    });

    test('keeps money for closed codes out of the total', () {
      final s = business(
        [paid()],
        [stray(), stray(reason: 'cancelled', refunded: '2026-12-24')],
      );
      expect(s.totals.single.amount, 'USDC 12.50');
      expect(s.strayTotal, 'USDC 8.00');
      expect(s.strays.map((l) => l.description), [
        'Paid after the code expired',
        'Paid after the code was cancelled, since returned',
      ]);
    });

    test('refuses an amount it cannot read rather than counting zero', () {
      expect(() => business([paid(amount: 'oops')]), throwsFormatException);
    });
  });

  group("a person's statement", () {
    test('leaves out anything that did not complete', () {
      final s = person([
        tx(),
        tx(status: 'Failed'),
        tx(status: 'Pending'),
        tx(status: 'Cancelled'),
      ]);
      expect(s.lines, hasLength(1));
      expect(s.lines.single.description, "Paid Enono's Eatery");
      expect(s.lines.single.booking, 'BOOK-1');
      expect(s.lines.single.record, 'abc123');
    });

    test('totals money in and out for each currency on its own', () {
      final s = person([
        tx(),
        tx(type: 'Top Up', amount: 100, currency: 'GHS', provider: null),
        tx(type: 'Receive', amount: 20),
      ]);
      expect(s.totals.map((t) => '${t.label} ${t.amount}'), [
        'Money in USDC 20.00',
        'Money out USDC 12.50',
        'Money in GHS 100.00',
        'Money out GHS 0.00',
      ]);
    });
  });

  group('the spreadsheet', () {
    test('has the same rows as the website for a business', () {
      final rows = business([
        paid(description: 'Lunch for two'),
      ], [stray()]).toCsv().trimRight().split('\r\n');
      expect(rows, hasLength(3));
      expect(
        rows[0],
        '"Date","Time (GMT)","Type","Description","Booking reference","Amount",'
        '"Currency","Payment code","Payment record","Money"',
      );
      expect(
        rows[1],
        '"2026-12-22","16:18","Payment","Lunch for two","BOOK-1","12.50","USDC",'
        '"KWP-REQ-A","abc123","Test money"',
      );
      expect(rows[2], contains('"Code no longer open"'));
    });

    test('shows money out as a negative number', () {
      expect(person([tx()]).toCsv(), contains('"Money out"'));
      expect(person([tx()]).toCsv(), contains('"-12.50"'));
    });

    test('never lets a description run as a formula', () {
      final csv = business([paid(description: '=HYPERLINK("http://x")')]).toCsv();
      expect(csv, contains('''"'=HYPERLINK(""http://x"")"'''));
    });
  });

  test('the file name is safe and readable', () {
    expect(business([]).fileName, 'KwanPay-statement-Enonos-Eatery-2026-12');
  });

  test('a busy month makes a PDF past the usual 20-page limit', () async {
    final bytes = await buildStatementPdf(
      business(List.generate(1000, (_) => paid()), [stray()]),
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });
}
