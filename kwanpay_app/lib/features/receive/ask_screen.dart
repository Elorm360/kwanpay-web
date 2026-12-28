import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/cedi_rate_provider.dart';
import '../../core/services/people_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/cedis.dart';
import '../../core/utils/destination.dart';
import '../../core/utils/money_error.dart';
import '../../core/widgets/primary_button.dart';
import '../people/big_field.dart';
import '../people/done_screen.dart';
import '../people/person_lookup.dart';

/// Ask another KwanPay user for money. They can pay or decline.
class AskScreen extends ConsumerStatefulWidget {
  const AskScreen({super.key});

  @override
  ConsumerState<AskScreen> createState() => _AskScreenState();
}

class _AskScreenState extends ConsumerState<AskScreen> {
  final _from = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late final _lookup = PersonLookup(ref.read(peopleServiceProvider));
  String? _fromError;
  String? _amountError;
  bool _busy = false;

  @override
  void dispose() {
    _lookup.dispose();
    _from.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
    if (_busy) return;
    final person = _lookup.person;
    final amount = parseAmount(_amount.text);
    setState(() {
      _fromError = person == null
          ? _lookup.problem ?? (_lookup.searching ? 'One moment, finding that tag.' : 'Enter a tag, like @lily28.')
          : null;
      _amountError = amount == null ? 'Enter an amount, like 2.50.' : null;
    });
    if (_fromError != null || _amountError != null) return;
    setState(() => _busy = true);
    try {
      final note = _note.text.trim();
      await ref.read(peopleServiceProvider).ask(tag: person!.tag, amount: amount!, note: note.isEmpty ? null : note);
      ref.invalidate(moneyRequestsProvider);
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => DoneScreen(
            title: 'Request sent',
            message: '${person.name} can pay your ${usdc(amount)} or decline. We\'ll tell you when they answer.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _fromError = moneyErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final amount = parseAmount(_amount.text);
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(title: const Text('Ask someone')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            ListenableBuilder(
              listenable: _lookup,
              builder: (_, _) {
                final person = _lookup.person;
                return BigField(
                  label: 'Their KwanPay tag',
                  hint: '@lily28',
                  controller: _from,
                  keyboardType: TextInputType.visiblePassword,
                  help: person?.name ?? (_lookup.searching ? 'Looking…' : null),
                  // Someone without a wallet yet can still be asked.
                  error: _fromError ?? (person == null ? _lookup.problem : null),
                  onChanged: (text) {
                    if (_fromError != null) setState(() => _fromError = null);
                    _lookup.type(text);
                  },
                );
              },
            ),
            const SizedBox(height: AppSpacing.lg),
            BigField(
              label: 'Amount',
              hint: '0.00',
              suffix: 'USDC',
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              help: amount == null ? null : aboutCedis(amount, ref.watch(cediRateProvider).valueOrNull),
              error: _amountError,
              onChanged: (_) => setState(() => _amountError = null),
            ),
            const SizedBox(height: AppSpacing.lg),
            BigField(label: "What's it for? (optional)", controller: _note, small: true, maxLength: 140),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(text: _busy ? 'Sending request…' : 'Send request', onPressed: _ask),
          ],
        ),
      ),
    );
  }
}
