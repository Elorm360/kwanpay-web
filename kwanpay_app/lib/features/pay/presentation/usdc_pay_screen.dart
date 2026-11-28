import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/providers/wallet_dashboard_provider.dart';
import '../../../core/services/stellar/recoverable_wallet_service.dart';
import '../../../core/services/stellar/stellar_assets.dart';
import '../../../core/services/stellar/stellar_testnet_wallet_service.dart';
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

/// Pay a tourism business in Testnet USDC from the user's own Stellar
/// account, then have the server confirm it on Horizon.
class UsdcPayScreen extends ConsumerStatefulWidget {
  const UsdcPayScreen({super.key});

  @override
  ConsumerState<UsdcPayScreen> createState() => _UsdcPayScreenState();
}

class _UsdcPayScreenState extends ConsumerState<UsdcPayScreen>
    with WidgetsBindingObserver {
  final _wallet = StellarTestnetWalletService();
  final _transactions = TransactionService();
  final _recoverable = RecoverableWalletService();
  final _bookingController = TextEditingController();
  final _amountController = TextEditingController();

  // Account
  bool _preparing = true;
  String? _accountError;
  String? _publicKey;
  double _usdc = 0;
  bool _refreshingBalance = false;

  // Recoverable (DFNS) wallet: optional, so its errors never block paying.
  RecoverableWallet? _recoverableWallet;
  bool _recoverableLoading = true;
  bool _creatingRecoverable = false;
  String? _recoverableError;
  double _recoverableUsdc = 0;

  /// Which account sends the payment: the recoverable DFNS wallet (signed
  /// by DFNS on the server) or the account whose key is on this phone.
  bool _payFromRecoverable = false;

  bool get _canPayFromRecoverable => _recoverableWallet?.isActive ?? false;
  bool get _usingRecoverable => _payFromRecoverable && _canPayFromRecoverable;
  double get _availableUsdc => _usingRecoverable ? _recoverableUsdc : _usdc;

  // Businesses
  List<Map<String, String>> _businesses = const [];
  String? _businessCode;

  // Payment attempt
  _Step _step = _Step.idle;
  String? _reference;
  String? _pendingHash;

  /// Set before the payment is sent. If sending fails without a clear
  /// answer, the payment may still have landed, so a retry looks it up on
  /// Stellar by its memo before sending anything again.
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
    _loadRecoverable();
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
        _accountError == null &&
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
      _accountError = null;
    });
    try {
      // Creates and funds the Testnet account and opens the USDC trustline
      // the first time; quick after that.
      final key = await _wallet.publicKey();
      final results = await Future.wait([
        _wallet.usdcBalance(),
        _transactions.getTourismStellarAccounts(),
      ]);
      if (!mounted) return;
      setState(() {
        _publicKey = key;
        _usdc = results[0] as double;
        _businesses = results[1] as List<Map<String, String>>;
        _businessCode ??= _businesses.isEmpty
            ? null
            : _businesses.first['code'];
        _preparing = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _preparing = false;
        _accountError = moneyErrorMessage(error);
      });
    }
  }

  Future<void> _loadRecoverable() async {
    try {
      final wallet = await _recoverable.current();
      if (mounted) setState(() => _setRecoverable(wallet));
      await _refreshRecoverableBalance();
    } catch (_) {
      // Shown as "not created yet"; creating it reports any real problem.
    } finally {
      if (mounted) setState(() => _recoverableLoading = false);
    }
  }

  /// Once the recoverable wallet is open on Stellar it becomes the default
  /// way to pay, unless a payment is already under way.
  void _setRecoverable(RecoverableWallet? wallet) {
    final wasActive = _recoverableWallet?.isActive ?? false;
    _recoverableWallet = wallet;
    if (!wasActive && (wallet?.isActive ?? false) && !_locked) {
      _payFromRecoverable = true;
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
      if (mounted) setState(() => _setRecoverable(wallet));
      await _refreshRecoverableBalance();
    } catch (error) {
      if (mounted) setState(() => _recoverableError = moneyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _creatingRecoverable = false);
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
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Recoverable wallet address copied')),
    );
  }

  Future<void> _refreshBalance() async {
    setState(() => _refreshingBalance = true);
    try {
      final balance = await _wallet.usdcBalance();
      if (mounted) setState(() => _usdc = balance);
      await _refreshRecoverableBalance();
    } catch (_) {
      // Keep the last known balance; the pay step re-checks it anyway.
    } finally {
      if (mounted) setState(() => _refreshingBalance = false);
    }
  }

  void _copyAddress() {
    final key = _publicKey;
    if (key == null) return;
    Clipboard.setData(ClipboardData(text: key));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Stellar address copied')));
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
    if (!_locked && amount > _availableUsdc) {
      final where = _usingRecoverable
          ? 'Your recoverable wallet has'
          : 'You have';
      return '$where ${_availableUsdc.toStringAsFixed(2)} Testnet USDC. Get more from the faucet first.';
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

        setState(() => _step = _Step.submitting);
        if (_usingRecoverable) {
          // DFNS signs on the server, which also finds an earlier send for
          // this reference, so a retry never pays twice.
          _submitAttempted = true;
          hash = await _recoverable.payUsdc(reference);
        } else {
          // A retry after an unclear failure: the first send may have landed.
          if (_submitAttempted) {
            hash = await _wallet.findPaymentByReference(reference);
          }
          if (hash == null) {
            _submitAttempted = true;
            hash = await _wallet.payUsdc(
              destination: business['stellar_public_key']!,
              amount: amount,
              reference: reference,
            );
          }
        }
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
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(title: const Text('Pay with USDC')),
      body: SafeArea(
        child: _preparing
            ? const _Preparing()
            : _accountError != null
            ? _AccountError(message: _accountError!, onRetry: _prepare)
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
                  _AccountCard(
                    publicKey: _publicKey!,
                    usdc: _usdc,
                    refreshing: _refreshingBalance,
                    onCopy: _copyAddress,
                    onRefresh: _refreshBalance,
                    onFaucet: _openFaucet,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _RecoverableWalletCard(
                    wallet: _recoverableWallet,
                    loading: _recoverableLoading,
                    creating: _creatingRecoverable,
                    error: _recoverableError,
                    onCreate: _createRecoverable,
                    onActivate: _activateRecoverable,
                    onViewActivation: _openActivationTx,
                    onCopy: _copyRecoverableAddress,
                    usdc: _recoverableUsdc,
                    onFaucet: _openFaucet,
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  Text(
                    'PAY',
                    style: AppTextStyles.caption.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (_canPayFromRecoverable) ...[
                    _PayFromPicker(
                      fromRecoverable: _usingRecoverable,
                      recoverableUsdc: _recoverableUsdc,
                      phoneUsdc: _usdc,
                      enabled: !_busy && !_locked,
                      onChanged: (value) => setState(() {
                        _payFromRecoverable = value;
                        _error = null;
                      }),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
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
                      opacity: _busy ? 0.6 : 1,
                      child: PrimaryButton(text: _buttonLabel, onPressed: _pay),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    _usingRecoverable
                        ? 'DFNS signs the payment from your recoverable wallet and KwanPay pays the network fee. KwanPay then checks it on Stellar before marking it paid.'
                        : 'The payment goes straight from your Stellar account to the business. KwanPay then checks it on Stellar before marking it paid.',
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
              'Setting up your Stellar account',
              style: AppTextStyles.title,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'The first time takes a few seconds: we open a Testnet account and let it hold USDC.',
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
              "We couldn't reach Stellar",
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
                  'Testnet USDC',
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
                    'Your Stellar address  ',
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

/// The DFNS-held wallet that will replace the key stored on this phone.
/// Payments still go from the phone account until it is activated.
class _RecoverableWalletCard extends StatelessWidget {
  final RecoverableWallet? wallet;
  final bool loading;
  final bool creating;
  final String? error;
  final VoidCallback onCreate;
  final VoidCallback onActivate;
  final VoidCallback onViewActivation;
  final VoidCallback onCopy;
  final double usdc;
  final VoidCallback onFaucet;

  const _RecoverableWalletCard({
    required this.wallet,
    required this.loading,
    required this.creating,
    required this.error,
    required this.onCreate,
    required this.onActivate,
    required this.onViewActivation,
    required this.onCopy,
    required this.usdc,
    required this.onFaucet,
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
                  : 'Held by DFNS. Open it on Stellar to receive USDC: KwanPay pays the opening reserves and fee, so you need no XLM. Until then, payments use the account above.',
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
            if (w.isActive) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                '${usdc.toStringAsFixed(2)} Testnet USDC',
                style: AppTextStyles.title,
              ),
              if (usdc <= 0) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Copy this address, open the Circle faucet, choose Stellar Testnet and paste it. Then refresh at the top.',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton.icon(
                  onPressed: onFaucet,
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Open Circle faucet'),
                ),
              ],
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

/// Chooses which account sends the payment.
class _PayFromPicker extends StatelessWidget {
  final bool fromRecoverable;
  final double recoverableUsdc;
  final double phoneUsdc;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  const _PayFromPicker({
    required this.fromRecoverable,
    required this.recoverableUsdc,
    required this.phoneUsdc,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    Widget option(bool recoverable, IconData icon, String label, double usdc) {
      final selected = fromRecoverable == recoverable;
      return Expanded(
        child: InkWell(
          onTap: enabled ? () => onChanged(recoverable) : null,
          borderRadius: BorderRadius.circular(AppRadius.medium),
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.primary.withValues(alpha: 0.06)
                  : AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.medium),
              border: Border.all(
                color: selected ? AppColors.primary : AppColors.border,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 20, color: AppColors.primary),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  label,
                  style: AppTextStyles.body.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${usdc.toStringAsFixed(2)} USDC',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Opacity(
      opacity: enabled ? 1 : 0.6,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pay from',
            style: AppTextStyles.caption.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              option(
                true,
                Icons.shield_outlined,
                'Recoverable wallet',
                recoverableUsdc,
              ),
              const SizedBox(width: AppSpacing.sm),
              option(false, Icons.smartphone_rounded, 'This phone', phoneUsdc),
            ],
          ),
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
