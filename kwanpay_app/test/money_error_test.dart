import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/core/utils/money_error.dart';

void main() {
  group('plainMessage', () {
    test('rewrites wallet set-up messages people can act on', () {
      expect(
        plainMessage('Open your recoverable wallet on Stellar first'),
        'Your wallet is being set up. Try again in a moment.',
      );
      expect(
        plainMessage('DFNS has not assigned an address yet.'),
        'Your wallet is still being set up. Try again in a moment.',
      );
    });

    test('replaces other technical messages with a calm line', () {
      final calm = plainMessage('Horizon did not find that transaction');
      expect(calm, isNot(contains('Horizon')));
      expect(calm, contains('Check Activity'));
      expect(plainMessage('Receiving account exists without a USDC trustline'), calm);
    });

    test('keeps plain messages as they are', () {
      expect(plainMessage('This request has expired'), 'This request has expired');
      expect(plainMessage('You cannot pay your own request'), 'You cannot pay your own request');
    });
  });

  test('moneyErrorMessage strips the Exception prefix and translates', () {
    expect(
      moneyErrorMessage(Exception('This business is not accepting payments')),
      'This business is not accepting payments',
    );
    expect(
      moneyErrorMessage(Exception('Your wallet is not on Stellar')),
      'Your wallet is being set up. Try again in a moment.',
    );
  });
}
