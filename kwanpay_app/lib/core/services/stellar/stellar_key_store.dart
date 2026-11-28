import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:stellar_flutter_sdk/stellar_flutter_sdk.dart';

/// Stellar secret keys that earlier versions of KwanPay kept on the phone.
///
/// KwanPay no longer creates these: payments now come from the user's
/// recoverable DFNS wallet. A key that is still here belongs to an old phone
/// account, which the user can move into the recoverable wallet; the key is
/// deleted once that account is closed on Stellar.
class StellarKeyStore {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  String _secretKey(String userId) => 'kwanpay.stellar.testnet.secret.$userId';

  Future<KeyPair?> read(String userId) async {
    final existing = await _storage.read(key: _secretKey(userId));
    if (existing == null || !existing.startsWith('S')) {
      return null;
    }
    return KeyPair.fromSecretSeed(existing);
  }

  Future<void> delete(String userId) =>
      _storage.delete(key: _secretKey(userId));
}
