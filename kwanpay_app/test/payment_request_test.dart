import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/core/services/stellar/payment_request_service.dart';

void main() {
  group('paymentRequestKey', () {
    test('reads the memo from a KwanPay SEP-7 QR code', () {
      const uri =
          'web+stellar:pay?destination=GABC&amount=12.50&asset_code=USDC'
          '&asset_issuer=GISSUER&memo=abc%2Bdef%2F12%3D&memo_type=MEMO_HASH'
          '&msg=Airport%20pickup';
      expect(paymentRequestKey(uri), 'abc+def/12=');
    });

    test('accepts a typed request code, ignoring case and spaces', () {
      expect(
        paymentRequestKey(' kwp-req-0123456789abcdef '),
        'KWP-REQ-0123456789ABCDEF',
      );
    });

    test('rejects other QR codes', () {
      expect(paymentRequestKey('https://example.com'), isNull);
      expect(
        paymentRequestKey(
          'web+stellar:pay?destination=GABC&memo=1&memo_type=MEMO_TEXT',
        ),
        isNull,
      );
      expect(paymentRequestKey('KWP-REQ-123'), isNull);
    });
  });

  group('PaymentRequest.fromJson', () {
    test('reads a request a traveler can pay', () {
      final request = PaymentRequest.fromJson({
        'reference': 'KWP-REQ-0123456789ABCDEF',
        'business_name': 'Airport Shuttle',
        'business_country': 'GH',
        'business_active': true,
        'amount': 12.5,
        'asset_code': 'USDC',
        'status': 'open',
        'expires_at': '2026-11-29T10:00:00Z',
      });
      expect(request.amount, 12.5);
      expect(request.canPay, isTrue);
    });

    test('cannot pay an expired request or a suspended business', () {
      final base = {
        'reference': 'KWP-REQ-0123456789ABCDEF',
        'business_active': true,
        'amount': '5.00',
        'status': 'open',
      };
      expect(
        PaymentRequest.fromJson({...base, 'status': 'expired'}).canPay,
        isFalse,
      );
      expect(
        PaymentRequest.fromJson({...base, 'business_active': false}).canPay,
        isFalse,
      );
    });
  });
}
