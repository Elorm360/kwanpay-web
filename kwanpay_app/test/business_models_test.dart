import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/features/business/data/business_models.dart';

BusinessPaymentRequest request({
  String status = 'open',
  double amount = 10,
  required DateTime expiresAt,
  DateTime? paidAt,
}) => BusinessPaymentRequest.fromJson({
  'id': 'id-$status-$amount-${paidAt ?? expiresAt}',
  'reference': 'KWP-REQ-0000000000000000',
  'amount': amount,
  'sep7_uri': 'web+stellar:pay?destination=G',
  'status': status,
  'expires_at': expiresAt.toUtc().toIso8601String(),
  'paid_at': paidAt?.toUtc().toIso8601String(),
  'created_at': expiresAt.toUtc().toIso8601String(),
});

void main() {
  final now = DateTime(2026, 11, 29, 15);
  final later = now.add(const Duration(minutes: 5));
  final earlier = now.subtract(const Duration(minutes: 5));

  group('RequestState', () {
    test('an open request past its time is expired', () {
      expect(request(expiresAt: earlier).stateAt(now), RequestState.expired);
    });

    test('an open request within its time is waiting', () {
      expect(request(expiresAt: later).stateAt(now), RequestState.waiting);
    });

    test('paid and cancelled never turn into expired', () {
      expect(request(status: 'paid', expiresAt: earlier).stateAt(now), RequestState.paid);
      expect(request(status: 'cancelled', expiresAt: earlier).stateAt(now), RequestState.cancelled);
    });

    test('labels are plain words', () {
      expect(RequestState.waiting.label, 'Waiting');
      expect(RequestState.expired.label, 'Expired');
    });
  });

  group('TodaySummary', () {
    test('adds only payments made today and counts waiting codes', () {
      final summary = TodaySummary.from([
        request(status: 'paid', amount: 25, expiresAt: earlier, paidAt: DateTime(2026, 11, 29, 9)),
        request(status: 'paid', amount: 0.1, expiresAt: earlier, paidAt: DateTime(2026, 11, 29, 10)),
        request(status: 'paid', amount: 0.2, expiresAt: earlier, paidAt: DateTime(2026, 11, 29, 11)),
        request(status: 'paid', amount: 96, expiresAt: earlier, paidAt: DateTime(2026, 11, 28, 12)),
        request(expiresAt: later),
        request(expiresAt: earlier),
        request(status: 'cancelled', expiresAt: later),
      ], now: now);
      expect(summary.received, 25.3);
      expect(summary.paidCount, 3);
      expect(summary.waiting, 1);
    });

    test('is zero with no requests', () {
      final summary = TodaySummary.from(const [], now: now);
      expect(summary.received, 0);
      expect(summary.paidCount, 0);
      expect(summary.waiting, 0);
    });
  });

  group('OwnedBusiness', () {
    test('can take payments only when approved with a receiving account', () {
      OwnedBusiness b(String status, String? key) => OwnedBusiness.fromJson({
        'id': 'b1',
        'display_name': "Enono's Eatery",
        'status': status,
        'stellar_receiving_key': key,
        'country': 'GH',
      });
      expect(b('approved', 'GABC').canTakePayments, isTrue);
      expect(b('approved', null).canTakePayments, isFalse);
      expect(b('pending', 'GABC').canTakePayments, isFalse);
    });

    test('rejects a row without an id', () {
      expect(() => OwnedBusiness.fromJson({'status': 'approved'}), throwsFormatException);
    });
  });
}
