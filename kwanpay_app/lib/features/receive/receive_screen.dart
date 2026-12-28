import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/providers/test_dollars_provider.dart';
import '../../core/providers/wallet_dashboard_provider.dart';
import '../../core/services/people_service.dart';
import '../../core/services/stellar/recoverable_wallet_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/destination.dart';
import '../../core/utils/money_error.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/road.dart';
import '../home/presentation/add_funds_screen.dart';
import '../people/choose_tag_screen.dart';
import '../people/requests_screen.dart';
import 'ask_screen.dart';
import 'wallet_address_screen.dart';

/// Your own card first, ready to be scanned; every other way in below it.
class ReceiveScreen extends ConsumerStatefulWidget {
  const ReceiveScreen({super.key});

  @override
  ConsumerState<ReceiveScreen> createState() => _ReceiveScreenState();
}

class _ReceiveScreenState extends ConsumerState<ReceiveScreen> {
  double? _amount;
  bool _settingUp = false;

  void _open(Widget screen) => Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _setAmount() async {
    final controller = TextEditingController(text: _amount?.toStringAsFixed(2) ?? '');
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Amount in USDC'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(hintText: '2.50'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, ''), child: const Text('No amount')),
          TextButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('Set')),
        ],
      ),
    );
    if (text == null || !mounted) return;
    final amount = parseAmount(text);
    if (text.trim().isNotEmpty && amount == null) return _say('Enter an amount, like 2.50.');
    setState(() => _amount = amount);
  }

  /// Opens the wallet if it isn't yet, so money has somewhere to land.
  Future<RecoverableWallet?> _wallet() async {
    if (_settingUp) return null;
    setState(() => _settingUp = true);
    try {
      final wallet = await RecoverableWalletService().ready();
      ref.invalidate(testDollarsProvider);
      return wallet;
    } catch (error) {
      if (mounted) _say(moneyErrorMessage(error));
      return null;
    } finally {
      if (mounted) setState(() => _settingUp = false);
    }
  }

  Future<void> _showAddress() async {
    final address = (await _wallet())?.address;
    if (address != null && mounted) _open(WalletAddressScreen(address: address));
  }

  @override
  Widget build(BuildContext context) {
    final tag = ref.watch(myTagProvider);
    final balance = ref.watch(testDollarsProvider);
    final needsWallet = balance.hasValue && balance.value == null;
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(title: const Text('Bring money in')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            _Card(
              tag: tag,
              name: ref.watch(walletDashboardProvider).profile?.fullName ?? '',
              amount: _amount,
              onRetry: () => ref.invalidate(myTagProvider),
              onChoose: () => _open(const ChooseTagScreen()),
              onAmount: _setAmount,
            ),
            if (needsWallet) ...[
              const SizedBox(height: AppSpacing.md),
              const Text("Your wallet isn't set up yet, so you can't receive money.", style: AppTextStyles.body),
              const SizedBox(height: AppSpacing.sm),
              PrimaryButton(text: _settingUp ? 'Setting up…' : 'Set up my wallet', onPressed: _wallet),
            ],
            const SizedBox(height: AppSpacing.lg),
            RoadStop(
              title: 'Ask someone',
              subtitle: 'Send a request to their tag',
              onTap: () => tag.valueOrNull == null
                  ? _say('Choose your KwanPay tag first.')
                  : _open(const AskScreen()),
            ),
            RoadStop(title: 'My requests', subtitle: "Who you've asked, and who asked you", onTap: () => _open(const RequestsScreen())),
            RoadStop(title: 'USDC wallet', subtitle: 'From another wallet app', onTap: _showAddress),
            RoadStop(title: 'Free test money', subtitle: 'To try KwanPay out', onTap: () => _open(const AddFundsScreen())),
            const RoadStop(title: 'Mobile Money', subtitle: 'MTN, Telecel or AirtelTigo', trailing: SoonBadge()),
            const RoadStop(title: 'Bank transfer', subtitle: 'From a bank account', trailing: SoonBadge(), last: true),
          ],
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final AsyncValue<String?> tag;
  final String name;
  final double? amount;
  final VoidCallback onRetry;
  final VoidCallback onChoose;
  final VoidCallback onAmount;

  const _Card({
    required this.tag,
    required this.name,
    required this.amount,
    required this.onRetry,
    required this.onChoose,
    required this.onAmount,
  });

  @override
  Widget build(BuildContext context) {
    final mine = tag.valueOrNull;
    final link = mine == null ? null : personLink(mine, amount: amount);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(AppRadius.extraLarge),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        mine == null ? 'Your KwanPay card' : '@$mine',
                        style: AppTextStyles.title.copyWith(color: Colors.white),
                      ),
                      if (name.isNotEmpty) Text(name, style: AppTextStyles.caption.copyWith(color: Colors.white70)),
                    ],
                  ),
                ),
                if (link != null)
                  IconButton(
                    tooltip: 'Share',
                    onPressed: () => SharePlus.instance.share(ShareParams(text: 'Pay me on KwanPay: $link')),
                    icon: const Icon(Icons.ios_share_rounded, color: Colors.white),
                  ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: Column(
              children: [
                if (link != null) ...[
                  QrImageView(data: link, size: 210, semanticsLabel: 'Your payment code'),
                  TextButton(
                    onPressed: onAmount,
                    child: Text(amount == null ? 'Add an amount' : 'Asking for ${usdc(amount!)}'),
                  ),
                ] else if (tag.hasError) ...[
                  const Text("Couldn't load your tag.", style: AppTextStyles.body),
                  TextButton(onPressed: onRetry, child: const Text('Try again')),
                ] else if (tag.isLoading)
                  const Padding(padding: EdgeInsets.all(80), child: CircularProgressIndicator())
                else ...[
                  const SizedBox(height: AppSpacing.md),
                  const Text(
                    'Choose a tag, like @lily28, and your payment code appears here.',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.body,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  PrimaryButton(text: 'Choose my tag', onPressed: onChoose),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
