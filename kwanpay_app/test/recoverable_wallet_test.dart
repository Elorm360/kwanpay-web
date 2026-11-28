import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/core/services/stellar/recoverable_wallet_service.dart';

void main() {
  group('RecoverableWallet.fromJson', () {
    test('reads a wallet that is not on Stellar yet', () {
      final wallet = RecoverableWallet.fromJson({
        'provider_wallet_id': 'wa-123',
        'address': 'GABC',
        'network': 'StellarTestnet',
        'activated_at': null,
      });
      expect(wallet.providerWalletId, 'wa-123');
      expect(wallet.address, 'GABC');
      expect(wallet.isTestnet, isTrue);
      expect(wallet.isActive, isFalse);
    });

    test('marks a wallet active once activated_at is set', () {
      final wallet = RecoverableWallet.fromJson({
        'provider_wallet_id': 'wa-123',
        'address': 'GABC',
        'network': 'Stellar',
        'activated_at': '2026-11-28T15:00:00Z',
      });
      expect(wallet.isActive, isTrue);
      expect(wallet.isTestnet, isFalse);
      expect(wallet.activationTxHash, isNull);
    });

    test('reads the sponsored activation details', () {
      final wallet = RecoverableWallet.fromJson({
        'provider_wallet_id': 'wa-123',
        'address': 'GABC',
        'activated_at': '2026-11-28T15:00:00Z',
        'activation_tx_hash': 'ab' * 32,
        'sponsored_by': 'GSPONSOR',
      });
      expect(wallet.activationTxHash, 'ab' * 32);
      expect(wallet.sponsoredBy, 'GSPONSOR');
    });

    test('treats an empty address as not ready', () {
      final wallet = RecoverableWallet.fromJson({
        'provider_wallet_id': 'wa-123',
        'address': '',
      });
      expect(wallet.address, isNull);
      expect(wallet.network, 'StellarTestnet');
    });

    test('rejects a row without a provider id', () {
      expect(
        () => RecoverableWallet.fromJson({'address': 'GABC'}),
        throwsFormatException,
      );
    });
  });
}
