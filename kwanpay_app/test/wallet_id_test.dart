import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/core/services/wallet_service.dart';

void main() {
  test('wallet IDs are KWP- plus 10 readable characters', () {
    final id = newWalletId();
    expect(id, matches(RegExp(r'^KWP-[0-9A-HJKMNP-TV-Z]{10}$')));
  });

  test('wallet IDs are not repeated or time based', () {
    final ids = {for (var i = 0; i < 2000; i++) newWalletId()};
    expect(ids.length, 2000);
  });
}
