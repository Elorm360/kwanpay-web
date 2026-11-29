import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/stellar/recoverable_wallet_service.dart';

/// Test dollars in the traveler's wallet during the private beta: the money
/// they pay businesses with. Null when the wallet isn't set up yet.
/// Refresh with `ref.invalidate(testDollarsProvider)`.
final testDollarsProvider = FutureProvider.autoDispose<double?>((ref) async {
  final wallets = RecoverableWalletService();
  final wallet = await wallets.current();
  if (wallet == null || !wallet.isActive) return null;
  return wallets.usdcBalance(wallet);
});

/// Which balance leads on Home. During the beta nobody holds cedis, dollars
/// or naira yet (top-ups aren't live), so the test dollars lead; once any
/// wallet balance exists, the cedi balance takes the headline back.
enum HomeHeadline { testDollars, cedis }

HomeHeadline homeHeadline({
  required Map<String, double> walletBalances,
  required double? testDollars,
}) {
  final hasWalletMoney = walletBalances.values.any((amount) => amount > 0);
  if (hasWalletMoney || testDollars == null) return HomeHeadline.cedis;
  return HomeHeadline.testDollars;
}
