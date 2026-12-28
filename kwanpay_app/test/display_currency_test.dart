import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/core/utils/display_currency.dart';

void main() {
  test('shows the code in capitals', () {
    expect(displayCurrency('USDC'), 'USDC');
    expect(displayCurrency(' usdc '), 'USDC');
  });

  test('leaves other currencies alone', () {
    expect(displayCurrency('GHS'), 'GHS');
    expect(displayCurrency('ngn'), 'NGN');
  });

  test('formats the code before the amount with two decimals', () {
    expect(displayAmount(5, 'USDC'), 'USDC 5.00');
    expect(displayAmount(1240.5, 'GHS'), 'GHS 1240.50');
  });
}
