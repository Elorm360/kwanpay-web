import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/primary_button.dart';
import '../receipts/receipt_details.dart';
import 'statement.dart';
import 'statement_pdf.dart';

/// Pick a month, see its totals and every payment, and share it as a PDF or
/// a spreadsheet. Used for a person's own activity and for a business.
class StatementScreen extends StatefulWidget {
  /// The first month offered is the one this falls in.
  final DateTime since;
  final Future<Statement> Function(StatementMonth month) load;

  const StatementScreen({super.key, required this.since, required this.load});

  @override
  State<StatementScreen> createState() => _StatementScreenState();
}

class _StatementScreenState extends State<StatementScreen> {
  late final _months = StatementMonth.since(widget.since);
  late var _month = _months.first;
  Statement? _statement;
  bool _failed = false;
  bool _sharing = false;

  /// Counts loads, so a slow answer for an earlier month is ignored.
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    _load(_month);
  }

  Future<void> _load(StatementMonth month) async {
    final attempt = ++_attempt;
    setState(() {
      _month = month;
      _statement = null;
      _failed = false;
    });
    try {
      final statement = await widget.load(month);
      if (!mounted || attempt != _attempt) return;
      setState(() => _statement = statement);
    } catch (_) {
      if (!mounted || attempt != _attempt) return;
      setState(() => _failed = true);
    }
  }

  Future<void> _share(Future<void> Function(Statement statement) send) async {
    final statement = _statement;
    if (statement == null || _sharing) return;
    setState(() => _sharing = true);
    try {
      await send(statement);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('We could not create the file. Try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _sendPdf(Statement statement) async {
    await Printing.sharePdf(
      bytes: await buildStatementPdf(statement),
      filename: '${statement.fileName}.pdf',
    );
  }

  Future<void> _sendSpreadsheet(Statement statement) async {
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            // The mark at the start makes Excel read accents correctly.
            Uint8List.fromList(utf8.encode('\uFEFF${statement.toCsv()}')),
            mimeType: 'text/csv',
          ),
        ],
        fileNameOverrides: ['${statement.fileName}.csv'],
        // iPads need to know where the share sheet points.
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final statement = _statement;
    final top = <Widget>[
      DropdownButtonFormField<StatementMonth>(
        initialValue: _month,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Month'),
        items: [
          for (final month in _months)
            DropdownMenuItem(value: month, child: Text(month.label)),
        ],
        onChanged: (month) {
          if (month != null && month != _month) _load(month);
        },
      ),
      const SizedBox(height: AppSpacing.md),
      if (_failed)
        _Note(
          icon: Icons.cloud_off_rounded,
          title: 'We could not load this statement.',
          body: 'Check your connection and try again.',
          action: TextButton(
            onPressed: () => _load(_month),
            child: const Text('Try again'),
          ),
        )
      else if (statement == null)
        const Padding(
          padding: EdgeInsets.only(top: 80),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (statement.isEmpty)
        _Note(
          icon: Icons.receipt_long_outlined,
          title: 'No payments in ${_month.label}',
          body: 'Pick another month above.',
        )
      else ...[
        _Summary(statement: statement),
        const SizedBox(height: AppSpacing.md),
        IgnorePointer(
          ignoring: _sharing,
          child: Opacity(
            opacity: _sharing ? 0.6 : 1,
            child: Column(
              children: [
                PrimaryButton(
                  text: _sharing ? 'Preparing…' : 'Share PDF',
                  onPressed: () => _share(_sendPdf),
                ),
                const SizedBox(height: AppSpacing.sm),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _share(_sendSpreadsheet),
                    icon: const Icon(Icons.table_chart_outlined, size: 20),
                    label: const Text('Share spreadsheet'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
      ],
    ];

    final lines = statement?.lines ?? const <StatementLine>[];
    final strays = statement?.strays ?? const <StatementLine>[];
    // Built as it scrolls: a busy month can hold thousands of payments.
    final rows = <Widget Function()>[
      for (final widget in top) () => widget,
      for (final line in lines) () => _LineRow(line: line),
      if (strays.isNotEmpty)
        () => Padding(
          padding: const EdgeInsets.only(
            top: AppSpacing.xl,
            bottom: AppSpacing.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Paid for codes that were no longer open',
                style: AppTextStyles.title,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '${statement!.strayTotal}, not counted in the total above.',
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      for (final line in strays) () => _LineRow(line: line),
    ];

    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(title: const Text('Statements')),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.xxl,
          ),
          itemCount: rows.length,
          itemBuilder: (context, i) => rows[i](),
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  final Statement statement;

  const _Summary({required this.statement});

  @override
  Widget build(BuildContext context) {
    final muted = AppTextStyles.caption.copyWith(
      color: AppColors.textSecondary,
    );
    final count = statement.lines.length;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.large),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (statement.owner.isNotEmpty)
            Text(
              statement.owner,
              style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700),
            ),
          Text(
            '$count ${count == 1 ? 'payment' : 'payments'} · '
            'Times are Ghana time (GMT)',
            style: muted,
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.xl,
            runSpacing: AppSpacing.md,
            children: [
              for (final total in statement.totals)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(total.label, style: muted),
                    Text(total.amount, style: AppTextStyles.title),
                  ],
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text('Test mode: this is test money with no real value.', style: muted),
        ],
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  final StatementLine line;

  const _LineRow({required this.line});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line.description,
                  style: AppTextStyles.body.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  [
                    line.date,
                    line.time,
                    if (line.booking.isNotEmpty) line.booking,
                  ].join(' · '),
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Text(
            '${line.outgoing ? '- ' : ''}'
            '${formatMoney(line.amount, line.currency)}',
            semanticsLabel:
                '${line.outgoing ? 'minus ' : ''}'
                '${formatMoney(line.amount, line.currency)}',
            style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  const _Note({
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 60),
      child: Column(
        children: [
          Icon(icon, size: 42, color: AppColors.textSecondary),
          const SizedBox(height: AppSpacing.md),
          Text(title, style: AppTextStyles.title, textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.xs),
          Text(
            body,
            textAlign: TextAlign.center,
            style: AppTextStyles.caption.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          if (action != null) ...[
            const SizedBox(height: AppSpacing.md),
            action!,
          ],
        ],
      ),
    );
  }
}
