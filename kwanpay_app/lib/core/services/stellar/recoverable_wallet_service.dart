import 'package:supabase_flutter/supabase_flutter.dart';

/// A Stellar wallet held for the user by DFNS. Its keys never sit on the
/// phone, so it survives a lost or reset device. KwanPay creates one per
/// user through the `dfns-wallet` Edge Function.
class RecoverableWallet {
  final String providerWalletId;
  final String? address;
  final String network;
  final DateTime? activatedAt;

  const RecoverableWallet({
    required this.providerWalletId,
    required this.address,
    required this.network,
    required this.activatedAt,
  });

  /// True once the account exists on Stellar (funded or sponsored).
  bool get isActive => activatedAt != null;

  bool get isTestnet => network == 'StellarTestnet';

  factory RecoverableWallet.fromJson(Map<String, dynamic> json) {
    final id = json['provider_wallet_id'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('Wallet is missing its provider id.');
    }
    final address = json['address'];
    final activated = json['activated_at'];
    return RecoverableWallet(
      providerWalletId: id,
      address: address is String && address.isNotEmpty ? address : null,
      network: (json['network'] as String?) ?? 'StellarTestnet',
      activatedAt: activated is String ? DateTime.tryParse(activated) : null,
    );
  }
}

class RecoverableWalletService {
  final _supabase = Supabase.instance.client;

  /// The user's wallet, or null if they have not created one yet.
  Future<RecoverableWallet?> current() async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('No authenticated user.');
    final row = await _supabase
        .from('user_stellar_wallets')
        .select('provider_wallet_id, address, network, activated_at')
        .eq('user_id', user.id)
        .maybeSingle();
    return row == null ? null : RecoverableWallet.fromJson(row);
  }

  /// Returns the user's wallet, creating it on the first call. Safe to
  /// repeat: the server keeps one wallet per user.
  Future<RecoverableWallet> ensure() async {
    if (_supabase.auth.currentUser == null) {
      throw Exception('No authenticated user.');
    }
    try {
      final response = await _supabase.functions.invoke(
        'dfns-wallet',
        body: {'action': 'ensure-wallet'},
      );
      final data = response.data;
      if (data is Map && data['wallet'] is Map) {
        return RecoverableWallet.fromJson(
          Map<String, dynamic>.from(data['wallet'] as Map),
        );
      }
      if (data is Map && data['error'] != null) {
        throw Exception(data['error'].toString());
      }
      throw Exception('Could not create your wallet. Try again.');
    } on FunctionException catch (error) {
      final details = error.details;
      if (details is Map && details['error'] != null) {
        throw Exception(details['error'].toString());
      }
      throw Exception('Could not create your wallet. Try again.');
    }
  }
}
