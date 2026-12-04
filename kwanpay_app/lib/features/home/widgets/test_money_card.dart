import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/providers/cedi_rate_provider.dart';
import '../../../core/providers/test_dollars_provider.dart';
import '../../../core/services/stellar/recoverable_wallet_service.dart';
import '../../../core/services/stellar/stellar_assets.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/cedis.dart';
import '../../../core/utils/money_error.dart';

/// Private beta only: the test dollars used to try paying a business.
/// Setting up the wallet brings free test dollars with it; one tap claims
/// them if that didn't happen. The Stellar faucet stays as a fallback.
class TestMoneyCard extends ConsumerStatefulWidget {
  const TestMoneyCard({super.key});

  @override
  ConsumerState<TestMoneyCard> createState() => _TestMoneyCardState();
}

class _TestMoneyCardState extends ConsumerState<TestMoneyCard> {
  final _wallets = RecoverableWalletService();

  RecoverableWallet? _wallet;
  double _balance = 0;
  bool _loading = true;
  bool _busy = false;
  bool _showFaucet = false;
  String? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final wallet = await _wallets.current();
      final balance = wallet != null && wallet.isActive
          ? await _wallets.usdcBalance(wallet)
          : 0.0;
      if (!mounted) return;
      setState(() {
        _wallet = wallet;
        _balance = balance;
      });
    } catch (error) {
      if (mounted) setState(() => _error = moneyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Opens the wallet if needed, then claims the free test dollars (safe to
  /// repeat: KwanPay sends them once per person).
  Future<void> _getTestMoney() async {
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await _wallets.ready();
      final sent = await _wallets.claimTestMoney();
      // Stellar needs a moment before the balance shows.
      await Future<void>.delayed(const Duration(seconds: 2));
      await _load();
      ref.invalidate(testDollarsProvider);
      if (!mounted) return;
      setState(() {
        _notice = sent > 0
            ? 'USD ${sent.toStringAsFixed(2)} in test dollars added.'
            : _balance > 0
                ? null
                : 'You already received your free test dollars. Use the Stellar faucet below for more.';
        if (sent == 0 && _balance == 0) _showFaucet = true;
      });
    } catch (error) {
      if (mounted) setState(() => _error = moneyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _copyAddress() {
    final address = _wallet?.address;
    if (address == null) return;
    Clipboard.setData(ClipboardData(text: address));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Wallet address copied')),
    );
  }

  Future<void> _openFaucet() async {
    final opened = await launchUrl(
      Uri.parse(StellarAssets.circleFaucetUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the page. Try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _wallet != null && _wallet!.isActive;
    final rate = ref.watch(cediRateProvider).valueOrNull;
    final cedis = approxCedis(_balance, rate);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(AppRadius.large),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.science_outlined, color: AppColors.accent, size: 18),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  'Test money',
                  style: AppTextStyles.body.copyWith(color: Colors.white70),
                ),
              ),
              if (ready)
                IconButton(
                  tooltip: 'Refresh balance',
                  onPressed: _loading ? null : _load,
                  icon: _loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.refresh_rounded, color: Colors.white),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (_loading && _wallet == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              ),
            )
          else ...[
            if (ready) ...[
              Text(
                cedis ?? 'USD ${_balance.toStringAsFixed(2)}',
                style: AppTextStyles.headline.copyWith(color: Colors.white),
              ),
              if (cedis != null)
                Text(
                  'USD ${_balance.toStringAsFixed(2)} in test dollars',
                  style: AppTextStyles.caption.copyWith(color: Colors.white70),
                ),
              const SizedBox(height: AppSpacing.md),
            ],
            Text(
              'During the private beta you pay businesses with free test dollars. They have no real value, so nothing is ever charged.',
              style: AppTextStyles.caption.copyWith(color: Colors.white),
            ),
            if (!ready || _balance == 0) ...[
              const SizedBox(height: AppSpacing.md),
              FilledButton.icon(
                onPressed: _busy ? null : _getTestMoney,
                icon: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                      )
                    : const Icon(Icons.card_giftcard_rounded, size: 18),
                label: Text(_busy
                    ? (ready ? 'Sending test dollars…' : 'Setting up your wallet…')
                    : 'Get free test dollars'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: AppColors.primary,
                  minimumSize: const Size.fromHeight(48),
                ),
              ),
            ],
            if (_notice != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(_notice!, style: AppTextStyles.caption.copyWith(color: const Color(0xFFB7F0CF))),
            ],
            if (ready) ...[
              const SizedBox(height: AppSpacing.xs),
              TextButton(
                onPressed: () => setState(() => _showFaucet = !_showFaucet),
                style: TextButton.styleFrom(foregroundColor: Colors.white70, padding: EdgeInsets.zero),
                child: Text(_showFaucet ? 'Hide other ways' : 'Need more? Use the Stellar faucet'),
              ),
            ],
            if (ready && _showFaucet) ...[
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  OutlinedButton.icon(
                    onPressed: _openFaucet,
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('Open the faucet'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white54),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _copyAddress,
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('Copy wallet address'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white54),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'On the faucet, choose the Stellar test network, paste your wallet address, then come back and refresh.',
                style: AppTextStyles.caption.copyWith(color: Colors.white70),
              ),
            ],
          ],
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              _error!,
              style: AppTextStyles.caption.copyWith(color: const Color(0xFFFFB4B4)),
            ),
          ],
        ],
      ),
    );
  }
}
