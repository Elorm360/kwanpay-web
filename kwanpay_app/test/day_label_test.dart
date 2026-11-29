import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/core/utils/day_label.dart';

void main() {
  final now = DateTime(2026, 11, 29, 10);

  test('today and yesterday by local day, not 24 hours', () {
    expect(dayLabel(DateTime(2026, 11, 29, 0, 5), now: now), 'Today');
    expect(dayLabel(DateTime(2026, 11, 28, 23, 50), now: now), 'Yesterday');
  });

  test('older days show the date', () {
    expect(dayLabel(DateTime(2026, 11, 27, 12), now: now), '27 Nov 2026');
    expect(dayLabel(DateTime(2025, 1, 3), now: now), '3 Jan 2025');
  });
}
