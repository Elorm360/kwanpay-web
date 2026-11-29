import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/core/providers/test_dollars_provider.dart';

void main() {
  test('test dollars lead while no wallet balance exists', () {
    expect(
      homeHeadline(walletBalances: const {'GHS': 0, 'USD': 0}, testDollars: 45),
      HomeHeadline.testDollars,
    );
    expect(homeHeadline(walletBalances: const {}, testDollars: 0), HomeHeadline.testDollars);
  });

  test('cedis lead once any wallet balance exists', () {
    expect(
      homeHeadline(walletBalances: const {'GHS': 120}, testDollars: 45),
      HomeHeadline.cedis,
    );
    expect(
      homeHeadline(walletBalances: const {'NGN': 5}, testDollars: 45),
      HomeHeadline.cedis,
    );
  });

  test('cedis lead when there is no test-dollar wallet yet', () {
    expect(homeHeadline(walletBalances: const {}, testDollars: null), HomeHeadline.cedis);
  });
}
