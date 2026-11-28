import 'package:stellar_flutter_sdk/stellar_flutter_sdk.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'stellar_assets.dart';
import 'stellar_key_store.dart';
import 'stellar_service.dart';

/// An old Testnet account whose secret key is stored on this phone.
class PhoneAccount {
  final String address;
  final double usdc;
  final double xlm;

  const PhoneAccount({
    required this.address,
    required this.usdc,
    required this.xlm,
  });
}

/// Finds the old phone-held Stellar account, if this phone still has one,
/// and closes it into the user's recoverable wallet.
///
/// Closing is one transaction, signed by the phone key for the last time:
///   1. pay the whole USDC balance to the recoverable wallet
///   2. remove the USDC trustline
///   3. merge the account into the recoverable wallet (its XLM goes too)
/// Stellar applies all three or none. Afterwards the account no longer
/// exists, so deleting the key loses nothing.
class PhoneAccountService {
  final _stellar = StellarService();
  final _keys = StellarKeyStore();

  String get _userId {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) throw Exception('No authenticated user.');
    return user.id;
  }

  bool _isUsdc(Balance b) =>
      b.assetCode == StellarAssets.usdcCode &&
      b.assetIssuer == StellarAssets.testnetUsdcIssuer;

  /// The phone account, or null when this phone holds no key or the
  /// account no longer exists on Stellar. In that case a leftover key is
  /// deleted: it controls nothing.
  Future<PhoneAccount?> find() async {
    final userId = _userId;
    final keyPair = await _keys.read(userId);
    if (keyPair == null) return null;

    final AccountResponse account;
    try {
      account = await _stellar.server.accounts.account(keyPair.accountId);
    } on ErrorResponse catch (error) {
      if (error.code == 404) {
        await _keys.delete(userId);
        return null;
      }
      rethrow;
    }

    double amount(bool Function(Balance) test) {
      for (final b in account.balances) {
        if (test(b)) return double.tryParse(b.balance) ?? 0;
      }
      return 0;
    }

    return PhoneAccount(
      address: keyPair.accountId,
      usdc: amount(_isUsdc),
      xlm: amount((b) => b.assetType == Asset.TYPE_NATIVE),
    );
  }

  /// Moves everything into [destination] and closes the phone account.
  /// Returns the transaction hash. The key is deleted only after Stellar
  /// accepts the transaction.
  Future<String> closeInto(String destination) async {
    final userId = _userId;
    final keyPair = await _keys.read(userId);
    if (keyPair == null) throw Exception('This phone has no old account.');
    if (destination == keyPair.accountId) {
      throw Exception('Cannot move an account into itself.');
    }

    final account = await _stellar.server.accounts.account(keyPair.accountId);
    final usdc = Asset.createNonNativeAsset(
      StellarAssets.usdcCode,
      StellarAssets.testnetUsdcIssuer,
    );

    final builder = TransactionBuilder(account);
    for (final b in account.balances) {
      if (!_isUsdc(b)) continue;
      // Send the exact balance string so nothing is left behind by rounding.
      if ((double.tryParse(b.balance) ?? 0) > 0) {
        builder.addOperation(
          PaymentOperationBuilder(destination, usdc, b.balance).build(),
        );
      }
      builder.addOperation(ChangeTrustOperationBuilder(usdc, '0').build());
    }
    builder
      ..addOperation(AccountMergeOperationBuilder(destination).build())
      ..addMemo(Memo.text('KwanPay: retire phone key'))
      ..addPreconditions(
        TransactionPreconditions()..timeBounds = TimeBounds.expiresAfter(300),
      );

    final transaction = builder.build()..sign(keyPair, Network.TESTNET);
    final response = await _stellar.server.submitTransaction(transaction);
    final hash = response.hash;
    if (!response.success || hash == null || hash.isEmpty) {
      final codes = response.extras?.resultCodes;
      throw Exception(
        'Stellar did not accept the move'
        '${codes == null ? '' : ' (${codes.transactionResultCode} ${codes.operationsResultCodes})'}.',
      );
    }

    await _keys.delete(userId);
    return hash;
  }
}
