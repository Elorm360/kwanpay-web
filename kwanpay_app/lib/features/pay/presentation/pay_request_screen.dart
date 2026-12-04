import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/providers/cedi_rate_provider.dart';
import '../../../core/providers/test_dollars_provider.dart';
import '../../../core/providers/wallet_dashboard_provider.dart';
import '../../../core/services/stellar/payment_request_service.dart';
import '../../../core/services/stellar/recoverable_wallet_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/cedis.dart';
import '../../../core/utils/display_currency.dart';
import '../../../core/utils/money_error.dart';
import '../../../core/widgets/kwan_text_field.dart';
import '../../../core/widgets/primary_button.dart';
import '../../home/presentation/add_funds_screen.dart';
import 'payment_success_screen.dart';

/// Pay a business's KwanPay payment request: scan its QR code or type the
/// request code, check who is asking and for how much, then pay from the
/// recoverable wallet (set up on first use). The server verifies the
/// payment on Stellar before it counts.
class PayRequestScreen extends ConsumerStatefulWidget {
  /// Open the camera straight away (chosen "Scan a code" from Pay).
  final bool startWithScan;

  /// A code to look up straight away (a demo payment from the demo café).
  final String? initialCode;

  const PayRequestScreen({super.key, this.startWithScan = false, this.initialCode});

  @override
  ConsumerState<PayRequestScreen> createState() => _PayRequestScreenState();
}

class _PayRequestScreenState extends ConsumerState<PayRequestScreen> {
  /// " (about GH₵ 119)" after a dollar amount, or nothing without a rate.
  String _cedisNote(double dollars) {
    final about = aboutCedis(dollars, ref.read(cediRateProvider).valueOrNull);
    return about == null ? '' : ' ($about)';
  }

  final _service = PaymentRequestService();
  final _wallets = RecoverableWalletService();
  final _codeController = TextEditingController();

  PaymentRequest? _request;
  bool _looking = false;
  bool _paying = false;
  String _payingLabel = 'Paying…';
  double? _available;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAvailable();
    final code = widget.initialCode;
    if (code != null && code.isNotEmpty) {
      _codeController.text = code;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _lookUp(code);
      });
    } else if (widget.startWithScan) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scan();
      });
    }
  }

  /// Test dollars in the wallet, shown under the request. Quietly skipped if
  /// the wallet isn't set up yet or the balance can't be read.
  Future<void> _loadAvailable() async {
    try {
      final wallet = await _wallets.current();
      if (wallet == null || !wallet.isActive) return;
      final balance = await _wallets.usdcBalance(wallet);
      if (mounted) setState(() => _available = balance);
    } catch (_) {}
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final scanned = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const _QrScannerScreen()),
    );
    if (scanned != null) await _lookUp(scanned);
  }

  Future<void> _lookUp(String input) async {
    final key = paymentRequestKey(input);
    if (key == null) {
      setState(() {
        _request = null;
        _error =
            "That isn't a KwanPay payment code. Scan the business's code, or type the code shown under it (it starts with KWP-REQ-).";
      });
      return;
    }
    setState(() {
      _looking = true;
      _error = null;
      _request = null;
    });
    try {
      final request = await _service.lookUp(key);
      if (mounted) setState(() => _request = request);
    } catch (error) {
      if (mounted) setState(() => _error = moneyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _looking = false);
    }
  }

  Future<void> _pay() async {
    final request = _request;
    if (request == null || !request.canPay) return;
    setState(() {
      _paying = true;
      _payingLabel = 'Paying…';
      _error = null;
    });
    try {
      // First payment: create and open the wallet, then pay.
      final wallet = await _wallets.current();
      if (wallet == null || !wallet.isActive) {
        if (mounted) setState(() => _payingLabel = 'Setting up your wallet…');
        await _wallets.ready();
        if (mounted) setState(() => _payingLabel = 'Paying…');
      }
      final hash = await _service.pay(request.reference);
      await ref.read(walletDashboardProvider.notifier).refresh();
      // Test dollars are read from Stellar separately; reload them too so
      // Home shows the lower balance straight away.
      ref.invalidate(testDollarsProvider);
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => PaymentSuccessScreen(
            operatorName: request.businessName,
            amount: request.amount,
            currency: displayCurrency(request.assetCode),
            txHash: hash,
            cediNote: displayCurrency(request.assetCode) == 'USD'
                ? aboutCedis(request.amount, ref.read(cediRateProvider).valueOrNull)
                : null,
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _paying = false;
          _error = moneyErrorMessage(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final request = _request;
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(title: const Text('Pay a business')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.xxl,
          ),
          children: [
            PrimaryButton(
              text: 'Scan QR code',
              onPressed: () {
                if (!_looking && !_paying) _scan();
              },
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Or enter the code shown under the QR code',
              style: AppTextStyles.caption.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            KwanTextField(
              label: 'Payment code (KWP-REQ-…)',
              icon: Icons.qr_code_2_rounded,
              controller: _codeController,
            ),
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: _looking || _paying
                    ? null
                    : () => _lookUp(_codeController.text),
                child: Text(_looking ? 'Looking up…' : 'Find payment'),
              ),
            ),
            if (request != null) ...[
              const SizedBox(height: AppSpacing.xl),
              _RequestCard(request: request, cediRate: ref.watch(cediRateProvider).valueOrNull),
              const SizedBox(height: AppSpacing.lg),
              if (request.canPay)
                IgnorePointer(
                  ignoring: _paying,
                  child: Opacity(
                    opacity: _paying ? 0.6 : 1,
                    child: PrimaryButton(
                      text: _paying
                          ? _payingLabel
                          : 'Pay ${displayAmount(request.amount, request.assetCode)}',
                      onPressed: _pay,
                    ),
                  ),
                )
              else
                Text(
                  request.status == 'paid'
                      ? 'This request has already been paid.'
                      : !request.businessActive
                      ? 'This business is not taking payments right now.'
                      : 'This payment request is ${request.status}. Ask the business for a new code.',
                  style: AppTextStyles.body.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                _available == null
                    ? 'Paid in test dollars during the private beta. KwanPay covers the fee and confirms the payment before it shows as paid.'
                    : 'Test dollars available: USD ${_available!.toStringAsFixed(2)}${_cedisNote(_available!)}. KwanPay covers the fee and confirms the payment before it shows as paid.',
                textAlign: TextAlign.center,
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              Align(
                child: TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AddFundsScreen()),
                  ).then((_) => _loadAvailable()),
                  child: const Text('Get test dollars'),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                _error!,
                style: AppTextStyles.body.copyWith(color: AppColors.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  final PaymentRequest request;
  final double? cediRate;

  const _RequestCard({required this.request, this.cediRate});

  @override
  Widget build(BuildContext context) {
    final place = [
      request.businessCity,
      request.businessCountry,
    ].whereType<String>().where((s) => s.isNotEmpty).join(', ');
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(AppRadius.large),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            request.businessName,
            style: AppTextStyles.title.copyWith(color: Colors.white),
          ),
          if (place.isNotEmpty)
            Text(
              place,
              style: AppTextStyles.caption.copyWith(color: Colors.white70),
            ),
          const SizedBox(height: AppSpacing.md),
          Text(
            displayAmount(request.amount, request.assetCode),
            style: AppTextStyles.headline.copyWith(color: Colors.white),
          ),
          if (displayCurrency(request.assetCode) == 'USD' && aboutCedis(request.amount, cediRate) != null)
            Text(
              "That is ${aboutCedis(request.amount, cediRate)} at today's rate",
              style: AppTextStyles.body.copyWith(color: Colors.white70),
            ),
          if (request.description != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              request.description!,
              style: AppTextStyles.body.copyWith(color: Colors.white),
            ),
          ],
          if (request.bookingReference != null)
            Text(
              'Booking ${request.bookingReference}',
              style: AppTextStyles.caption.copyWith(color: Colors.white70),
            ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            request.reference,
            style: AppTextStyles.caption.copyWith(color: Colors.white54),
          ),
        ],
      ),
    );
  }
}

/// Full-screen camera that returns the first QR code it reads.
class _QrScannerScreen extends StatefulWidget {
  const _QrScannerScreen();

  @override
  State<_QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<_QrScannerScreen> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: const Text('Scan QR code')),
      body: Stack(
        children: [
          MobileScanner(
            onDetect: (capture) {
              if (_done) return;
              for (final code in capture.barcodes) {
                final value = code.rawValue;
                if (value != null && value.isNotEmpty) {
                  _done = true;
                  Navigator.pop(context, value);
                  return;
                }
              }
            },
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Text(
                "Point the camera at the business's KwanPay QR code",
                textAlign: TextAlign.center,
                style: AppTextStyles.body.copyWith(color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
