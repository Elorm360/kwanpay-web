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
    expect(approxCedis(50, null), isNull);
    expect(aboutCedis(10, null), isNull);
  });

  test('formats cedis with the sign, separators and two decimals', () {
    expect(formatCedis(594.62785), 'GH₵ 594.63');
    expect(formatCedis(1234567.5), 'GH₵ 1,234,567.50');
    expect(formatCedis(0), 'GH₵ 0.00');
  });

  test('headline and sentence forms', () {
    expect(approxCedis(50, rate), '≈ GH₵ 594.63');
    expect(aboutCedis(10, rate), 'about GH₵ 119');
    expect(aboutCedis(100, rate), 'about GH₵ 1,189');
  });
}
