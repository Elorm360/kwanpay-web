import 'package:supabase_flutter/supabase_flutter.dart';

import 'stellar_balance_service.dart';

/// A Stellar wallet held for the user by DFNS. Its keys never sit on the
/// phone, so it survives a lost or reset device. KwanPay creates one per
/// user through the `dfns-wallet` Edge Function, then opens it on Stellar
/// with its reserves sponsored by KwanPay (CAP-33).
class RecoverableWallet {
  final String providerWalletId;
  final String? address;
  final String network;
  final DateTime? activatedAt;

  /// The sponsored transaction that opened the account, when KwanPay
  /// opened it.
  final String? activationTxHash;

  /// KwanPay's sponsor account paying this account's reserves.
  final String? sponsoredBy;

  const RecoverableWallet({
    required this.providerWalletId,
    required this.address,
    required this.network,
    required this.activatedAt,
    this.activationTxHash,
    this.sponsoredBy,
  });

  /// True once the account exists on Stellar with a USDC trustline.
  bool get isActive => activatedAt != null;

  bool get isTestnet => network == 'StellarTestnet';

  factory RecoverableWallet.fromJson(Map<String, dynamic> json) {
    final id = json['provider_wallet_id'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('Wallet is missing its provider id.');
    }
    String? text(String key) {
      final value = json[key];
      return value is String && value.isNotEmpty ? value : null;
    }

    final activated = text('activated_at');
    return RecoverableWallet(
      providerWalletId: id,
      address: text('address'),
      network: text('network') ?? 'StellarTestnet',
      activatedAt: activated == null ? null : DateTime.tryParse(activated),
      activationTxHash: text('activation_tx_hash'),
      sponsoredBy: text('sponsored_by'),
    );
  }
}

class RecoverableWalletService {
  final _supabase = Supabase.instance.client;
  final _balances = StellarBalanceService();

  static const _columns =
      'provider_wallet_id, address, network, activated_at, activation_tx_hash, sponsored_by';

  /// The user's wallet, or null if they have not created one yet.
  Future<RecoverableWallet?> current() async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('No authenticated user.');
    final row = await _supabase
        .from('user_stellar_wallets')
        .select(_columns)
        .eq('user_id', user.id)
        .maybeSingle();
    return row == null ? null : RecoverableWallet.fromJson(row);
  }

  /// Returns the user's wallet, creating it on the first call. Safe to
  /// repeat: the server keeps one wallet per user.
  Future<RecoverableWallet> ensure() =>
      _call('ensure-wallet', 'Could not create your wallet. Try again.');

  /// Opens the wallet on Stellar with a USDC trustline, KwanPay paying the
  /// reserves and fee. Safe to repeat.
  Future<RecoverableWallet> activate() => _call(
    'activate-wallet',
    'Could not open your wallet on Stellar. Try again.',
  );

  /// Has the server check on Horizon that [txHash] merged the user's old
  /// phone account into this wallet, and record the phone key as retired.
  Future<RecoverableWallet> recordPhoneRetirement(String txHash) async {
    final data = await _invoke({
      'action': 'record-phone-retirement',
      'txHash': txHash,
    }, 'Could not record the move.');
    if (data['wallet'] is Map) {
      return RecoverableWallet.fromJson(
        Map<String, dynamic>.from(data['wallet'] as Map),
      );
    }
    throw Exception('Could not record the move.');
  }

  /// Testnet USDC held by the wallet, read from Horizon.
  Future<double> usdcBalance(RecoverableWallet wallet) async {
    final address = wallet.address;
    if (address == null || !wallet.isActive) return 0;
    return _balances.getUsdcAmount(address);
  }

  /// Sends the recorded KwanPay payment [reference] from this wallet and
  /// returns the Stellar transaction hash. The server takes the amount and
  /// destination from the payment record, and returns the earlier hash if
  /// this reference was already paid, so retrying is safe.
  Future<String> payUsdc(String reference) async {
    final data = await _invoke({
      'action': 'pay-usdc',
      'reference': reference.trim().toUpperCase(),
    }, 'Could not send the payment. Try again.');
    final hash = data['txHash'];
    if (hash is String && RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) {
      return hash;
    }
    throw Exception('Could not send the payment. Try again.');
  }

  Future<RecoverableWallet> _call(String action, String fallback) async {
    final data = await _invoke({'action': action}, fallback);
    if (data['wallet'] is Map) {
      return RecoverableWallet.fromJson(
        Map<String, dynamic>.from(data['wallet'] as Map),
      );
    }
    throw Exception(fallback);
  }

  Future<Map<String, dynamic>> _invoke(
    Map<String, dynamic> body,
    String fallback,
  ) async {
    if (_supabase.auth.currentUser == null) {
      throw Exception('No authenticated user.');
    }
    try {
      final response = await _supabase.functions.invoke(
        'dfns-wallet',
        body: body,
      );
      final data = response.data;
      if (data is Map && data['error'] != null) {
        throw Exception(data['error'].toString());
      }
      if (data is Map) return Map<String, dynamic>.from(data);
      throw Exception(fallback);
    } on FunctionException catch (error) {
      final details = error.details;
      if (details is Map && details['error'] != null) {
        throw Exception(details['error'].toString());
      }
      throw Exception(fallback);
    }
  }
}
