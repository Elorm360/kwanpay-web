import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/stellar/recoverable_wallet_service.dart';

/// The USDC (test money) in this person's wallet for now: the one
/// balance they pay and send with. Null when the wallet isn't set up yet.
/// Refresh with `ref.invalidate(testDollarsProvider)`.
final testDollarsProvider = FutureProvider.autoDispose<double?>((ref) async {
  final wallets = RecoverableWalletService();
  final wallet = await wallets.current();
  if (wallet == null || !wallet.isActive) return null;
  return wallets.usdcBalance(wallet);
});
