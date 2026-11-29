import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/app_currency.dart';
import '../../../core/models/fx_quote.dart';
import '../../../core/providers/wallet_dashboard_provider.dart';
import '../../../core/services/transaction_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/money_error.dart';
import '../../../core/widgets/nothing_yet_note.dart';
import '../../../core/widgets/primary_button.dart';

/// The currencies people convert between: cedis, dollars and naira.
const _convertible = [AppCurrencies.ghs, AppCurrencies.usd, AppCurrencies.ngn];

/// Convert money between wallet currencies: pick the currencies and amount,
/// see the exact amount you'll get, then confirm.
class ConvertScreen extends ConsumerStatefulWidget {
  const ConvertScreen({super.key});

  @override
  ConsumerState<ConvertScreen> createState() => _ConvertScreenState();
}

class _ConvertScreenState extends ConsumerState<ConvertScreen> {
  final _transactions = TransactionService();
  final _amountController = TextEditingController();

  String _from = AppCurrencies.ghs.code;
  String _to = AppCurrencies.usd.code;
  FxQuote? _quote;
  bool _quoting = false;
  bool _converting = false;
  String? _error;
  Timer? _debounce;

  /// One reference per attempt, so a retry can't convert twice.
  String? _reference;

  @override
  void dispose() {
    _debounce?.cancel();
    _amountController.dispose();
    super.dispose();
  }

  double get _amount => double.tryParse(_amountController.text.trim()) ?? 0;

  void _changed() {
    _reference = null;
    _debounce?.cancel();
    setState(() {
      _quote = null;
      _error = null;
    });
    if (_amount <= 0) return;
    _debounce = Timer(const Duration(milliseconds: 400), _loadQuote);
  }

  Future<void> _loadQuote() async {
    final amount = _amount;
    if (amount <= 0) return;
    setState(() => _quoting = true);
    try {
      final quote = await _transactions.getFxQuote(
        fromCurrency: _from,
        toCurrency: _to,
        amount: amount,
      );
      // Ignore a quote for an amount or pair that has since changed.
      if (!mounted || amount != _amount || quote.fromCurrency != _from || quote.toCurrency != _to) {
        return;
      }
      setState(() => _quote = quote);
    } catch (error) {
      if (mounted) setState(() => _error = moneyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _quoting = false);
    }
  }

  void _pickFrom(String code) {
    if (code == _from) return;
    setState(() {
      if (code == _to) _to = _from;
      _from = code;
    });
    _changed();
  }

  void _pickTo(String code) {
    if (code == _to) return;
    setState(() {
      if (code == _from) _from = _to;
      _to = code;
    });
    _changed();
  }

  void _swap() {
    setState(() {
      final from = _from;
      _from = _to;
      _to = from;
    });
    _changed();
  }

  String? _problem(double available) {
    final amount = _amount;
    if (amount <= 0) return 'Enter an amount to convert.';
    if (amount != double.parse(amount.toStringAsFixed(2))) {
      return 'Use at most two decimal places.';
    }
    if (amount > available) {
      return 'You have $_from ${available.toStringAsFixed(2)} available.';
    }
    if (_quote == null) return 'Getting the rate. Try again in a moment.';
    return null;
  }

  Future<void> _convert(double available) async {
    final problem = _problem(available);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final quote = _quote!;
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.large)),
      ),
      builder: (context) => _ConfirmSheet(quote: quote),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _converting = true;
      _error = null;
    });
    _reference ??= _transactions.generateTransactionReference();
    try {
      await _transactions.convertWalletFunds(
        fromCurrency: quote.fromCurrency,
        toCurrency: quote.toCurrency,
        amount: quote.fromAmount,
        reference: _reference!,
      );
      await ref.read(walletDashboardProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Converted ${quote.fromCurrency} ${quote.fromAmount.toStringAsFixed(2)} to ${quote.toCurrency} ${quote.toAmount.toStringAsFixed(2)}',
          ),
        ),
      );
      _amountController.clear();
      _reference = null;
      setState(() => _quote = null);
    } catch (error) {
      if (mounted) setState(() => _error = moneyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _converting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = ref.watch(walletDashboardProvider);
    final available = dashboard.balanceFor(_from);
    final quote = _quote;

    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        title: const Text('Convert'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        children: [
          Text('Convert your money', style: AppTextStyles.headline),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Move money between cedis, dollars and naira. You see exactly what you get before you confirm.',
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
          if (!dashboard.loading && _convertible.every((c) => dashboard.balanceFor(c.code) <= 0)) ...[
            const SizedBox(height: AppSpacing.md),
            const NothingYetNote(
              text: "You'll be able to convert once you have cedis, dollars or naira in your wallet. You can still check what you'd get.",
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.large),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('From', style: AppTextStyles.caption),
                const SizedBox(height: AppSpacing.sm),
                _CurrencyChips(selected: _from, onSelected: _pickFrom),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  onChanged: (_) => _changed(),
                  style: AppTextStyles.title,
                  decoration: InputDecoration(
                    prefixText: '$_from  ',
                    hintText: '0.00',
                    filled: true,
                    fillColor: AppColors.paper,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.medium),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: available > 0
                      ? () {
                          _amountController.text = available.toStringAsFixed(2);
                          _changed();
                        }
                      : null,
                  child: Text(
                    available > 0
                        ? 'Use all · $_from ${available.toStringAsFixed(2)}'
                        : 'No $_from balance yet',
                  ),
                ),
                Center(
                  child: IconButton.filledTonal(
                    tooltip: 'Swap currencies',
                    onPressed: _swap,
                    icon: const Icon(Icons.swap_vert_rounded),
                  ),
                ),
                Text('To', style: AppTextStyles.caption),
                const SizedBox(height: AppSpacing.sm),
                _CurrencyChips(selected: _to, onSelected: _pickTo),
                const SizedBox(height: AppSpacing.lg),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(AppRadius.medium),
                  ),
                  child: _quoting
                      ? Row(
                          children: [
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Text('Getting the rate…', style: AppTextStyles.body),
                          ],
                        )
                      : quote == null
                      ? Text(
                          'Enter an amount to see what you get.',
                          style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('You get', style: AppTextStyles.caption),
                            Text(
                              '${quote.toCurrency} ${quote.toAmount.toStringAsFixed(2)}',
                              style: AppTextStyles.headline,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              '1 ${quote.fromCurrency} = ${quote.rate.toStringAsFixed(quote.rate >= 1 ? 2 : 4)} ${quote.toCurrency}${quote.isTest ? ' · test rate' : ''}',
                              style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.md),
            Text(_error!, style: AppTextStyles.body.copyWith(color: AppColors.error)),
          ],
          const SizedBox(height: AppSpacing.lg),
          IgnorePointer(
            ignoring: _converting,
            child: Opacity(
              opacity: _converting ? 0.6 : 1,
              child: PrimaryButton(
                text: _converting ? 'Converting…' : 'Convert',
                onPressed: () => _convert(available),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          _RatesToday(dashboard: dashboard),
        ],
      ),
    );
  }
}

class _CurrencyChips extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onSelected;

  const _CurrencyChips({required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final currency in _convertible)
          ChoiceChip(
            label: Text(currency.code),
            tooltip: currency.name,
            selected: currency.code == selected,
            onSelected: (_) => onSelected(currency.code),
          ),
      ],
    );
  }
}

class _ConfirmSheet extends StatelessWidget {
  final FxQuote quote;

  const _ConfirmSheet({required this.quote});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Confirm conversion', style: AppTextStyles.title),
            const SizedBox(height: AppSpacing.lg),
            _Line(label: 'You convert', value: '${quote.fromCurrency} ${quote.fromAmount.toStringAsFixed(2)}'),
            _Line(label: 'You get', value: '${quote.toCurrency} ${quote.toAmount.toStringAsFixed(2)}'),
            _Line(
              label: 'Rate',
              value: '1 ${quote.fromCurrency} = ${quote.rate.toStringAsFixed(quote.rate >= 1 ? 2 : 4)} ${quote.toCurrency}',
            ),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(text: 'Convert now', onPressed: () => Navigator.pop(context, true)),
            const SizedBox(height: AppSpacing.sm),
            Center(
              child: TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  final String label;
  final String value;

  const _Line({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: AppTextStyles.body.copyWith(color: AppColors.textSecondary)),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// Today's indicative rates from cedis, as before.
class _RatesToday extends StatelessWidget {
  final WalletDashboardState dashboard;

  const _RatesToday({required this.dashboard});

  @override
  Widget build(BuildContext context) {
    final rows = AppCurrencies.display.where((c) => c.code != AppCurrencies.home.code).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text("Today's rates", style: AppTextStyles.title),
            Text('Indicative', style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary)),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final currency in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Row(
              children: [
                Expanded(child: Text(currency.name, style: AppTextStyles.body)),
                Text(
                  (dashboard.displayRates[currency.code] ?? 0) > 0
                      ? '1 GHS = ${dashboard.displayRates[currency.code]!.toStringAsFixed(dashboard.displayRates[currency.code]! >= 1 ? 2 : 4)} ${currency.code}'
                      : 'Rate unavailable',
                  style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'The rate you get is the one shown above the Convert button, confirmed before anything moves.',
          style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
        ),
      ],
    );
  }
}
