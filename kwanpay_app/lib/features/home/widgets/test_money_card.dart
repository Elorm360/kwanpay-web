import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/services/stellar/recoverable_wallet_service.dart';
import '../../../core/services/stellar/stellar_assets.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/money_error.dart';

/// Private beta only: the test dollars used to try paying a business, and
/// how to get more. Sets the wallet up on first use.
class TestMoneyCard extends StatefulWidget {
  const TestMoneyCard({super.key});

  @override
  State<TestMoneyCard> createState() => _TestMoneyCardState();
}

class _TestMoneyCardState extends State<TestMoneyCard> {
  final _wallets = RecoverableWalletService();

  RecoverableWallet? _wallet;
  double _balance = 0;
  bool _loading = true;
  bool _settingUp = false;
  String? _error;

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

  Future<void> _setUp() async {
    setState(() {
      _settingUp = true;
      _error = null;
    });
    try {
      await _wallets.ready();
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = moneyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _settingUp = false);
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
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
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
          else if (!ready) ...[
            Text(
              'Set up your wallet to try paying a business with test dollars.',
              style: AppTextStyles.body.copyWith(color: Colors.white),
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              onPressed: _settingUp ? null : _setUp,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: AppColors.primary,
              ),
              child: Text(_settingUp ? 'Setting up…' : 'Set up my wallet'),
            ),
          ] else ...[
            Text(
              'USD ${_balance.toStringAsFixed(2)}',
              style: AppTextStyles.headline.copyWith(color: Colors.white),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'During the private beta, you pay businesses with free test dollars that have no real value.',
              style: AppTextStyles.caption.copyWith(color: Colors.white),
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                FilledButton.icon(
                  onPressed: _openFaucet,
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Get free test dollars'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: AppColors.primary,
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
              'On the page that opens, choose the Stellar test network, paste your wallet address, then come back and refresh.',
              style: AppTextStyles.caption.copyWith(color: Colors.white70),
            ),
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
