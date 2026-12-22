import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../receipts/receipt_details.dart';
import 'statement.dart';

const _indigo = PdfColor.fromInt(0xFF1E2340);
const _amber = PdfColor.fromInt(0xFFD98E3B);
const _ink = PdfColor.fromInt(0xFF24262B);
const _muted = PdfColor.fromInt(0xFF5E6573);
const _line = PdfColor.fromInt(0xFFE5E7EB);

Future<pw.Font> _font(String file) async =>
    pw.Font.ttf(await rootBundle.load('assets/fonts/geist/$file'));

/// An A4 statement in the same look as a receipt, over as many pages as the
/// month needs.
Future<Uint8List> buildStatementPdf(
  Statement statement, {
  DateTime? generatedAt,
}) async {
  final regular = await _font('Geist-Regular.ttf');
  final semibold = await _font('Geist-SemiBold.ttf');
  final bold = await _font('Geist-Bold.ttf');
  final small = pw.TextStyle(fontSize: 8, color: _muted);

  pw.Widget cell(pw.Widget child, {bool right = false}) => pw.Container(
    alignment: right ? pw.Alignment.topRight : pw.Alignment.topLeft,
    padding: const pw.EdgeInsets.fromLTRB(0, 7, 8, 7),
    child: child,
  );

  pw.Widget head(String text, {bool right = false}) => cell(
    pw.Text(
      text,
      style: pw.TextStyle(font: semibold, fontSize: 8.5, color: _muted),
    ),
    right: right,
  );

  pw.Widget table(List<StatementLine> lines) => pw.Table(
    columnWidths: const {
      0: pw.FixedColumnWidth(72),
      1: pw.FlexColumnWidth(),
      2: pw.FixedColumnWidth(96),
    },
    border: const pw.TableBorder(
      horizontalInside: pw.BorderSide(color: _line, width: 0.6),
      bottom: pw.BorderSide(color: _line, width: 0.6),
    ),
    children: [
      // Printed again at the top of every page.
      pw.TableRow(
        repeat: true,
        children: [head('Date'), head('For'), head('Amount', right: true)],
      ),
      for (final line in lines)
        pw.TableRow(
          children: [
            cell(
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    line.date,
                    style: pw.TextStyle(fontSize: 9, color: _ink),
                  ),
                  pw.Text(line.time, style: small),
                ],
              ),
            ),
            cell(
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    line.booking.isEmpty
                        ? line.description
                        : '${line.description} · ${line.booking}',
                    style: pw.TextStyle(
                      font: semibold,
                      fontSize: 9,
                      color: _ink,
                    ),
                  ),
                  if (line.reference.isNotEmpty)
                    pw.Text(line.reference, style: small),
                ],
              ),
            ),
            cell(
              pw.Text(
                '${line.outgoing ? '- ' : ''}'
                '${formatMoney(line.amount, line.currency)}',
                style: pw.TextStyle(font: semibold, fontSize: 9, color: _ink),
              ),
              right: true,
            ),
          ],
        ),
    ],
  );

  final doc = pw.Document(
    title: 'KwanPay statement ${statement.month.label}',
    author: 'KwanPay',
    creator: 'KwanPay',
  );

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
      // The package stops at 20 pages unless told otherwise, which a busy
      // month would pass.
      maxPages: 10000,
      footer: (context) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 12),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Made from KwanPay records on '
              '${formatReceiptDate(generatedAt ?? DateTime.now())}. '
              'Test money, no real value.',
              style: small,
            ),
            pw.Text(
              'Page ${context.pageNumber} of ${context.pagesCount}',
              style: small,
            ),
          ],
        ),
      ),
      build: (context) => [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text(
              'KwanPay',
              style: pw.TextStyle(font: bold, fontSize: 22, color: _indigo),
            ),
            pw.Text(
              'STATEMENT',
              style: pw.TextStyle(
                font: semibold,
                fontSize: 9,
                letterSpacing: 2,
                color: _amber,
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 6),
        pw.Container(height: 2, width: 40, color: _amber),
        pw.SizedBox(height: 24),
        pw.Text(
          statement.month.label,
          style: pw.TextStyle(font: bold, fontSize: 20, color: _ink),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          [
            if (statement.owner.isNotEmpty) statement.owner,
            'Times are Ghana time (GMT)',
          ].join(' · '),
          style: pw.TextStyle(fontSize: 9.5, color: _muted),
        ),
        pw.SizedBox(height: 18),
        pw.Wrap(
          spacing: 36,
          runSpacing: 12,
          children: [
            for (final total in [
              ...statement.totals,
              StatementTotal('Payments', '${statement.lines.length}'),
            ])
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    total.label,
                    style: pw.TextStyle(fontSize: 9, color: _muted),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    total.amount,
                    style: pw.TextStyle(font: bold, fontSize: 15, color: _ink),
                  ),
                ],
              ),
          ],
        ),
        pw.SizedBox(height: 18),
        if (statement.lines.isNotEmpty) table(statement.lines),
        if (statement.strays.isNotEmpty) ...[
          pw.SizedBox(height: 24),
          pw.Text(
            'Paid for codes that were no longer open',
            style: pw.TextStyle(font: bold, fontSize: 11, color: _ink),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            '${statement.strayTotal}, not counted in the total above.',
            style: pw.TextStyle(fontSize: 9, color: _muted),
          ),
          pw.SizedBox(height: 6),
          table(statement.strays),
        ],
      ],
    ),
  );

  return doc.save();
}
