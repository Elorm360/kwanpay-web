import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/providers/test_dollars_provider.dart';
import '../../core/services/stellar/recoverable_wallet_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/money_error.dart';
import '../../core/widgets/primary_button.dart';

/// Receive USDC from another wallet app. This is the one place the network
/// must be named: money sent on a different one can be lost.
class WalletAddressScreen extends ConsumerStatefulWidget {
  const WalletAddressScreen({super.key});

  @override
  ConsumerState<WalletAddressScreen> createState() => _WalletAddressScreenState();
}

class _WalletAddressScreenState extends ConsumerState<WalletAddressScreen> {
  String? _address;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Opens the wallet if it isn't yet, so money has somewhere to land.
  Future<void> _load() async {
    try {
      final address = (await RecoverableWalletService().ready()).address;
      if (!mounted) return;
      ref.invalidate(testDollarsProvider);
      setState(() {
        _address = address;
        _error = address == null ? "Your wallet isn't ready yet. Try again in a moment." : null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = moneyErrorMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.paper,
    appBar: AppBar(title: const Text('USDC wallet')),
    body: SafeArea(
      child: _address != null
          ? _WalletAddress(address: _address!)
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: _error == null
                    ? const CircularProgressIndicator()
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!, textAlign: TextAlign.center, style: AppTextStyles.body),
                          TextButton(
                            onPressed: () {
                              setState(() => _error = null);
                              _load();
                            },
                            child: const Text('Try again'),
                          ),
                        ],
                      ),
              ),
            ),
    ),
  );
}

class _WalletAddress extends StatelessWidget {
  final String address;
  const _WalletAddress({required this.address});

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadius.medium),
            ),
            child: const Text(
              'Test money only for now. Send test USDC on the Stellar test network. '
              'Real money sent here can be lost.',
              style: AppTextStyles.body,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Center(
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.all(AppSpacing.md),
              child: QrImageView(data: address, size: 200, semanticsLabel: 'Your wallet address as a QR code'),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const Text('Your wallet address', style: AppTextStyles.caption),
          const SizedBox(height: AppSpacing.xs),
          SelectableText(address, style: AppTextStyles.body),
          const SizedBox(height: AppSpacing.lg),
          PrimaryButton(
            text: 'Copy address',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: address));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Address copied')));
            },
          ),
          const SizedBox(height: AppSpacing.md),
          const Text(
            "Money from another wallet app shows in your balance. It isn't listed in Activity yet.",
            style: AppTextStyles.caption,
          ),
        ],
      );
}
