import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/providers/wallet_dashboard_provider.dart';
import '../../../core/services/stellar/phone_account_service.dart';
import '../../../core/services/stellar/recoverable_wallet_service.dart';
import '../../../core/services/stellar/stellar_assets.dart';
import '../../../core/services/transaction_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/money_error.dart';
import '../../../core/widgets/kwan_text_field.dart';
import '../../../core/widgets/primary_button.dart';
import 'payment_success_screen.dart';

/// Where a USDC payment is in its life. Each step is safe to retry: the
/// KwanPay record and the Stellar memo share one reference, and once a hash
/// exists only the verification is repeated, never the payment.
enum _Step { idle, recording, submitting, verifying }

/// Pay a tourism business in Testnet USDC from the user's recoverable
/// wallet (held by DFNS, opened on Stellar by KwanPay), then have the server
/// confirm the payment on Horizon. No key is kept on the phone.
class UsdcPayScreen extends ConsumerStatefulWidget {
  const UsdcPayScreen({super.key});

  @override
  ConsumerState<UsdcPayScreen> createState() => _UsdcPayScreenState();
}

class _UsdcPayScreenState extends ConsumerState<UsdcPayScreen>
    with WidgetsBindingObserver {
  final _transactions = TransactionService();
  final _recoverable = RecoverableWalletService();
  final _phone = PhoneAccountService();
  final _bookingController = TextEditingController();
  final _amountController = TextEditingController();

  // Screen
  bool _preparing = true;
  String? _loadError;
  bool _refreshingBalance = false;

  // Recoverable (DFNS) wallet: the account payments come from.
  RecoverableWallet? _recoverableWallet;
  bool _creatingRecoverable = false;
  String? _recoverableError;
  double _recoverableUsdc = 0;

  bool get _canPay => _recoverableWallet?.isActive ?? false;

  // Old account whose key is still on this phone, if any.
  PhoneAccount? _phoneAccount;
  bool _movingPhone = false;
  String? _phoneError;

  // Businesses
  List<Map<String, String>> _businesses = const [];
  String? _businessCode;

  // Payment attempt
  _Step _step = _Step.idle;
  String? _reference;
  String? _pendingHash;

  /// Set before the payment is sent. The server looks up an earlier send
  /// for the same reference, so a retry never pays twice.
  bool _submitAttempted = false;
  String? _error;

  bool get _busy => _step != _Step.idle;

  /// Once something may have reached Stellar, the inputs stay as they were.
  bool get _locked => _pendingHash != null || _submitAttempted;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _prepare();
    for (final c in [_bookingController, _amountController]) {
      c.addListener(_inputsChanged);
    }
  }

  // Coming back from the Circle faucet: show the new balance without
  // making the user tap refresh.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        !_preparing &&
        _loadError == null &&
        !_busy &&
        !_refreshingBalance) {
      _refreshBalance();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _bookingController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  /// A new amount or booking needs a new reference, unless a payment was
  /// already submitted: then the inputs are locked until it is verified.
  void _inputsChanged() {
    if (!_locked && _reference != null) _reference = null;
  }

  Future<void> _prepare() async {
    setState(() {
      _preparing = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait([
        _transactions.getTourismStellarAccounts(),
        _recoverable.current(),
      ]);
      if (!mounted) return;
      setState(() {
        _businesses = results[0] as List<Map<String, String>>;
        _businessCode ??= _businesses.isEmpty
            ? null
            : _businesses.first['code'];
        _recoverableWallet = results[1] as RecoverableWallet?;
        _preparing = false;
      });
      await _refreshRecoverableBalance();
      await _findPhoneAccount();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _preparing = false;
        _loadError = moneyErrorMessage(error);
      });
    }
  }

  Future<void> _findPhoneAccount() async {
    try {
      final account = await _phone.find();
      if (mounted) setState(() => _phoneAccount = account);
    } catch (_) {
      // Horizon unreachable: try again on the next refresh.
    }
  }

  Future<void> _refreshRecoverableBalance() async {
    final wallet = _recoverableWallet;
    if (wallet == null || !wallet.isActive) return;
    try {
      final balance = await _recoverable.usdcBalance(wallet);
      if (mounted) setState(() => _recoverableUsdc = balance);
    } catch (_) {
      // Keep the last known balance; the server re-checks it before paying.
    }
  }

  Future<void> _createRecoverable() => _recoverableStep(_recoverable.ensure);

  Future<void> _activateRecoverable() =>
      _recoverableStep(_recoverable.activate);

  Future<void> _recoverableStep(
    Future<RecoverableWallet> Function() step,
  ) async {
    setState(() {
      _creatingRecoverable = true;
      _recoverableError = null;
    });
    try {
      final wallet = await step();
      if (mounted) setState(() => _recoverableWallet = wallet);
      await _refreshRecoverableBalance();
    } catch (error) {
      if (mounted) setState(() => _recoverableError = moneyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _creatingRecoverable = false);
    }
  }

  /// Closes the old phone account into the recoverable wallet, then has the
  /// server check the merge on Horizon and record that the key is retired.
  Future<void> _movePhoneAccount() async {
    final destination = _recoverableWallet?.address;
    if (destination == null || !_canPay) return;
    setState(() {
      _movingPhone = true;
      _phoneError = null;
    });
    try {
      final hash = await _phone.closeInto(destination);
      if (mounted) setState(() => _phoneAccount = null);
      String note = 'Moved to your recoverable wallet. The phone key is gone.';
      try {
        final wallet = await _recoverable.recordPhoneRetirement(hash);
        if (mounted) setState(() => _recoverableWallet = wallet);
      } catch (_) {
        note =
            'Moved to your recoverable wallet. KwanPay will record it on '
            'your next visit.';
      }
      await _refreshRecoverableBalance();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(note)));
    } catch (error) {
      if (mounted) setState(() => _phoneError = moneyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _movingPhone = false);
    }
  }

  Future<void> _openActivationTx() async {
    final hash = _recoverableWallet?.activationTxHash;
    if (hash == null) return;
    await launchUrl(
      Uri.parse(stellarExplorerUrl(hash)),
      mode: LaunchMode.externalApplication,
    );
  }

  void _copyRecoverableAddress() {
    final address = _recoverableWallet?.address;
    if (address == null) return;
    Clipboard.setData(ClipboardData(text: address));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Stellar address copied')));
  }

  Future<void> _refreshBalance() async {
    setState(() => _refreshingBalance = true);
    try {
      await _refreshRecoverableBalance();
      await _findPhoneAccount();
    } finally {
      if (mounted) setState(() => _refreshingBalance = false);
    }
  }

  Future<void> _openFaucet() async {
    final opened = await launchUrl(
      Uri.parse(StellarAssets.circleFaucetUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the faucet.')),
      );
    }
  }

  Map<String, String>? get _business {
    for (final b in _businesses) {
      if (b['code'] == _businessCode) return b;
    }
    return null;
  }

  String? _problem() {
    if (!_canPay) return 'Open your recoverable wallet on Stellar first.';
    if (_business == null) return 'Choose a business to pay.';
    final booking = _bookingController.text.replaceAll(
      RegExp(r'[^A-Za-z0-9]'),
      '',
    );
    if (booking.length < 6 || booking.length > 24) {
      return 'Enter the booking reference (6 to 24 letters or numbers).';
    }
    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0) {
      return 'Enter an amount greater than zero.';
    }
    if (amount != double.parse(amount.toStringAsFixed(2))) {
      return 'Use at most two decimal places.';
    }
    if (!_locked && amount > _recoverableUsdc) {
      return 'Your wallet has ${_recoverableUsdc.toStringAsFixed(2)} Testnet USDC. Get more from the faucet first.';
    }
    return null;
  }

  Future<void> _pay() async {
    final problem = _problem();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final business = _business!;
    final amount = double.parse(_amountController.text.trim());
    _reference ??= _transactions.generateTransactionReference();
    final reference = _reference!;

    setState(() => _error = null);
    try {
      var hash = _pendingHash;
      if (hash == null) {
        setState(() => _step = _Step.recording);
        await _transactions.initiateStellarUsdcPayment(
          operatorCode: business['code']!,
          bookingReference: _bookingController.text,
          amount: amount,
          reference: reference,
        );

        // DFNS signs on the server, which also finds an earlier send for
        // this reference, so a retry never pays twice.
        setState(() => _step = _Step.submitting);
        _submitAttempted = true;
        hash = await _recoverable.payUsdc(reference);
        _pendingHash = hash;
      }

      setState(() => _step = _Step.verifying);
      final transaction = await _transactions.verifyStellarUsdcPayment(
        reference: reference,
        txHash: hash,
      );

      await ref.read(walletDashboardProvider.notifier).refresh();
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => PaymentSuccessScreen(
            operatorName: business['name']!,
            amount: amount,
            currency: 'USDC',
            txHash: hash,
            transaction: transaction,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _step = _Step.idle;
        _error = _pendingHash == null
            ? moneyErrorMessage(error)
            : 'Your payment was sent but is not confirmed yet. '
                  'Tap Check again in a moment. (${moneyErrorMessage(error)})';
      });
    }
  }

  String get _buttonLabel => switch (_step) {
    _Step.recording => 'Recording payment…',
    _Step.submitting => 'Sending on Stellar…',
    _Step.verifying => 'Confirming on Horizon…',
    _Step.idle =>
      _pendingHash != null
          ? 'Check again'
          : _submitAttempted
          ? 'Try again'
          : 'Pay with USDC',
  };

  @override
  Widget build(BuildContext context) {
    final wallet = _recoverableWallet;
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(title: const Text('Pay with USDC')),
      body: SafeArea(
        child: _preparing
            ? const _Preparing()
            : _loadError != null
            ? _AccountError(message: _loadError!, onRetry: _prepare)
            : ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.xxl,
                ),
                children: [
                  const _TestNetworkNote(),
                  const SizedBox(height: AppSpacing.md),
                  if (_canPay && wallet?.address != null) ...[
                    _AccountCard(
                      publicKey: wallet!.address!,
                      usdc: _recoverableUsdc,
                      refreshing: _refreshingBalance,
                      onCopy: _copyRecoverableAddress,
                      onRefresh: _refreshBalance,
                      onFaucet: _openFaucet,
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  _RecoverableWalletCard(
                    wallet: wallet,
                    loading: false,
                    creating: _creatingRecoverable,
                    error: _recoverableError,
                    onCreate: _createRecoverable,
                    onActivate: _activateRecoverable,
                    onViewActivation: _openActivationTx,
                    onCopy: _copyRecoverableAddress,
                  ),
                  if (_phoneAccount != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    _PhoneAccountCard(
                      account: _phoneAccount!,
                      canMove: _canPay,
                      moving: _movingPhone,
                      error: _phoneError,
                      onMove: _movePhoneAccount,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.xl),
                  Text(
                    'PAY',
                    style: AppTextStyles.caption.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _BusinessPicker(
                    businesses: _businesses,
                    selected: _businessCode,
                    enabled: !_busy && !_locked,
                    onChanged: (code) => setState(() {
                      _businessCode = code;
                      _inputsChanged();
                    }),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  IgnorePointer(
                    ignoring: _busy || _locked,
                    child: Column(
                      children: [
                        KwanTextField(
                          label: 'Booking reference',
                          icon: Icons.confirmation_number_outlined,
                          controller: _bookingController,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        KwanTextField(
                          label: 'Amount (USDC)',
                          icon: Icons.attach_money,
                          controller: _amountController,
                        ),
                      ],
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      _error!,
                      style: AppTextStyles.body.copyWith(
                        color: AppColors.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  IgnorePointer(
                    ignoring: _busy,
                    child: Opacity(
                      opacity: _busy || !_canPay ? 0.6 : 1,
                      child: PrimaryButton(text: _buttonLabel, onPressed: _pay),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'DFNS signs the payment from your recoverable wallet and KwanPay pays the network fee. KwanPay then checks it on Stellar before marking it paid.',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _Preparing extends StatelessWidget {
  const _Preparing();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: AppSpacing.pagePadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Loading your wallet',
              style: AppTextStyles.title,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Checking your recoverable wallet and the businesses that accept USDC.',
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _AccountError({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: AppSpacing.pagePadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "We couldn't load your wallet",
              style: AppTextStyles.title,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(text: 'Try again', onPressed: onRetry),
          ],
        ),
      ),
    );
  }
}

class _TestNetworkNote extends StatelessWidget {
  const _TestNetworkNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.medium),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.science_outlined, color: AppColors.accent, size: 20),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Stellar test network. This is test USDC with no real value, and your GHS balance is not used.',
              style: AppTextStyles.caption.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  final String publicKey;
  final double usdc;
  final bool refreshing;
  final VoidCallback onCopy;
  final VoidCallback onRefresh;
  final VoidCallback onFaucet;

  const _AccountCard({
    required this.publicKey,
    required this.usdc,
    required this.refreshing,
    required this.onCopy,
    required this.onRefresh,
    required this.onFaucet,
  });

  @override
  Widget build(BuildContext context) {
    final short =
        '${publicKey.substring(0, 6)}…${publicKey.substring(publicKey.length - 6)}';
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
              Expanded(
                child: Text(
                  'Recoverable wallet · Testnet USDC',
                  style: AppTextStyles.body.copyWith(color: Colors.white70),
                ),
              ),
              IconButton(
                tooltip: 'Refresh balance',
                onPressed: refreshing ? null : onRefresh,
                icon: refreshing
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
          Text(
            usdc.toStringAsFixed(2),
            style: AppTextStyles.headline.copyWith(color: Colors.white),
          ),
          const SizedBox(height: AppSpacing.md),
          InkWell(
            onTap: onCopy,
            borderRadius: BorderRadius.circular(AppRadius.small),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Row(
                children: [
                  Text(
                    'Stellar address  ',
                    style: AppTextStyles.caption.copyWith(
                      color: Colors.white70,
                    ),
                  ),
                  Flexible(
                    child: Text(
                      short,
                      style: AppTextStyles.caption.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  const Icon(
                    Icons.copy_rounded,
                    size: 16,
                    color: Colors.white70,
                  ),
                ],
              ),
            ),
          ),
          if (usdc <= 0) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              'No test USDC yet. Copy your address, open the Circle faucet, choose Stellar Testnet, and paste it. Then refresh.',
              style: AppTextStyles.caption.copyWith(color: Colors.white),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: onFaucet,
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('Open Circle faucet'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white54),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The user's DFNS-held wallet: create it, open it on Stellar, and see how
/// it is held. Its balance is on the card above once it is open.
class _RecoverableWalletCard extends StatelessWidget {
  final RecoverableWallet? wallet;
  final bool loading;
  final bool creating;
  final String? error;
  final VoidCallback onCreate;
  final VoidCallback onActivate;
  final VoidCallback onViewActivation;
  final VoidCallback onCopy;

  const _RecoverableWalletCard({
    required this.wallet,
    required this.loading,
    required this.creating,
    required this.error,
    required this.onCreate,
    required this.onActivate,
    required this.onViewActivation,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final w = wallet;
    final address = w?.address;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.large),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.shield_outlined,
                color: AppColors.primary,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text('Recoverable wallet', style: AppTextStyles.title),
              ),
            ],
          ),
          if (w != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              w.isActive ? 'Active' : 'Not on Stellar yet',
              style: AppTextStyles.caption.copyWith(
                color: w.isActive ? AppColors.success : AppColors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xs),
          if (loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: LinearProgressIndicator(),
            )
          else if (w == null) ...[
            Text(
              'A Stellar wallet whose keys are held by DFNS, not on this phone, so you keep it if you lose or reset your device.',
              style: AppTextStyles.body.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton.icon(
              onPressed: creating ? null : onCreate,
              icon: creating
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_rounded, size: 18),
              label: Text(creating ? 'Creating…' : 'Create recoverable wallet'),
            ),
          ] else ...[
            if (address != null)
              InkWell(
                onTap: onCopy,
                borderRadius: BorderRadius.circular(AppRadius.small),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${address.substring(0, 6)}…${address.substring(address.length - 6)}',
                          style: AppTextStyles.body.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      const Icon(
                        Icons.copy_rounded,
                        size: 16,
                        color: AppColors.textSecondary,
                      ),
                    ],
                  ),
                ),
              )
            else
              Text(
                'DFNS is still preparing the address. Check back shortly.',
                style: AppTextStyles.body.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              w.isActive
                  ? 'Held by DFNS on ${w.isTestnet ? 'Stellar Testnet' : 'Stellar'}, ready for USDC.${w.sponsoredBy != null ? ' KwanPay paid its opening reserves, so you needed no XLM.' : ''}'
                  : 'Held by DFNS. Open it on Stellar to receive and pay USDC: KwanPay pays the opening reserves and fee, so you need no XLM.',
              style: AppTextStyles.caption.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            if (!w.isActive && address != null) ...[
              const SizedBox(height: AppSpacing.md),
              OutlinedButton.icon(
                onPressed: creating ? null : onActivate,
                icon: creating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.rocket_launch_outlined, size: 18),
                label: Text(
                  creating ? 'Opening on Stellar…' : 'Open on Stellar',
                ),
              ),
            ],
            if (w.activationTxHash != null) ...[
              const SizedBox(height: AppSpacing.sm),
              TextButton.icon(
                onPressed: onViewActivation,
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: const Text('View opening transaction'),
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
              ),
            ],
          ],
          if (error != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              error!,
              style: AppTextStyles.caption.copyWith(color: AppColors.error),
            ),
          ],
        ],
      ),
    );
  }
}

/// The old account whose key is still on this phone, with the one action
/// left for it: move everything into the recoverable wallet and close it.
class _PhoneAccountCard extends StatelessWidget {
  final PhoneAccount account;
  final bool canMove;
  final bool moving;
  final String? error;
  final VoidCallback onMove;

  const _PhoneAccountCard({
    required this.account,
    required this.canMove,
    required this.moving,
    required this.error,
    required this.onMove,
  });

  @override
  Widget build(BuildContext context) {
    final a = account.address;
    final short = '${a.substring(0, 6)}…${a.substring(a.length - 6)}';
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.large),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.smartphone_rounded,
                color: AppColors.accent,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text('Old phone account', style: AppTextStyles.title),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '$short · ${account.usdc.toStringAsFixed(2)} USDC',
            style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            canMove
                ? 'Its key is stored on this phone, so it is lost if the phone is. Move everything into your recoverable wallet: one Stellar transaction sends the USDC and XLM over, closes this account and deletes the key.'
                : 'Its key is stored on this phone, so it is lost if the phone is. Open your recoverable wallet first, then move everything into it.',
            style: AppTextStyles.caption.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          if (canMove) ...[
            const SizedBox(height: AppSpacing.md),
            OutlinedButton.icon(
              onPressed: moving ? null : onMove,
              icon: moving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.move_down_rounded, size: 18),
              label: Text(moving ? 'Moving…' : 'Move to recoverable wallet'),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              error!,
              style: AppTextStyles.caption.copyWith(color: AppColors.error),
            ),
          ],
        ],
      ),
    );
  }
}

class _BusinessPicker extends StatelessWidget {
  final List<Map<String, String>> businesses;
  final String? selected;
  final bool enabled;
  final ValueChanged<String?> onChanged;

  const _BusinessPicker({
    required this.businesses,
    required this.selected,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    if (businesses.isEmpty) {
      return Text(
        'No businesses accept USDC yet.',
        style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
      );
    }
    return DropdownButtonFormField<String>(
      initialValue: selected,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Business',
        prefixIcon: const Icon(Icons.storefront_outlined),
        filled: true,
        fillColor: AppColors.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.large),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.large),
          borderSide: const BorderSide(color: AppColors.border),
        ),
      ),
      items: [
        for (final b in businesses)
          DropdownMenuItem(value: b['code'], child: Text(b['name']!)),
      ],
      onChanged: enabled ? onChanged : null,
    );
  }
}
