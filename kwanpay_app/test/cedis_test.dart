import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/core/utils/cedis.dart';

void main() {
  const rate = 11.892557;

  test('converts dollars to cedis at the day rate', () {
    expect(dollarsToCedis(50, rate), closeTo(594.63, 0.01));
  });

  test('no rate means no cedi figure', () {
    expect(dollarsToCedis(50, null), isNull);
    expect(dollarsToCedis(50, 0), isNull);
    expect(dollarsToCedis(50, double.nan), isNull);
    expect(roundCedis(50, null), isNull);
    expect(aboutCedis(10, null), isNull);
  });

  test('dollars keep two decimals and separators', () {
    expect(groupedAmount(1234567.5), '1,234,567.50');
    expect(groupedAmount(0), '0.00');
  });

  test('under an amount, and in a sentence', () {
    expect(roundCedis(50, rate), '≈ GH₵ 595');
    expect(roundCedis(5000, rate), '≈ GH₵ 59,463');
    expect(aboutCedis(10, rate), 'about GH₵ 119');
    expect(aboutCedis(100, rate), 'about GH₵ 1,189');
  });
}
