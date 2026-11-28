import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/providers/wallet_dashboard_provider.dart';
import '../../../core/services/stellar/payment_request_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/money_error.dart';
import '../../../core/widgets/kwan_text_field.dart';
import '../../../core/widgets/primary_button.dart';
import 'payment_success_screen.dart';

/// Pay a business's KwanPay payment request: scan its QR code or type the
/// request code, check who is asking and for how much, then pay in USDC
/// from the recoverable wallet. The server verifies it on Stellar.
class PayRequestScreen extends ConsumerStatefulWidget {
  const PayRequestScreen({super.key});

  @override
  ConsumerState<PayRequestScreen> createState() => _PayRequestScreenState();
}

class _PayRequestScreenState extends ConsumerState<PayRequestScreen> {
  final _service = PaymentRequestService();
  final _codeController = TextEditingController();

  PaymentRequest? _request;
  bool _looking = false;
  bool _paying = false;
  String? _error;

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
            "That isn't a KwanPay payment code. Scan the business's QR code or enter a code that starts with KWP-REQ-.";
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
      _error = null;
    });
    try {
      final hash = await _service.pay(request.reference);
      await ref.read(walletDashboardProvider.notifier).refresh();
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => PaymentSuccessScreen(
            operatorName: request.businessName,
            amount: request.amount,
            currency: request.assetCode,
            txHash: hash,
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
              label: 'Request code (KWP-REQ-…)',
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
                child: Text(_looking ? 'Looking up…' : 'Find request'),
              ),
            ),
            if (request != null) ...[
              const SizedBox(height: AppSpacing.xl),
              _RequestCard(request: request),
              const SizedBox(height: AppSpacing.lg),
              if (request.canPay)
                IgnorePointer(
                  ignoring: _paying,
                  child: Opacity(
                    opacity: _paying ? 0.6 : 1,
                    child: PrimaryButton(
                      text: _paying
                          ? 'Paying and confirming on Stellar…'
                          : 'Pay ${request.amount.toStringAsFixed(2)} ${request.assetCode}',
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
                      : 'This request is ${request.status}. Ask the business for a new QR code.',
                  style: AppTextStyles.body.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Paid in Testnet USDC from your recoverable wallet. DFNS signs, KwanPay pays the network fee and checks the payment on Stellar.',
                textAlign: TextAlign.center,
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textSecondary,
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

  const _RequestCard({required this.request});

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
            '${request.amount.toStringAsFixed(2)} ${request.assetCode}',
            style: AppTextStyles.headline.copyWith(color: Colors.white),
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
