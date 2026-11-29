import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/core/services/stellar/payment_request_service.dart';

void main() {
  final hash = 'a' * 64;

  test('own earlier payment counts as success', () {
    expect(paidByThisUser({'error': 'This request has already been paid', 'txHash': hash, 'paidByYou': true}), hash);
  });

  test('own payment sent but still confirming counts as success', () {
    expect(paidByThisUser({'error': 'Your payment was sent.', 'txHash': hash, 'sent': true}), hash);
  });

  test("someone else's payment is never treated as yours", () {
    expect(paidByThisUser({'error': 'This request has already been paid', 'txHash': null, 'paidByYou': false}), isNull);
    expect(paidByThisUser({'error': 'This request has already been paid', 'txHash': hash, 'paidByYou': false}), isNull);
  });

  test('ignores malformed responses', () {
    expect(paidByThisUser(null), isNull);
    expect(paidByThisUser({'txHash': 'not-a-hash', 'sent': true}), isNull);
  });
}
