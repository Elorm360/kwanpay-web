import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/cedi_rate_provider.dart';
import '../../../core/providers/test_dollars_provider.dart';
import '../../../core/services/people_service.dart';
import '../../../core/services/stellar/payment_request_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/cedis.dart';
import '../../../core/utils/destination.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/road.dart';
import '../../pay/presentation/pay_request_screen.dart';
import '../../pay/presentation/qr_scanner_screen.dart';
import '../../people/big_field.dart';
import '../../people/person_lookup.dart';
import 'confirm_send_screen.dart';

/// "Where to?" One field for any destination, then the amount.
class SendScreen extends ConsumerStatefulWidget {
  final String? tag;
  final double? amount;

  const SendScreen({super.key, this.tag, this.amount});

  @override
  ConsumerState<SendScreen> createState() => _SendScreenState();
}

class _SendScreenState extends ConsumerState<SendScreen> {
  late final _to = TextEditingController(text: widget.tag == null ? '' : '@${widget.tag}');
  late final _amount = TextEditingController(text: widget.amount?.toStringAsFixed(2) ?? '');
  final _note = TextEditingController();
  late final _lookup = PersonLookup(ref.read(peopleServiceProvider));
  String? _toError;
  String? _amountError;

  @override
  void initState() {
    super.initState();
    if (widget.tag != null) _lookup.type(_to.text);
  }

  @override
  void dispose() {
    _lookup.dispose();
    _to.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final scanned = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const QrScannerScreen(hint: 'Point the camera at a KwanPay QR code')),
    );
    if (scanned == null || !mounted) return;
    final to = Destination.parse(scanned);
    if (to is TagDestination) {
      _to.text = '@${to.tag}';
      if (to.amount != null) _amount.text = to.amount!.toStringAsFixed(2);
      setState(() => _toError = _amountError = null);
      _lookup.type(_to.text);
    } else if (paymentRequestKey(scanned) != null) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => PayRequestScreen(initialCode: scanned)));
    } else {
      setState(() => _toError = "That isn't a KwanPay code.");
    }
  }

  void _continue() {
    final person = _lookup.person;
    final amount = parseAmount(_amount.text);
    final available = ref.read(testDollarsProvider).valueOrNull;
    setState(() {
      _toError = person == null || _lookup.problem != null
          ? _lookup.problem ??
                (_lookup.searching ? 'One moment, finding that tag.' : _lookup.help ?? 'Enter a tag, like @lily28.')
          : null;
      _amountError = amount == null
          ? 'Enter an amount, like 2.50.'
          : available != null && amount > available
          ? 'You have ${usdc(available)}.'
          : null;
    });
    if (_toError != null || _amountError != null) return;
    final note = _note.text.trim();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ConfirmSendScreen(person: person!, amount: amount!, note: note.isEmpty ? null : note),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final available = ref.watch(testDollarsProvider).valueOrNull;
    final amount = parseAmount(_amount.text);
    final cedis = amount == null ? null : aboutCedis(amount, ref.watch(cediRateProvider).valueOrNull);
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(title: const Text('Where to?')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            ListenableBuilder(
              listenable: _lookup,
              builder: (_, _) => BigField(
                label: 'Tag, phone number or wallet address',
                hint: '@lily28',
                controller: _to,
                keyboardType: TextInputType.visiblePassword,
                help: _lookup.help,
                error: _toError ?? _lookup.problem,
                onChanged: (text) {
                  if (_toError != null) setState(() => _toError = null);
                  _lookup.type(text);
                },
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            BigField(
              label: 'Amount',
              hint: '0.00',
              suffix: 'USDC',
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              help: cedis ?? (available == null ? null : 'You have ${usdc(available)}'),
              error: _amountError,
              onChanged: (_) => setState(() => _amountError = null),
            ),
            const SizedBox(height: AppSpacing.lg),
            BigField(label: "What's it for? (optional)", controller: _note, small: true, maxLength: 140),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(text: 'Continue', onPressed: _continue),
            const SizedBox(height: AppSpacing.xl),
            Text('Other ways', style: AppTextStyles.caption.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: AppSpacing.xs),
            RoadStop(title: 'Scan a code', subtitle: 'A person or a business', onTap: _scan),
            const RoadStop(title: 'Mobile Money', subtitle: 'They get cedis on their phone', trailing: SoonBadge()),
            const RoadStop(
              title: 'Bank account',
              subtitle: 'It arrives in their bank',
              trailing: SoonBadge(),
              last: true,
            ),
          ],
        ),
      ),
    );
  }
}
