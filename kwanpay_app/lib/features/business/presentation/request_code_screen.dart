import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/providers/cedi_rate_provider.dart';
import '../../../core/services/stellar/stellar_assets.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/cedis.dart';
import '../../../core/utils/money_error.dart';
import '../../../core/widgets/primary_button.dart';
import '../data/business_models.dart';
import '../data/business_provider.dart';
import '../../../core/widgets/road_sheet.dart';

/// One payment code: shown big for the traveler to scan, checked every few
/// seconds while it's waiting, and marked Paid once KwanPay has verified it.
class RequestCodeScreen extends ConsumerStatefulWidget {
  final BusinessPaymentRequest request;
  final String businessName;
  final bool inCedis;

  const RequestCodeScreen({super.key, required this.request, required this.businessName, this.inCedis = false});

  @override
  ConsumerState<RequestCodeScreen> createState() => _RequestCodeScreenState();
}

class _RequestCodeScreenState extends ConsumerState<RequestCodeScreen> {
  late final _service = ref.read(businessServiceProvider);
  late BusinessPaymentRequest _request = widget.request;
  Timer? _poll;
  bool _checking = false;
  bool _cancelling = false;
  String? _error;
  int _strayPayments = 0;

  @override
  void initState() {
    super.initState();
    _startPolling();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  void _startPolling() {
    _poll?.cancel();
    if (_request.state == RequestState.waiting) {
      _poll = Timer.periodic(const Duration(seconds: 5), (_) => _check());
    } else if (_request.status != 'paid') {
      // Expired here but not settled on the server: a payment made just
      // before expiry may not have been noticed yet, so look once more.
      // For a cancelled or expired code this also finds money sent anyway.
      _check();
    }
  }

  /// Asks KwanPay to look for the payment, then reloads this request.
  Future<void> _check() async {
    if (_checking || !mounted) return;
    _checking = true;
    try {
      final stray = await _service.checkForPayment(_request.reference);
      if (mounted && stray != _strayPayments) setState(() => _strayPayments = stray);
    } catch (_) {
      // Try again on the next tick; the reload below still runs.
    }
    try {
      final fresh = await _service.request(_request.id);
      if (!mounted) return;
      setState(() => _request = fresh);
      if (fresh.state != RequestState.waiting) _poll?.cancel();
    } catch (_) {
      // Keep showing what we have.
    } finally {
      _checking = false;
    }
  }

  Future<void> _cancel() async {
    final confirmed = await confirmSheet(
      context,
      title: 'Cancel this payment code?',
      message: 'The traveler will no longer be able to pay it.',
      yes: 'Cancel code',
      no: 'Keep it',
      danger: true,
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _cancelling = true;
      _error = null;
    });
    try {
      final updated = await _service.cancel(_request.id);
      _poll?.cancel();
      if (mounted) setState(() => _request = updated);
    } catch (error) {
      if (mounted) setState(() => _error = moneyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  void _fullScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _FullScreenCode(request: _request, businessName: widget.businessName, cedis: _cedis),
      ),
    );
  }

  String? get _cedis => widget.inCedis ? roundCedis(_request.amount, ref.read(cediRateProvider).valueOrNull) : null;

  String _time(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final state = _request.state;
    if (widget.inCedis) ref.watch(cediRateProvider);
    final cedis = _cedis;
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(backgroundColor: AppColors.surface, elevation: 0, title: const Text('Payment code')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.xxl),
        children: [
          Text('${widget.businessName} asks for', style: AppTextStyles.caption),
          const SizedBox(height: 2),
          Text(cedis ?? '${_request.amount.toStringAsFixed(2)} USDC', style: AppTextStyles.headline),
          if (cedis != null)
            Text(
              '${_request.amount.toStringAsFixed(2)} USDC',
              style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
            ),
          if (_request.description != null) Text(_request.description!, style: AppTextStyles.body),
          if (_request.bookingReference != null)
            Text(
              'Booking ${_request.bookingReference}',
              style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
            ),
          const SizedBox(height: AppSpacing.lg),
          if (state == RequestState.paid)
            _Paid(request: _request, time: _time, onDone: () => Navigator.pop(context))
          else if (state == RequestState.waiting) ...[
            Center(
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppRadius.large),
                  border: Border.all(color: AppColors.border),
                ),
                child: QrImageView(
                  data: _request.paymentUri,
                  size: 260,
                  semanticsLabel: 'Payment code for USDC ${_request.amount.toStringAsFixed(2)}',
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                SizedBox(width: AppSpacing.sm),
                Text('Waiting for the traveler to pay', style: AppTextStyles.body),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'The traveler scans this with the KwanPay app, or types ${_request.reference} in the app. Valid until ${_time(_request.expiresAt)}.',
              textAlign: TextAlign.center,
              style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(text: 'Show full screen', onPressed: _fullScreen),
            const SizedBox(height: AppSpacing.sm),
            Center(
              child: TextButton(
                onPressed: _cancelling ? null : _cancel,
                child: Text(_cancelling ? 'Cancelling…' : 'Cancel this code'),
              ),
            ),
          ] else
            Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.large),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  Text(
                    'This code is ${state.label.toLowerCase()}.',
                    style: AppTextStyles.title,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Create a new one to ask for payment again.',
                    style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          if (_strayPayments > 0) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _strayPayments == 1
                    ? "A payment arrived after this code was no longer open. The money is in your account but this code is not paid. Contact us and we'll help you return it."
                    : "$_strayPayments payments arrived after this code was no longer open. The money is in your account but this code is not paid. Contact us and we'll help you return it.",
                style: AppTextStyles.body,
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.md),
            Text(_error!, style: AppTextStyles.body.copyWith(color: AppColors.error)),
          ],
        ],
      ),
    );
  }
}

class _Paid extends StatelessWidget {
  final BusinessPaymentRequest request;
  final String Function(DateTime) time;
  final VoidCallback onDone;

  const _Paid({required this.request, required this.time, required this.onDone});

  @override
  Widget build(BuildContext context) {
    final hash = request.paidTxHash;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.large),
      ),
      child: Column(
        children: [
          const CircleAvatar(
            radius: 36,
            backgroundColor: AppColors.success,
            child: Icon(Icons.check_rounded, color: Colors.white, size: 40),
          ),
          const SizedBox(height: AppSpacing.md),
          Text('Payment received', style: AppTextStyles.headline),
          Text(
            'USDC ${request.amount.toStringAsFixed(2)}${request.paidAt != null ? ' at ${time(request.paidAt!)}' : ''}',
            style: AppTextStyles.body,
          ),
          const SizedBox(height: AppSpacing.lg),
          PrimaryButton(text: 'Done', onPressed: onDone),
          if (hash != null)
            TextButton.icon(
              onPressed: () => launchUrl(Uri.parse(stellarExplorerUrl(hash)), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('View payment record'),
            ),
        ],
      ),
    );
  }
}

/// The code alone, as large as the screen allows, for a counter or a
/// traveler across the table.
class _FullScreenCode extends StatelessWidget {
  final BusinessPaymentRequest request;
  final String businessName;
  final String? cedis;

  const _FullScreenCode({required this.request, required this.businessName, this.cedis});

  /// Room for the name, amount, description and caption around the code.
  static const _textSpace = 224.0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(backgroundColor: Colors.white, elevation: 0),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // As big as the space left after the text allows, on any
            // screen shape, never so small it's hard to scan.
            final qrSize = [
              constraints.maxWidth - 48,
              constraints.maxHeight - _textSpace,
              520.0,
            ].reduce((a, b) => a < b ? a : b).clamp(160.0, 520.0);
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(businessName, style: AppTextStyles.title),
                      Text(cedis ?? '${request.amount.toStringAsFixed(2)} USDC', style: AppTextStyles.headline),
                      if (cedis != null) Text('${request.amount.toStringAsFixed(2)} USDC', style: AppTextStyles.body),
                      if (request.description != null) Text(request.description!, style: AppTextStyles.body),
                      const SizedBox(height: AppSpacing.md),
                      QrImageView(data: request.paymentUri, size: qrSize),
                      const SizedBox(height: AppSpacing.md),
                      const Text('Scan with the KwanPay app to pay', style: AppTextStyles.body),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
