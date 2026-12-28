import '../../core/models/transaction_model.dart';
import '../../core/utils/display_currency.dart';
import '../receipts/receipt_details.dart';

/// Monthly statements. Months and times are Ghana time, which is GMT all
/// year, whatever the phone's clock is set to, so the app and the website
/// (`lib/statements.ts`) always give the same statement for a month.

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String _two(int n) => n.toString().padLeft(2, '0');

/// A calendar month in Ghana time.
class StatementMonth {
  final int year;
  final int month;

  const StatementMonth(this.year, this.month);

  factory StatementMonth.of(DateTime when) {
    final utc = when.toUtc();
    return StatementMonth(utc.year, utc.month);
  }

  /// First moment of the month, and of the next: start <= t < end.
  DateTime get start => DateTime.utc(year, month);
  DateTime get end => DateTime.utc(year, month + 1);

  /// "December 2026"
  String get label => '${_monthNames[month - 1]} $year';

  /// "2026-12"
  String get key => '$year-${_two(month)}';

  /// Every month from [since] to [now], newest first.
  static List<StatementMonth> since(DateTime since, {DateTime? now}) {
    final first = StatementMonth.of(since).start;
    final months = <StatementMonth>[];
    var month = StatementMonth.of(now ?? DateTime.now());
    do {
      months.add(month);
      month = StatementMonth.of(DateTime.utc(month.year, month.month - 1));
    } while (!month.start.isBefore(first));
    return months;
  }

  @override
  bool operator ==(Object other) =>
      other is StatementMonth && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);
}

/// One payment on a statement.
class StatementLine {
  final DateTime at;
  final String type;
  final String description;
  final String booking;

  /// Always positive; [outgoing] says which way the money went.
  final double amount;
  final bool outgoing;
  final String currency;
  final String reference;
  final String record;

  const StatementLine({
    required this.at,
    required this.type,
    required this.description,
    this.booking = '',
    required this.amount,
    this.outgoing = false,
    required this.currency,
    this.reference = '',
    this.record = '',
  });

  /// "22 Dec 2026"
  String get date {
    final utc = at.toUtc();
    final month = _monthNames[utc.month - 1].substring(0, 3);
    return '${utc.day} $month ${utc.year}';
  }

  /// "16:18"
  String get time {
    final utc = at.toUtc();
    return '${_two(utc.hour)}:${_two(utc.minute)}';
  }
}

/// A figure at the top of a statement.
class StatementTotal {
  final String label;
  final String amount;

  const StatementTotal(this.label, this.amount);
}

class Statement {
  /// Whose statement it is: the business, or the account holder.
  final String owner;
  final StatementMonth month;
  final bool business;

  /// What the totals are made of, oldest first.
  final List<StatementLine> lines;

  /// Money that reached a business for a code that was no longer open.
  /// Kept apart, and never counted in the totals.
  final List<StatementLine> strays;

  const Statement({
    required this.owner,
    required this.month,
    required this.business,
    required this.lines,
    this.strays = const [],
  });

  /// From `payment_requests` and `unmatched_payments` rows.
  factory Statement.forBusiness({
    required String owner,
    required StatementMonth month,
    required List<Map<String, dynamic>> paid,
    required List<Map<String, dynamic>> unmatched,
  }) {
    return Statement(
      owner: owner,
      month: month,
      business: true,
      lines: [
        for (final row in paid)
          StatementLine(
            at: DateTime.parse(row['paid_at'] as String),
            type: 'Payment',
            description: _text(row['description']) ?? 'Payment',
            booking: _text(row['booking_reference']) ?? '',
            amount: _amount(row['amount']),
            currency: 'USDC',
            reference: _text(row['reference']) ?? '',
            record: _text(row['paid_tx_hash']) ?? '',
          ),
      ],
      strays: [
        for (final row in unmatched)
          StatementLine(
            at: DateTime.parse(row['received_at'] as String),
            type: 'Code no longer open',
            description:
                'Paid after the code '
                '${row['reason'] == 'cancelled' ? 'was cancelled' : 'expired'}'
                '${row['refunded_at'] == null ? '' : ', since returned'}',
            amount: _amount(row['amount']),
            currency: 'USDC',
            reference: _text((row['payment_requests'] as Map?)?['reference']) ?? '',
            record: _text(row['tx_hash']) ?? '',
          ),
      ],
    );
  }

  /// From a person's own transactions. Only completed ones count: nothing
  /// else moved money.
  factory Statement.forPerson({
    required String owner,
    required StatementMonth month,
    required List<TransactionModel> transactions,
  }) {
    return Statement(
      owner: owner,
      month: month,
      business: false,
      lines: [
        for (final tx in transactions.where((tx) => tx.isCompleted))
          _personLine(tx),
      ],
    );
  }

  bool get isEmpty => lines.isEmpty && strays.isEmpty;

  /// Added in cents, so many small payments never drift. Each currency
  /// has its own totals.
  List<StatementTotal> get totals {
    if (business) {
      return [StatementTotal('Total received', formatMoney(_sum(lines), 'USDC'))];
    }
    return [
      for (final currency in {for (final line in lines) line.currency})
        for (final outgoing in const [false, true])
          StatementTotal(
            outgoing ? 'Money out' : 'Money in',
            formatMoney(
              _sum(
                lines.where(
                  (l) => l.currency == currency && l.outgoing == outgoing,
                ),
              ),
              currency,
            ),
          ),
    ];
  }

  String get strayTotal => formatMoney(_sum(strays), 'USDC');

  /// "KwanPay-statement-Enonos-Eatery-2026-12", with no extension.
  String get fileName {
    final name = owner
        .replaceAll(RegExp("['’]"), '')
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return ['KwanPay-statement', if (name.isNotEmpty) name, month.key].join('-');
  }

  /// One row per payment, the same columns as the website's spreadsheet.
  /// Money out is negative, so a column can simply be added up.
  String toCsv() {
    final rows = [
      const [
        'Date',
        'Time (GMT)',
        'Type',
        'Description',
        'Booking reference',
        'Amount',
        'Currency',
        'Payment code',
        'Payment record',
        'Money',
      ].map(csvCell),
      for (final line in [...lines, ...strays])
        [
          csvCell(line.at.toUtc().toIso8601String().substring(0, 10)),
          csvCell(line.time),
          csvCell(line.type),
          csvCell(line.description),
          csvCell(line.booking),
          // Our own number, not typed text: no formula guard, so that the
          // minus sign stays a minus sign.
          '"${line.outgoing ? '-' : ''}${line.amount.toStringAsFixed(2)}"',
          csvCell(line.currency),
          csvCell(line.reference),
          csvCell(line.record),
          csvCell('Test money'),
        ],
    ];
    return '${rows.map((cells) => cells.join(',')).join('\r\n')}\r\n';
  }
}

/// One quoted CSV cell. Text a spreadsheet would run as a formula gets a
/// leading apostrophe, as in the website's `lib/csv.ts`.
String csvCell(String value) {
  final safe = value.startsWith(RegExp(r'[=+\-@\t\r]')) ? "'$value" : value;
  return '"${safe.replaceAll('"', '""')}"';
}

StatementLine _personLine(TransactionModel tx) {
  final receipt = ReceiptDetails.from(tx);
  String line(String label) =>
      receipt.lines.where((l) => l.label == label).firstOrNull?.value ?? '';
  return StatementLine(
    at: tx.createdAt,
    type: tx.isOutgoing ? 'Money out' : 'Money in',
    description: receipt.title,
    booking: line('Booking reference'),
    amount: tx.amount.abs(),
    outgoing: tx.isOutgoing,
    currency: displayCurrency(tx.currency),
    reference: tx.reference ?? '',
    record: line('Payment record'),
  );
}

double _sum(Iterable<StatementLine> lines) =>
    lines.fold<int>(0, (cents, l) => cents + (l.amount * 100).round()) / 100;

String? _text(Object? value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

/// A statement must not quietly count an unreadable amount as zero.
double _amount(Object? value) =>
    value is num ? value.toDouble() : double.parse('$value');
