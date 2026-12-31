import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/cedi_rate_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/cedis.dart';
import '../../../core/utils/money_error.dart';
import '../../../core/widgets/primary_button.dart';
import '../data/business_provider.dart';
import 'request_code_screen.dart';

const _validFor = [('15 minutes', 15), ('30 minutes', 30), ('1 hour', 60), ('1 day', 1440)];

/// Ask for a payment: amount and details, then the code to show.
class NewRequestScreen extends ConsumerStatefulWidget {
  final String businessName;

  /// Businesses in Ghana type cedis; everyone else types dollars.
  final bool inCedis;

  const NewRequestScreen({super.key, required this.businessName, this.inCedis = false});

  @override
  ConsumerState<NewRequestScreen> createState() => _NewRequestScreenState();
}

class _NewRequestScreenState extends ConsumerState<NewRequestScreen> {
  late final _service = ref.read(businessServiceProvider);
  final _amount = TextEditingController();
  final _what = TextEditingController();
  final _booking = TextEditingController();
  int _minutes = 30;
  bool _creating = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _what.dispose();
    _booking.dispose();
    super.dispose();
  }

  double? get _rate => widget.inCedis ? ref.read(cediRateProvider).valueOrNull : null;

  /// The dollars this asks for, or null while nothing usable is typed.
  double? get _dollars {
    final typed = double.tryParse(_amount.text.trim());
    if (typed == null || typed <= 0) return null;
    return _rate == null ? typed : cedisToDollars(typed, _rate);
  }

  Future<void> _create() async {
    final amount = double.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Enter an amount greater than zero.');
      return;
    }
    if (amount != double.parse(amount.toStringAsFixed(2))) {
      setState(() => _error = 'Use at most two decimal places.');
      return;
    }
    final dollars = _dollars;
    if (dollars == null || dollars <= 0) {
      setState(() => _error = 'That amount is too small.');
      return;
    }
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      final request = await _service.create(
        amount: dollars,
        description: _what.text,
        bookingReference: _booking.text,
        validForMinutes: _minutes,
      );
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) =>
              RequestCodeScreen(request: request, businessName: widget.businessName, inCedis: widget.inCedis),
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _creating = false;
          _error = moneyErrorMessage(error);
        });
      }
    }
  }

  InputDecoration _field(String label, {String? hint, String? prefix}) => InputDecoration(
    labelText: label,
    hintText: hint,
    prefixText: prefix,
    filled: true,
    fillColor: AppColors.surface,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.medium),
      borderSide: const BorderSide(color: AppColors.border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.medium),
      borderSide: const BorderSide(color: AppColors.border),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final rate = ref.watch(cediRateProvider);
    final waiting = widget.inCedis && rate.isLoading;
    final cedis = widget.inCedis && rate.valueOrNull != null;
    final dollars = _dollars;
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(backgroundColor: AppColors.surface, elevation: 0, title: const Text('Ask for payment')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.xxl),
        children: [
          Text(
            'Type the amount, then show the code. The traveler scans it and you see Paid.',
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.lg),
          TextField(
            controller: _amount,
            enabled: !waiting,
            onChanged: (_) => setState(() {}),
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            style: AppTextStyles.title,
            decoration: _field('Amount', hint: cedis ? '500' : '25.00', prefix: cedis ? 'GH₵  ' : 'USDC  ').copyWith(
              helperText: cedis && dollars != null ? "${dollars.toStringAsFixed(2)} USDC at today's rate" : null,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _what,
            maxLength: 300,
            textCapitalization: TextCapitalization.sentences,
            decoration: _field("What it's for (optional)", hint: 'Airport pickup, 2 people'),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: _booking,
            maxLength: 40,
            textCapitalization: TextCapitalization.characters,
            decoration: _field('Booking reference (optional)'),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text('Code valid for', style: AppTextStyles.caption),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final option in _validFor)
                ChoiceChip(
                  label: Text(option.$1),
                  selected: _minutes == option.$2,
                  onSelected: (_) => setState(() => _minutes = option.$2),
                ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.md),
            Text(_error!, style: AppTextStyles.body.copyWith(color: AppColors.error)),
          ],
          const SizedBox(height: AppSpacing.xl),
          IgnorePointer(
            ignoring: _creating || waiting,
            child: Opacity(
              opacity: _creating ? 0.6 : 1,
              child: PrimaryButton(text: _creating ? 'Creating…' : 'Show payment code', onPressed: _create),
            ),
          ),
        ],
      ),
    );
  }
}
